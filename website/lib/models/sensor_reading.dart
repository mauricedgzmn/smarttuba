import 'package:cloud_firestore/cloud_firestore.dart';

/// One temperature + pH reading for a batch.
/// Stored at batches/{batchId}/sensor_readings/{readingId}.
/// Brix is NOT here: it is manual and lives in brix_readings.
class SensorReading {
  final String id;
  final String batchId;
  final String sensorId; // e.g. ESP32 id; 'manual-entry' if typed by hand
  final double temperature; // °C (DS18B20)
  final double pH; // PH-4502C
  final DateTime timestamp;

  const SensorReading({
    required this.id,
    required this.batchId,
    required this.sensorId,
    required this.temperature,
    required this.pH,
    required this.timestamp,
  });

  /// id and batchId are not stored; they come from the document path.
  Map<String, dynamic> toFirestore() {
    return {
      'temperature': temperature,
      'pH': pH,
      'sensorId': sensorId,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }

  factory SensorReading.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final map = doc.data() ?? <String, dynamic>{};
    return SensorReading(
      id: doc.id,
      batchId: doc.reference.parent.parent?.id ?? '',
      sensorId: map['sensorId'] ?? '',
      temperature: (map['temperature'] as num?)?.toDouble() ?? 0,
      pH: (map['pH'] as num?)?.toDouble() ?? 0,
      timestamp: _toDate(map['timestamp']),
    );
  }

  static DateTime _toDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is String) {
      return DateTime.tryParse(v) ?? DateTime.fromMillisecondsSinceEpoch(0);
    }
    return DateTime.fromMillisecondsSinceEpoch(0);
  }

  // Provisional thresholds (not yet sourced from literature).
  String get pHStatus {
    if (pH < 3.0 || pH > 6.5) return 'Warning';
    return 'Normal';
  }

  String get temperatureStatus {
    if (temperature < 24 || temperature > 32) return 'Warning';
    return 'Normal';
  }
}
