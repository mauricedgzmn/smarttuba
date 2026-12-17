import csv
import json
import statistics
from collections import Counter, defaultdict
from datetime import datetime, timezone

import joblib
import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import accuracy_score

# Reads ml/sensor_readings_raw.csv only. Changes nothing in Firestore.
# Same method as train_windows.py, but it SAVES the model.
# PROOF OF CONCEPT: one batch per stage.

WINDOW_MINUTES = 30
MIN_READINGS = 30
TRAIN_FRACTION = 0.70
FEATURES = [
    "mean temperature",
    "mean pH",
    "pH variation",
    "pH slope per hour",
]

rows_by_batch = defaultdict(list)

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        try:
            temp = float(row["temperature"])
            ph = float(row["pH"])
        except ValueError:
            continue

        # Same glitch filter as before.
        if ph < 1 or ph > 14 or temp < 15 or temp > 40:
            continue

        when = datetime.fromisoformat(row["timestamp_utc"])
        rows_by_batch[row["batchId"]].append((when, temp, ph, row["stage"]))

windows = []  # (batch_id, stage, mean_temp, mean_ph, ph_std, ph_slope)

for batch_id, rows in rows_by_batch.items():
    rows.sort(key=lambda r: r[0])
    start = rows[0][0]
    buckets = defaultdict(list)

    for when, temp, ph, stage in rows:
        index = int((when - start).total_seconds() // (WINDOW_MINUTES * 60))
        buckets[index].append((when, temp, ph, stage))

    for index in sorted(buckets):
        block = buckets[index]
        if len(block) < MIN_READINGS:
            continue

        temps = [b[1] for b in block]
        phs = [b[2] for b in block]
        hours = [(b[0] - block[0][0]).total_seconds() / 3600 for b in block]
        slope = statistics.linear_regression(hours, phs).slope

        windows.append((
            batch_id,
            block[0][3],
            statistics.mean(temps),
            statistics.mean(phs),
            statistics.pstdev(phs),
            slope,
        ))

train, test = [], []
by_batch = defaultdict(list)

for w in windows:
    by_batch[w[0]].append(w)

for ws in by_batch.values():
    cut = int(len(ws) * TRAIN_FRACTION)
    train.extend(ws[:cut])
    test.extend(ws[cut:])

print(f"Windows: {len(windows)}  (train {len(train)}, test {len(test)})")
print("Train per stage:", dict(Counter(w[1] for w in train)))
print("Test per stage: ", dict(Counter(w[1] for w in test)))

x_train = np.array([[w[2], w[3], w[4], w[5]] for w in train])
y_train = np.array([w[1] for w in train])
x_test = np.array([[w[2], w[3], w[4], w[5]] for w in test])
y_test = np.array([w[1] for w in test])

model = RandomForestClassifier(
    n_estimators=300,
    min_samples_leaf=3,
    class_weight="balanced",
    random_state=42,
    n_jobs=-1,
)
model.fit(x_train, y_train)

accuracy = accuracy_score(y_test, model.predict(x_test))
print(f"\nTest accuracy: {accuracy:.3f}")
print("(train_windows.py printed 0.667 on the same CSV.)")

joblib.dump(
    {
        "model": model,
        "features": FEATURES,
        "window_minutes": WINDOW_MINUTES,
        "min_readings": MIN_READINGS,
    },
    "ml/smarttuba_windows_rf.joblib",
)

info = {
    "trained_at": datetime.now(timezone.utc).isoformat(),
    "test_accuracy": round(float(accuracy), 3),
    "train_windows": len(train),
    "test_windows": len(test),
    "features": FEATURES,
    "labels": [str(c) for c in model.classes_],
    "importances": {
        name: round(float(value) * 100, 1)
        for name, value in zip(FEATURES, model.feature_importances_)
    },
}

with open("ml/model_info.json", "w", encoding="utf-8") as f:
    json.dump(info, f, indent=2)

print("\nSaved ml/smarttuba_windows_rf.joblib and ml/model_info.json")