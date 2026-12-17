import csv
import statistics
from collections import defaultdict

# Reads ml/sensor_readings_raw.csv only. Changes nothing.
# Skips obvious glitch values (pH < 1 or temperature < 15) in this check.

data = defaultdict(lambda: ([], []))

with open("ml/sensor_readings_raw.csv", newline="", encoding="utf-8") as f:
    for row in csv.DictReader(f):
        temp = float(row["temperature"])
        ph = float(row["pH"])

        if ph < 1 or temp < 15:
            continue

        data[row["stage"]][0].append(temp)
        data[row["stage"]][1].append(ph)

for stage, (temps, phs) in data.items():
    correlation = statistics.correlation(temps, phs)
    slope = statistics.linear_regression(temps, phs).slope

    print(f"{stage:<9} rows {len(temps):5d}  "
          f"correlation {correlation:5.2f}  "
          f"pH change per +1 C: {slope:5.2f}")