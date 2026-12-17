import csv
from collections import Counter, defaultdict
from datetime import datetime

import joblib
import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import (
    accuracy_score,
    classification_report,
    confusion_matrix,
)

# Reads ml/sensor_readings_raw.csv only. Changes nothing in Firestore.
# PROOF OF CONCEPT: one batch per stage, so results are optimistic.

LABELS = ["fresh", "bahal", "bahalina"]
TRAIN_FRACTION = 0.70

rows_by_batch = defaultdict(list)
dropped = 0

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        try:
            temp = float(row["temperature"])
            ph = float(row["pH"])
        except ValueError:
            dropped += 1
            continue

        # Remove only obvious sensor glitches.
        if ph < 1 or ph > 14 or temp < 15 or temp > 40:
            dropped += 1
            continue

        when = datetime.fromisoformat(row["timestamp_utc"])
        rows_by_batch[row["batchId"]].append((when, temp, ph, row["stage"]))

print(f"Removed {dropped} glitch rows.\n")

train_rows = []
test_rows = []

for batch_id, rows in rows_by_batch.items():
    rows.sort(key=lambda r: r[0])
    cut = int(len(rows) * TRAIN_FRACTION)
    train_rows.extend(rows[:cut])
    test_rows.extend(rows[cut:])

print("Training rows per stage:", dict(Counter(r[3] for r in train_rows)))
print("Test rows per stage:    ", dict(Counter(r[3] for r in test_rows)))
print()


def to_arrays(rows, columns):
    x = np.array([[r[c] for c in columns] for r in rows], dtype=float)
    y = np.array([r[3] for r in rows])
    return x, y


def run(columns, names, show_details=False):
    x_train, y_train = to_arrays(train_rows, columns)
    x_test, y_test = to_arrays(test_rows, columns)

    model = RandomForestClassifier(
        n_estimators=200,
        min_samples_leaf=5,
        class_weight="balanced",
        random_state=42,
        n_jobs=-1,
    )
    model.fit(x_train, y_train)

    predicted = model.predict(x_test)
    accuracy = accuracy_score(y_test, predicted)

    print(f"Features: {names}  ->  test accuracy {accuracy:.3f}")

    if show_details:
        print()
        print(classification_report(
            y_test, predicted, labels=LABELS, zero_division=0
        ))
        print("Confusion matrix (rows = real, columns = predicted)")
        print("order:", LABELS)
        print(confusion_matrix(y_test, predicted, labels=LABELS))
        print()
        for name, importance in zip(names, model.feature_importances_):
            print(f"  importance of {name}: {importance:.3f}")
        print()

    return model


# Column positions inside each row tuple: 1 = temperature, 2 = pH
model = run([1, 2], ["temperature", "pH"], show_details=True)
run([1], ["temperature only"])
run([2], ["pH only"])

joblib.dump(model, "ml/smarttuba_rf.joblib")
print("\nSaved the temperature+pH model to ml/smarttuba_rf.joblib")

print("\nRead this before trusting the numbers:")
print("- Each stage comes from ONE batch. The test rows are the later part")
print("  of the same batch, so accuracy is probably too optimistic.")
print("- If 'temperature only' scores close to the full model, the model")
print("  may be learning room temperature, not the tuba.")
print("- pH was not recalibrated (buffers were contaminated).")