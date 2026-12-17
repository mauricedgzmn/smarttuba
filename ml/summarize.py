import csv
import statistics
from collections import defaultdict
from datetime import datetime

# Reads ml/sensor_readings_raw.csv and ml/brix_readings_raw.csv only.
# Changes nothing.


def to_float(text):
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def summary(values):
    values = [v for v in values if v is not None]
    if not values:
        return "n/a"
    return (
        f"min {min(values):.2f}  mean {statistics.mean(values):.2f}  "
        f"max {max(values):.2f}"
    )


batches = defaultdict(list)

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        batches[(row["batchName"], row["stage"])].append(
            {
                "time": datetime.fromisoformat(row["timestamp_manila"]),
                "temperature": to_float(row["temperature"]),
                "pH": to_float(row["pH"]),
            }
        )

for (name, stage), rows in batches.items():
    rows.sort(key=lambda r: r["time"])
    start = rows[0]["time"]

    print("=" * 70)
    print(f"{name}  (stage saved: {stage})  rows: {len(rows)}")
    print(f"  temperature: {summary([r['temperature'] for r in rows])}")
    print(f"  pH:          {summary([r['pH'] for r in rows])}")
    print("  4-hour blocks (Manila time): count, mean temp, mean pH")

    blocks = defaultdict(list)
    for r in rows:
        hours = (r["time"] - start).total_seconds() / 3600
        blocks[int(hours // 4)].append(r)

    for index in sorted(blocks):
        block = blocks[index]
        temps = [r["temperature"] for r in block if r["temperature"] is not None]
        phs = [r["pH"] for r in block if r["pH"] is not None]
        label = block[0]["time"].strftime("%b %d %H:%M")
        print(
            f"    {label}  n={len(block):4d}  "
            f"temp {statistics.mean(temps):.2f}  pH {statistics.mean(phs):.2f}"
        )

print("=" * 70)
print("Brix entries:")

with open("ml/brix_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        when = datetime.fromisoformat(row["timestamp_manila"])
        print(
            f"  {row['batchName']:<24} {when:%b %d %H:%M}  "
            f"{row['brix']} Bx  {row['notes']}"
        )