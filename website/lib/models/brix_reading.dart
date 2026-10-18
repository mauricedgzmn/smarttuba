import 'package:cloud_firestore/cloud_firestore.dart';

/// One MANUAL Brix reading from the handheld refractometer (0–32 °Bx).
/// Stored at batches/{batchId}/brix_readings/{readingId}.
class BrixReading {
  final String id;
  final String batchId;
  final double brix;
  final DateTime timestamp;
  final String notes;

  const BrixReading({
    required this.id,
    required this.batchId,
    required this.brix,
    required this.timestamp,
    this.notes = '',
  });

  Map<String, dynamic> toFirestore() {
    return {
      'brix': brix,
      'timestamp': Timestamp.fromDate(timestamp),
      'notes': notes,
    };
  }

  factory BrixReading.fromFirestore(
      DocumentSnapshot<Map<String, dynamic>> doc) {
    final map = doc.data() ?? <String, dynamic>{};
    final ts = map['timestamp'];
    return BrixReading(
      id: doc.id,
      batchId: doc.reference.parent.parent?.id ?? '',
      brix: (map['brix'] as num?)?.toDouble() ?? 0,
      timestamp: ts is Timestamp
          ? ts.toDate()
          : DateTime.fromMillisecondsSinceEpoch(0),
      notes: map['notes'] ?? '',
    );
  }
}
