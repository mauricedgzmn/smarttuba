
const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { initializeApp } = require("firebase-admin/app");
const {
  getFirestore,
  FieldValue,
} = require("firebase-admin/firestore");

initializeApp();

const db = getFirestore();
const deviceToken = defineSecret("SMARTTUBA_DEVICE_TOKEN");

const EXPECTED_DEVICE_ID = "smarttuba-esp32-01";
const BATCH_ID_PATTERN = /^[A-Za-z0-9_-]{1,128}$/;

exports.receiveSensorReading = onRequest(
  {
    secrets: [deviceToken],
    maxInstances: 2,
    timeoutSeconds: 15,
  },
  async (req, res) => {
    res.set("Cache-Control", "no-store");

    if (req.method !== "POST") {
      return res.status(405).json({
        error: "POST requests only",
      });
    }

    const authorization = req.get("Authorization");

    if (
      !authorization ||
      authorization !== `Bearer ${deviceToken.value()}`
    ) {
      return res.status(401).json({
        error: "Unauthorized device",
      });
    }

    const { batchId, deviceId, pH, temperature } = req.body || {};

    if (deviceId !== EXPECTED_DEVICE_ID) {
      return res.status(401).json({
        error: "Unauthorized device",
      });
    }

    if (
      typeof batchId !== "string" ||
      !BATCH_ID_PATTERN.test(batchId) ||
      typeof pH !== "number" ||
      !Number.isFinite(pH) ||
      pH < 0 ||
      pH > 14 ||
      typeof temperature !== "number" ||
      !Number.isFinite(temperature) ||
      temperature < -55 ||
      temperature > 125
    ) {
      return res.status(400).json({
        error: "Invalid reading data",
      });
    }

    try {
      // 1. Read the active batch assignment for this ESP32.
      const deviceSnapshot = await db
        .collection("devices")
        .doc(EXPECTED_DEVICE_ID)
        .get();

      if (!deviceSnapshot.exists) {
        return res.status(403).json({
          error: "No device assignment found",
        });
      }

      const activeBatchId = deviceSnapshot.data().activeBatchId;

      // 2. Reject readings when no valid active batch is assigned.
      if (
        typeof activeBatchId !== "string" ||
        !BATCH_ID_PATTERN.test(activeBatchId)
      ) {
        return res.status(403).json({
          error: "No valid active batch assigned to this device",
        });
      }

      // 3. Always use the Firebase assignment.
      // Never fall back to the ESP32's hardcoded batchId.
      const targetBatchId = activeBatchId;

      const batchRef = db
        .collection("batches")
        .doc(targetBatchId);

      const batchSnapshot = await batchRef.get();

      if (!batchSnapshot.exists) {
        return res.status(404).json({
          error: "Active batch not found",
        });
      }

      // 4. Save the reading only to the assigned batch.
      await batchRef.collection("sensor_readings").add({
        pH,
        temperature,
        sensorId: EXPECTED_DEVICE_ID,
        timestamp: FieldValue.serverTimestamp(),
      });

      return res.status(201).json({
        success: true,
      });
    } catch (error) {
      console.error("Failed to save sensor reading:", error);

      return res.status(500).json({
        error: "Unable to save reading",
      });
    }
  }
);
