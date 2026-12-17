import csv
import json
import statistics
from collections import Counter, defaultdict
from datetime import datetime

import joblib
import numpy as np
from sklearn.metrics import (
    accuracy_score,
    confusion_matrix,
    precision_recall_fscore_support,
)

# READ ONLY. Reads ml/sensor_readings_raw.csv and the saved model.
# Rebuilds the same windows and the same time-ordered 70/30 split as
# train_save_windows.py, then reports metrics on the held-out windows.
# It does not retrain, and it changes nothing in Firestore.
# PROOF OF CONCEPT: one batch per stage.

TRAIN_FRACTION = 0.70

bundle = joblib.load("ml/smarttuba_windows_rf.joblib")
model = bundle["model"]
WINDOW_MINUTES = bundle["window_minutes"]
MIN_READINGS = bundle["min_readings"]

rows_by_batch = defaultdict(list)

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        try:
            temp = float(row["temperature"])
            ph = float(row["pH"])
        except ValueError:
            continue

        # Same glitch filter as training.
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

x_train = np.array([[w[2], w[3], w[4], w[5]] for w in train])
y_train = np.array([w[1] for w in train])
x_test = np.array([[w[2], w[3], w[4], w[5]] for w in test])
y_test = np.array([w[1] for w in test])

labels = [str(c) for c in model.classes_]
pred_test = model.predict(x_test)
pred_train = model.predict(x_train)

acc_test = accuracy_score(y_test, pred_test)
acc_train = accuracy_score(y_train, pred_train)

prec, rec, f1, support = precision_recall_fscore_support(
    y_test, pred_test, labels=labels, zero_division=0
)
m_prec, m_rec, m_f1, _ = precision_recall_fscore_support(
    y_test, pred_test, labels=labels, average="macro", zero_division=0
)
w_prec, w_rec, w_f1, _ = precision_recall_fscore_support(
    y_test, pred_test, labels=labels, average="weighted", zero_division=0
)
cm = confusion_matrix(y_test, pred_test, labels=labels)

lines = []


def out(text=""):
    print(text)
    lines.append(text)


out("SmartTuba model evaluation (PROOF OF CONCEPT, one batch per stage)")
out(f"Windows: {len(windows)}  (train {len(train)}, test {len(test)})")
out(f"Window length: {WINDOW_MINUTES} min, minimum {MIN_READINGS} readings")
out("Split: first 70% of each batch in time order = train, last 30% = test")
out("There is NO validation set and NO unseen batch.")
out(f"Train windows per stage: {dict(Counter(y_train))}")
out(f"Test windows per stage:  {dict(Counter(y_test))}")
out()
out(f"Test accuracy:  {acc_test:.3f}   (train_save_windows.py printed 0.667)")
out(f"Train accuracy: {acc_train:.3f}   (windows the model was trained on)")
out()
out(f"{'Stage':<10}{'Precision':>10}{'Recall':>10}{'F1':>10}{'Test windows':>14}")
for i, name in enumerate(labels):
    out(f"{name:<10}{prec[i]:>10.3f}{rec[i]:>10.3f}{f1[i]:>10.3f}{int(support[i]):>14}")
out(f"{'Macro avg':<10}{m_prec:>10.3f}{m_rec:>10.3f}{m_f1:>10.3f}")
out(f"{'Weighted':<10}{w_prec:>10.3f}{w_rec:>10.3f}{w_f1:>10.3f}")
out()
out("Confusion matrix (rows = saved label, columns = predicted)")
out(f"{'':<12}" + "".join(f"{('pred ' + n):>14}" for n in labels))
for i, name in enumerate(labels):
    out(f"{('true ' + name):<12}" + "".join(f"{int(v):>14}" for v in cm[i]))
out()
out("Caveats: the test windows are the later part of the same three batches")
out("the model trained on, so this measures following one jar over time, not")
out("recognizing a new sample. Fresh and Bahalina labels are doubtful, and pH")
out("is uncalibrated against a reference and follows temperature.")

with open("ml/metrics_report.txt", "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")

result = {
    "generated_at": datetime.now().isoformat(),
    "test_accuracy": round(float(acc_test), 3),
    "train_accuracy": round(float(acc_train), 3),
    "train_windows": len(train),
    "test_windows": len(test),
    "labels": labels,
    "precision": [round(float(v), 3) for v in prec],
    "recall": [round(float(v), 3) for v in rec],
    "f1": [round(float(v), 3) for v in f1],
    "support": [int(v) for v in support],
    "macro": {
        "precision": round(float(m_prec), 3),
        "recall": round(float(m_rec), 3),
        "f1": round(float(m_f1), 3),
    },
    "confusion_matrix": cm.tolist(),
}

with open("ml/metrics_report.json", "w", encoding="utf-8") as f:
    json.dump(result, f, indent=2)

print("\nSaved ml/metrics_report.txt and ml/metrics_report.json")