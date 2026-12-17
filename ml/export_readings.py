import csv
import json
import re
import urllib.request
from datetime import datetime, timedelta, timezone

# Reads readings from the LOCAL Firestore emulator. It changes nothing.
# The project id "smart-tuba" comes from your emulator logs.
BASE = "http://127.0.0.1:8080/v1/projects/smart-tuba/databases/(default)/documents"
HEADERS = {"Authorization": "Bearer owner"}  # emulator-only admin access

MANILA = timezone(timedelta(hours=8))


def get_json(url):
    request = urllib.request.Request(url, headers=HEADERS)
    with urllib.request.urlopen(request) as response:
        return json.loads(response.read().decode("utf-8"))


def list_documents(path):
    """Returns every document in a collection, following pages."""
    documents = []
    token = None

    while True:
        url = f"{BASE}/{path}?pageSize=300"
        if token:
            url += f"&pageToken={token}"

        data = get_json(url)
        documents.extend(data.get("documents", []))

        token = data.get("nextPageToken")
        if not token:
            break

    return documents


def value_of(field):
    if field is None:
        return None
    if "doubleValue" in field:
        return float(field["doubleValue"])
    if "integerValue" in field:
        return float(field["integerValue"])
    if "stringValue" in field:
        return field["stringValue"]
    if "timestampValue" in field:
        return field["timestampValue"]
    return None


def parse_time(text):
    if not text:
        return None
    # Keep at most 6 fractional digits so datetime can read it.
    text = re.sub(r"(\.\d{6})\d+", r"\1", text).replace("Z", "+00:00")
    return datetime.fromisoformat(text)


def main():
    batches = list_documents("batches")
    print(f"Found {len(batches)} batch(es).\n")

    sensor_rows = []
    brix_rows = []

    for batch in batches:
        batch_id = batch["name"].split("/")[-1]
        fields = batch.get("fields", {})
        name = value_of(fields.get("batchName")) or ""
        stage = value_of(fields.get("stage")) or ""

        sensors = list_documents(f"batches/{batch_id}/sensor_readings")
        brix = list_documents(f"batches/{batch_id}/brix_readings")

        times = []

        for doc in sensors:
            f = doc.get("fields", {})
            t = parse_time(value_of(f.get("timestamp")))
            if t is None:
                continue
            times.append(t)
            sensor_rows.append({
                "batchId": batch_id,
                "batchName": name,
                "stage": stage,
                "timestamp_utc": t.astimezone(timezone.utc).isoformat(),
                "timestamp_manila": t.astimezone(MANILA).isoformat(),
                "temperature": value_of(f.get("temperature")),
                "pH": value_of(f.get("pH")),
            })

        for doc in brix:
            f = doc.get("fields", {})
            t = parse_time(value_of(f.get("timestamp")))
            if t is None:
                continue
            brix_rows.append({
                "batchId": batch_id,
                "batchName": name,
                "stage": stage,
                "timestamp_utc": t.astimezone(timezone.utc).isoformat(),
                "timestamp_manila": t.astimezone(MANILA).isoformat(),
                "brix": value_of(f.get("brix")),
                "notes": value_of(f.get("notes")) or "",
            })

        print(f"Batch: {name!r}  stage: {stage!r}  id: {batch_id}")
        print(f"  sensor readings: {len(sensors)}")
        if times:
            first = min(times).astimezone(MANILA).strftime("%Y-%m-%d %H:%M")
            last = max(times).astimezone(MANILA).strftime("%Y-%m-%d %H:%M")
            print(f"  from {first} to {last} (Manila time)")
        print(f"  brix readings: {len(brix)}\n")

    sensor_rows.sort(key=lambda r: (r["batchId"], r["timestamp_utc"]))
    brix_rows.sort(key=lambda r: (r["batchId"], r["timestamp_utc"]))

    with open("ml/sensor_readings_raw.csv", "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "batchId", "batchName", "stage", "timestamp_utc",
            "timestamp_manila", "temperature", "pH",
        ])
        writer.writeheader()
        writer.writerows(sensor_rows)

    with open("ml/brix_readings_raw.csv", "w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=[
            "batchId", "batchName", "stage", "timestamp_utc",
            "timestamp_manila", "brix", "notes",
        ])
        writer.writeheader()
        writer.writerows(brix_rows)

    print(f"Saved {len(sensor_rows)} sensor rows to ml/sensor_readings_raw.csv")
    print(f"Saved {len(brix_rows)} Brix rows to ml/brix_readings_raw.csv")


main()