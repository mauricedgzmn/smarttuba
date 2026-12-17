import csv
import statistics
from collections import Counter, defaultdict
from datetime import datetime

import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
)

# Reads ml/sensor_readings_raw.csv only. Changes nothing in Firestore.
# PROOF OF CONCEPT: one batch per stage, so results are limited.

LABELS = ["fresh", "bahal", "bahalina"]
WINDOW_MINUTES = 30
TRAIN_FRACTION = 0.70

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

# Build 30-minute windows for each batch.
windows = []  # (batch_id, stage, mean_temp, mean_ph, ph_std, ph_slope_per_hour)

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
            continue  # skip windows with too few readings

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

print(f"Built {len(windows)} windows of {WINDOW_MINUTES} minutes.")

# Time-ordered split inside each batch (windows are already in time order).
train, test = [], []
by_batch = defaultdict(list)

for w in windows:
    by_batch[w[0]].append(w)

for batch_id, ws in by_batch.items():
    cut = int(len(ws) * TRAIN_FRACTION)
    train.extend(ws[:cut])
    test.extend(ws[cut:])

print("Train windows per stage:", dict(Counter(w[1] for w in train)))
print("Test windows per stage: ", dict(Counter(w[1] for w in test)))
print()

FEATURES = {
    "mean temperature": 2,
    "mean pH": 3,
    "pH variation": 4,
    "pH slope per hour": 5,
}


def run(names, show_details=False):
    columns = [FEATURES[n] for n in names]
    x_train = np.array([[w[c] for c in columns] for w in train])
    y_train = np.array([w[1] for w in train])
    x_test = np.array([[w[c] for c in columns] for w in test])
    y_test = np.array([w[1] for w in test])

    model = RandomForestClassifier(
        n_estimators=300,
        min_samples_leaf=3,
        class_weight="balanced",
        random_state=42,
        n_jobs=-1,
    )
    model.fit(x_train, y_train)
    predicted = model.predict(x_test)

    print(f"{', '.join(names):<62} accuracy {accuracy_score(y_test, predicted):.3f}")

    if show_details:
        print()
        print(classification_report(
            y_test, predicted, labels=LABELS, zero_division=0
        ))
        print("Confusion matrix (rows = real, columns = predicted)")
        print("order:", LABELS)
        print(confusion_matrix(y_test, predicted, labels=LABELS))
        print()


all_features = list(FEATURES)
run(all_features, show_details=True)
run(["mean temperature"])
run(["mean pH"])
run(["mean pH", "pH variation", "pH slope per hour"])

print("\nRead this before trusting the numbers:")
print("- One batch per stage; test windows are the later part of each batch.")
print("- Neighbouring windows are very similar, so scores can mislead.")
print("- pH follows temperature and was not recalibrated.")