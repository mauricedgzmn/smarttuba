import 'package:cloud_firestore/cloud_firestore.dart';

enum FermentationStage { fresh, bahal, bahalina }

extension FermentationStageX on FermentationStage {
  String get label {
    switch (this) {
      case FermentationStage.fresh:
        return 'Fresh';
      case FermentationStage.bahal:
        return 'Bahal';
      case FermentationStage.bahalina:
        return 'Bahalina';
    }
  }
}

class Batch {
  final String id;

  /// Firebase Auth UID of the owner. Set by BatchService on create.
  final String userId;

  /// Lifecycle status: 'active' or 'completed'. (Separate from [stage].)
  final String status;

  /// Server timestamp. Null briefly on a just-written local snapshot.
  final DateTime? createdAt;

  final String batchName;
  final DateTime startDate;
  final String sensorId;
  final String containerType;
  final String coconutVariety;
  final String location;
  final String notes;
  final FermentationStage stage;

  /// Download URL of the bottle photo in Firebase Storage.
  /// Empty string when the producer didn't upload one.
  final String bottleImageUrl;

  // Manually entered initial readings from the form (not sensor data).
  final double temperature;
  final double pH;
  final double sugarBrix;
  final int fermentationTimeDays;

  Batch({
    required this.id,
    this.userId = '',
    this.status = 'active',
    this.createdAt,
    required this.batchName,
    required this.startDate,
    required this.sensorId,
    required this.containerType,
    required this.coconutVariety,
    required this.location,
    this.notes = '',
    this.bottleImageUrl = '',
    required this.stage,
    required this.temperature,
    required this.pH,
    required this.sugarBrix,
    required this.fermentationTimeDays,
  });

  Batch copyWith({String? id, String? userId, String? status}) {
    return Batch(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      status: status ?? this.status,
      createdAt: createdAt,
      batchName: batchName,
      startDate: startDate,
      sensorId: sensorId,
      containerType: containerType,
      coconutVariety: coconutVariety,
      location: location,
      notes: notes,
      bottleImageUrl: bottleImageUrl,
      stage: stage,
      temperature: temperature,
      pH: pH,
      sugarBrix: sugarBrix,
      fermentationTimeDays: fermentationTimeDays,
    );
  }

  /// Fields written to Firestore. userId and createdAt are added by
  /// BatchService (createdAt uses the server clock).
  Map<String, dynamic> toMap() {
    return {
      'batchName': batchName,
      'startDate': Timestamp.fromDate(startDate),
      'status': status,
      'sensorId': sensorId,
      'containerType': containerType,
      'coconutVariety': coconutVariety,
      'location': location,
      'notes': notes,
      'bottleImageUrl': bottleImageUrl,
      'stage': stage.name,
      'temperature': temperature,
      'pH': pH,
      'sugarBrix': sugarBrix,
      'fermentationTimeDays': fermentationTimeDays,
    };
  }

  /// Accepts Timestamp (new docs) and ISO strings (older docs).
  static DateTime? _toDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is String) return DateTime.tryParse(v);
    return null;
  }

  factory Batch.fromMap(String id, Map<String, dynamic> map) {
    return Batch(
      id: id,
      userId: map['userId'] ?? '',
      status: map['status'] ?? 'active',
      createdAt: _toDate(map['createdAt']),
      batchName: map['batchName'] ?? '',
      startDate: _toDate(map['startDate']) ?? DateTime.now(),
      sensorId: map['sensorId'] ?? '',
      containerType: map['containerType'] ?? '',
      coconutVariety: map['coconutVariety'] ?? '',
      location: map['location'] ?? '',
      notes: map['notes'] ?? '',
      bottleImageUrl: map['bottleImageUrl'] ?? '',
      stage: FermentationStage.values.firstWhere(
        (s) => s.name == map['stage'],
        orElse: () => FermentationStage.fresh,
      ),
      temperature: (map['temperature'] ?? 0).toDouble(),
      pH: (map['pH'] ?? 0).toDouble(),
      sugarBrix: (map['sugarBrix'] ?? 0).toDouble(),
      fermentationTimeDays: (map['fermentationTimeDays'] ?? 0).toInt(),
    );
  }
}
