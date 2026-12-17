import csv
import statistics
from collections import defaultdict
from datetime import datetime

# Prints 30-minute averages for the Bahalina batch on Oct 29-30, 2026.
# Reads ml/sensor_readings_raw.csv only. Changes nothing.

buckets = defaultdict(list)

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        if row["stage"] != "bahalina":
            continue

        when = datetime.fromisoformat(row["timestamp_manila"]).replace(tzinfo=None)

        key = when.replace(
            minute=0 if when.minute < 30 else 30,
            second=0,
            microsecond=0,
        )
        buckets[key].append((float(row["temperature"]), float(row["pH"])))

print("Bahalina (Manila time), 30-minute averages")
print("time          n    temp    pH")

for key in sorted(buckets):
    values = buckets[key]
    temp = statistics.mean(v[0] for v in values)
    ph = statistics.mean(v[1] for v in values)
    print(f"{key:%b %d %H:%M}  {len(values):4d}  {temp:6.2f}  {ph:5.2f}")