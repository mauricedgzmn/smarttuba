import json
import re
import statistics
import time
import urllib.error
import urllib.request
from datetime import datetime, timedelta, timezone

import joblib
import numpy as np

# Reads the ACTIVE batch from the LOCAL Firestore emulator and writes:
#   devices/smarttuba-esp32-01/prediction/latest        (every cycle)
#   devices/smarttuba-esp32-01/prediction_history/{id}  (every 30 minutes)
# It never changes batches or readings.
# PROOF OF CONCEPT model: one batch per stage.

BASE = "http://127.0.0.1:8080/v1/projects/smart-tuba/databases/(default)/documents"
HEADERS = {
    "Authorization": "Bearer owner",  # emulator-only admin access
    "Content-Type": "application/json",
}
DEVICE_ID = "smarttuba-esp32-01"
INTERVAL_SECONDS = 60
HISTORY_EVERY_MINUTES = 30

bundle = joblib.load("ml/smarttuba_windows_rf.joblib")
model = bundle["model"]
WINDOW_MINUTES = bundle["window_minutes"]
MIN_READINGS = bundle["min_readings"]

with open("ml/model_info.json", encoding="utf-8") as f:
    info = json.load(f)

# Remembers when the last history entry was saved, and for which batch.
last_history = {"time": None, "batch": None}


def request_json(url, method="GET", body=None):
    data = json.dumps(body).encode("utf-8") if body is not None else None
    request = urllib.request.Request(
        url, data=data, headers=HEADERS, method=method
    )
    with urllib.request.urlopen(request) as response:
        return json.loads(response.read().decode("utf-8"))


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
    text = re.sub(r"(\.\d{6})\d+", r"\1", text).replace("Z", "+00:00")
    return datetime.fromisoformat(text)


def iso(moment):
    return moment.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.%fZ")


# Firestore REST value helpers
def s(value):
    return {"stringValue": str(value)}


def d(value):
    return {"doubleValue": float(value)}


def i(value):
    return {"integerValue": str(int(value))}


def b(value):
    return {"booleanValue": bool(value)}


def ts(moment):
    return {"timestampValue": iso(moment)}


def m(mapping):
    return {"mapValue": {"fields": mapping}}


def get_active_batch_id():
    try:
        doc = request_json(f"{BASE}/devices/{DEVICE_ID}")
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise

    value = doc.get("fields", {}).get("activeBatchId")
    return value_of(value) if value else None


def get_batch(batch_id):
    try:
        doc = request_json(f"{BASE}/batches/{batch_id}")
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return None
        raise

    fields = doc.get("fields", {})
    return {
        "name": value_of(fields.get("batchName")) or batch_id,
        "stage": value_of(fields.get("stage")) or "",
    }


def get_recent_readings(batch_id, since):
    query = {
        "structuredQuery": {
            "from": [{"collectionId": "sensor_readings"}],
            "where": {
                "fieldFilter": {
                    "field": {"fieldPath": "timestamp"},
                    "op": "GREATER_THAN_OR_EQUAL",
                    "value": {"timestampValue": iso(since)},
                }
            },
            "orderBy": [
                {"field": {"fieldPath": "timestamp"}, "direction": "ASCENDING"}
            ],
            "limit": 2000,
        }
    }

    result = request_json(
        f"{BASE}/batches/{batch_id}:runQuery", method="POST", body=query
    )

    readings = []

    for item in result:
        doc = item.get("document")
        if not doc:
            continue

        fields = doc.get("fields", {})
        when = value_of(fields.get("timestamp"))
        temp = value_of(fields.get("temperature"))
        ph = value_of(fields.get("pH"))

        if when is None or temp is None or ph is None:
            continue

        # Same glitch filter as training.
        if ph < 1 or ph > 14 or temp < 15 or temp > 40:
            continue

        readings.append((parse_time(when), temp, ph))

    return readings


def compute_features(readings):
    temps = [r[1] for r in readings]
    phs = [r[2] for r in readings]
    hours = [(r[0] - readings[0][0]).total_seconds() / 3600 for r in readings]

    slope = 0.0
    if max(hours) > min(hours):
        slope = statistics.linear_regression(hours, phs).slope

    return {
        "mean_temp": statistics.mean(temps),
        "mean_ph": statistics.mean(phs),
        "ph_std": statistics.pstdev(phs),
        "ph_slope": slope,
    }


def write_prediction(fields):
    request_json(
        f"{BASE}/devices/{DEVICE_ID}/prediction/latest",
        method="PATCH",
        body={"fields": fields},
    )


def history_is_due(batch_id, now):
    if last_history["time"] is None:
        return True
    if last_history["batch"] != batch_id:
        return True
    elapsed = now - last_history["time"]
    return elapsed >= timedelta(minutes=HISTORY_EVERY_MINUTES)


def write_history(fields):
    # POST to the collection = Firestore picks a new document id.
    request_json(
        f"{BASE}/devices/{DEVICE_ID}/prediction_history",
        method="POST",
        body={"fields": fields},
    )


def run_once():
    now = datetime.now(timezone.utc)
    batch_id = get_active_batch_id()

    if not batch_id:
        write_prediction({
            "status": s("no_batch"),
            "predictedAt": ts(now),
        })
        print(f"{now:%H:%M:%S}  no active batch")
        return

    batch = get_batch(batch_id)

    if batch is None:
        write_prediction({
            "status": s("no_batch"),
            "predictedAt": ts(now),
        })
        print(f"{now:%H:%M:%S}  active batch not found")
        return

    since = now - timedelta(minutes=WINDOW_MINUTES)
    readings = get_recent_readings(batch_id, since)

    base_fields = {
        "batchId": s(batch_id),
        "batchName": s(batch["name"]),
        "savedStage": s(batch["stage"]),
        "predictedAt": ts(now),
        "readingCount": i(len(readings)),
        "minReadings": i(MIN_READINGS),
        "windowMinutes": i(WINDOW_MINUTES),
        "testAccuracy": d(info["test_accuracy"]),
        "testWindows": i(info["test_windows"]),
        "modelTrainedAt": s(info["trained_at"]),
        "importances": m({k: d(v) for k, v in info["importances"].items()}),
    }

    if len(readings) < MIN_READINGS:
        base_fields["status"] = s("collecting")
        write_prediction(base_fields)
        print(
            f"{now:%H:%M:%S}  {batch['name']}: collecting "
            f"({len(readings)}/{MIN_READINGS} readings)"
        )
        return

    f = compute_features(readings)
    x = np.array([[f["mean_temp"], f["mean_ph"], f["ph_std"], f["ph_slope"]]])

    probabilities = model.predict_proba(x)[0]
    classes = [str(c) for c in model.classes_]
    best = int(np.argmax(probabilities))
    stage = classes[best]
    confidence = float(probabilities[best])
    matches = stage == batch["stage"]

    base_fields.update({
        "status": s("ok"),
        "predictedStage": s(stage),
        "confidence": d(confidence),
        "matchesSavedStage": b(matches),
        "probabilities": m({c: d(p) for c, p in zip(classes, probabilities)}),
        "meanTemperature": d(f["mean_temp"]),
        "meanPh": d(f["mean_ph"]),
        "phVariation": d(f["ph_std"]),
        "phSlopePerHour": d(f["ph_slope"]),
    })

    write_prediction(base_fields)

    print(
        f"{now:%H:%M:%S}  {batch['name']}: predicted {stage} "
        f"({confidence * 100:.0f}% of trees), saved stage {batch['stage']}, "
        f"{len(readings)} readings"
    )

    # Save one history entry every HISTORY_EVERY_MINUTES (and on restart or
    # when the active batch changes).
    if history_is_due(batch_id, now):
        write_history({
            "batchId": s(batch_id),
            "batchName": s(batch["name"]),
            "savedStage": s(batch["stage"]),
            "predictedStage": s(stage),
            "confidence": d(confidence),
            "matchesSavedStage": b(matches),
            "predictedAt": ts(now),
            "meanTemperature": d(f["mean_temp"]),
            "meanPh": d(f["mean_ph"]),
            "readingCount": i(len(readings)),
        })
        last_history["time"] = now
        last_history["batch"] = batch_id
        print(f"{now:%H:%M:%S}  history entry saved")


print("Live prediction running. Press Ctrl+C to stop.")
print(f"Updates every {INTERVAL_SECONDS} seconds.")
print(f"History entry every {HISTORY_EVERY_MINUTES} minutes.\n")

while True:
    try:
        run_once()
    except Exception as error:  # keep running if one cycle fails
        print(f"{datetime.now():%H:%M:%S}  error: {error}")

    time.sleep(INTERVAL_SECONDS)