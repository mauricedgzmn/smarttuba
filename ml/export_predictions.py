import csv
import json
import statistics
from collections import Counter, defaultdict
from datetime import datetime, timedelta

import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score

# Reads ml/sensor_readings_raw.csv only. Writes ml/predictions.json.
# Changes nothing in Firestore. PROOF OF CONCEPT: one batch per stage.

BATCH_NAMES = {
    "j633ayb9PaDdFaBaALz3": "freshly harvested tuba",
    "FnYF0zB2Yi7qCRpgI9wP": "Bahal",
    "uENkjkhYp33HFOkcRyAJ": "Bahalina",
}

WINDOW_MINUTES = 30
TRAIN_FRACTION = 0.70
FEATURE_NAMES = ["mean temperature", "mean pH", "pH variation", "pH slope per hour"]
LOCAL_OFFSET = timedelta(hours=8)  # Philippines, UTC+8

rows_by_batch = defaultdict(list)

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        try:
            temp = float(row["temperature"])
            ph = float(row["pH"])
        except ValueError:
            continue
        if ph < 1 or ph > 14 or temp < 15 or temp > 40:
            continue
        when = datetime.fromisoformat(row["timestamp_utc"])
        rows_by_batch[row["batchId"]].append((when, temp, ph, row["stage"]))

# Build 30-minute windows (same rules as train_windows.py).
windows = []
for batch_id, rows in rows_by_batch.items():
    rows.sort(key=lambda r: r[0])
    start = rows[0][0]
    buckets = defaultdict(list)
    for when, temp, ph, stage in rows:
        index = int((when - start).total_seconds() // (WINDOW_MINUTES * 60))
        buckets[index].append((when, temp, ph, stage))

    for index in sorted(buckets):
        block = buckets[index]
        if len(block) < 30:
            continue
        temps = [b[1] for b in block]
        phs = [b[2] for b in block]
        hours = [(b[0] - block[0][0]).total_seconds() / 3600 for b in block]
        slope = statistics.linear_regression(hours, phs).slope
        windows.append({
            "batch_id": batch_id,
            "stage": block[0][3],
            "start": block[0][0],
            "features": [
                statistics.mean(temps),
                statistics.mean(phs),
                statistics.pstdev(phs),
                slope,
            ],
        })

# Time-ordered 70/30 split inside each batch.
by_batch = defaultdict(list)
for w in windows:
    by_batch[w["batch_id"]].append(w)

for ws in by_batch.values():
    cut = int(len(ws) * TRAIN_FRACTION)
    for i, w in enumerate(ws):
        w["is_test"] = i >= cut

train = [w for w in windows if not w["is_test"]]
test = [w for w in windows if w["is_test"]]

model = RandomForestClassifier(
    n_estimators=300,
    min_samples_leaf=3,
    class_weight="balanced",
    random_state=42,
    n_jobs=-1,
)
model.fit(np.array([w["features"] for w in train]), np.array([w["stage"] for w in train]))

test_pred = model.predict(np.array([w["features"] for w in test]))
test_accuracy = accuracy_score([w["stage"] for w in test], test_pred)
classes = list(model.classes_)

output = {
    "generatedAt": datetime.now().isoformat(timespec="seconds"),
    "model": {
        "type": "RandomForestClassifier",
        "windowMinutes": WINDOW_MINUTES,
        "trainWindows": len(train),
        "testWindows": len(test),
        "testAccuracy": round(float(test_accuracy), 3),
        "note": "Proof of concept: one batch per stage, time-ordered split.",
    },
    "importances": {
        name: round(float(v) * 100, 1)
        for name, v in zip(FEATURE_NAMES, model.feature_importances_)
    },
    "batches": [],
}

for batch_id, ws in by_batch.items():
    probs = model.predict_proba(np.array([w["features"] for w in ws]))
    preds = [classes[int(np.argmax(p))] for p in probs]

    last = ws[-1]
    last_probs = probs[-1]
    last_pred = preds[-1]

    # Daily summary (local day, UTC+8).
    days = defaultdict(list)
    for w, pred in zip(ws, preds):
        day = (w["start"] + LOCAL_OFFSET).strftime("%Y-%m-%d")
        days[day].append((pred, w["is_test"]))

    history = []
    for day in sorted(days):
        items = days[day]
        top, count = Counter(p for p, _ in items).most_common(1)[0]
        history.append({
            "date": day,
            "stage": top,
            "share": round(count / len(items), 3),
            "windows": len(items),
            "testWindows": sum(1 for _, t in items if t),
        })

    output["batches"].append({
        "batchId": batch_id,
        "batchName": BATCH_NAMES.get(batch_id, batch_id),
        "savedStage": last["stage"],
        "latestWindowStartLocal": (last["start"] + LOCAL_OFFSET).isoformat(timespec="minutes"),
        "latestWindowIsHeldOut": bool(last["is_test"]),
        "predictedStage": last_pred,
        "confidence": round(float(max(last_probs)), 3),
        "probabilities": {c: round(float(p), 3) for c, p in zip(classes, last_probs)},
        "inputs": {
            "meanTemperature": round(last["features"][0], 2),
            "meanPH": round(last["features"][1], 2),
            "pHVariation": round(last["features"][2], 3),
            "pHSlopePerHour": round(last["features"][3], 3),
        },
        "history": history,
    })

with open("ml/predictions.json", "w", encoding="utf-8") as f:
    json.dump(output, f, indent=2)

print(f"Windows: {len(windows)} (train {len(train)}, test {len(test)})")
print(f"Test accuracy on held-out windows: {test_accuracy:.3f}")
print("Feature importances (%):", output["importances"])
print()
for b in output["batches"]:
    print(f'{b["batchName"]:<24} saved={b["savedStage"]:<9} '
          f'predicted={b["predictedStage"]:<9} conf={b["confidence"]:.2f} '
          f'held-out={b["latestWindowIsHeldOut"]}')
print("\nWrote ml/predictions.json")