import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../models/batch.dart';
import '../models/brix_reading.dart';
import '../models/sensor_reading.dart';

/// Thrown when an operation needs a signed-in user and there isn't one.
class NotSignedInException implements Exception {
  final String message;

  const NotSignedInException([
    this.message = 'You must be signed in to do this.',
  ]);

  @override
  String toString() => message;
}

/// Thrown when a batch doesn't exist or belongs to another user.
class BatchAccessException implements Exception {
  final String message;

  const BatchAccessException([
    this.message = 'Batch not found or you do not have access to it.',
  ]);

  @override
  String toString() => message;
}

/// Thrown when a reading value is outside the instrument's range.
class ReadingValidationException implements Exception {
  final String message;

  const ReadingValidationException(this.message);

  @override
  String toString() => message;
}

class BatchService {
  final CollectionReference<Map<String, dynamic>> _batchesRef =
      FirebaseFirestore.instance.collection('batches');

  final FirebaseAuth _auth = FirebaseAuth.instance;

  /// The one ESP32 currently used by SmartTuba.
  static const String _deviceId = 'smarttuba-esp32-01';

  String _requireUid() {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      throw const NotSignedInException();
    }

    return uid;
  }

  /// Confirms that the batch exists and belongs to the signed-in user.
  Future<void> _assertOwnsBatch(String batchId) async {
    final uid = _requireUid();
    final doc = await _batchesRef.doc(batchId).get();
    final data = doc.data();

    if (!doc.exists || data == null || data['userId'] != uid) {
      throw const BatchAccessException();
    }
  }

  // ====================== Batches ======================

  /// Creates a batch and automatically assigns the ESP32 to it.
  ///
  /// If the initial Brix value is greater than zero, it is also
  /// saved as the first document in brix_readings.
  Future<Batch> createBatch(Batch draft) async {
    final uid = _requireUid();

    final initialBrix = draft.sugarBrix;

    if (!initialBrix.isFinite || initialBrix < 0 || initialBrix > 32) {
      throw const ReadingValidationException(
        'Brix must be between 0 and 32 °Bx (refractometer range).',
      );
    }

    final docRef = _batchesRef.doc();

    final deviceRef =
        FirebaseFirestore.instance.collection('devices').doc(_deviceId);

    final writeBatch = FirebaseFirestore.instance.batch();

    writeBatch.set(docRef, {
      ...draft.toMap(),
      'userId': uid,
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    });

    writeBatch.set(
      deviceRef,
      {
        'activeBatchId': docRef.id,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );

    if (initialBrix > 0) {
      final brixDocRef = _brixRef(docRef.id).doc();

      final firstBrix = BrixReading(
        id: brixDocRef.id,
        batchId: docRef.id,
        brix: initialBrix,
        timestamp: DateTime.now(),
        notes: 'Initial reading from the batch form',
      );

      writeBatch.set(brixDocRef, firstBrix.toFirestore());
    }

    await writeBatch.commit();

    return draft.copyWith(
      id: docRef.id,
      userId: uid,
      status: 'active',
    );
  }

  /// Kept so existing callers continue to compile.
  Future<void> addBatch(Batch batch) async {
    await createBatch(batch);
  }

  /// Watches batches belonging to the signed-in user, newest first.
  Stream<List<Batch>> watchBatches() {
    final uid = _auth.currentUser?.uid;

    if (uid == null) {
      return Stream.value(<Batch>[]);
    }

    return _batchesRef
        .where('userId', isEqualTo: uid)
        .snapshots()
        .map((snapshot) {
      final list = snapshot.docs
          .map((doc) => Batch.fromMap(doc.id, doc.data()))
          .toList();

      list.sort((a, b) => b.startDate.compareTo(a.startDate));

      return list;
    });
  }

  /// NEW: Watches the batch currently assigned to the ESP32.
  ///
  /// Returns null when no batch is assigned.
  Stream<String?> watchActiveBatchId() {
    return FirebaseFirestore.instance
        .collection('devices')
        .doc(_deviceId)
        .snapshots()
        .map((snapshot) {
      final value = snapshot.data()?['activeBatchId'];

      return value is String && value.isNotEmpty ? value : null;
    });
  }

  /// NEW: Assigns the ESP32 to a batch owned by the signed-in user.
  ///
  /// This changes the assignment only. It does not move or delete
  /// existing sensor readings or Brix readings.
  Future<void> setActiveBatch(String batchId) async {
    await _assertOwnsBatch(batchId);

    final deviceRef =
        FirebaseFirestore.instance.collection('devices').doc(_deviceId);

    await deviceRef.set(
      {
        'activeBatchId': batchId,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  /// Returns null if the batch doesn't exist or belongs to another user.
  Future<Batch?> getBatch(String batchId) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return null;

    final doc = await _batchesRef.doc(batchId).get();

    if (!doc.exists) return null;

    final data = doc.data()!;

    if (data['userId'] != uid) return null;

    return Batch.fromMap(doc.id, data);
  }

  /// Updates a bottle photo link for a batch the user owns.
  Future<void> updateBottleImage(
    String batchId,
    String imageUrl,
  ) async {
    await _assertOwnsBatch(batchId);

    await _batchesRef.doc(batchId).update({
      'bottleImageUrl': imageUrl,
    });
  }

  /// NEW: Watches the batch's existing 'notes' field (used as the
  /// description on the batch page). Emits an empty string if it is empty.
  Stream<String> watchBatchNotes(String batchId) async* {
    await _assertOwnsBatch(batchId);

    yield* _batchesRef.doc(batchId).snapshots().map((snapshot) {
      final value = snapshot.data()?['notes'];

      return value is String ? value : '';
    });
  }

  /// NEW: Updates only the batch's existing 'notes' field.
  /// No other field is touched.
  Future<void> updateBatchNotes(
    String batchId,
    String notes,
  ) async {
    await _assertOwnsBatch(batchId);

    await _batchesRef.doc(batchId).update({
      'notes': notes.trim(),
    });
  }

  /// NEW: Edits the allowed details of a batch the user owns.
  ///
  /// Only these existing fields are written: batchName,
  /// fermentationTimeDays, containerType, coconutVariety, notes and,
  /// when [bottleImageUrl] is not null, bottleImageUrl.
  /// It never touches stage, startDate, sensorId, the ESP32 assignment,
  /// or any sensor/Brix readings.
  Future<void> updateBatchDetails(
    String batchId, {
    required String batchName,
    required int fermentationTimeDays,
    required String containerType,
    required String coconutVariety,
    required String notes,
    String? bottleImageUrl,
  }) async {
    final name = batchName.trim();

    if (name.isEmpty) {
      throw const ReadingValidationException('Batch name is required.');
    }

    if (fermentationTimeDays < 0) {
      throw const ReadingValidationException(
        'Fermentation days must be 0 or more.',
      );
    }

    await _assertOwnsBatch(batchId);

    final changes = <String, dynamic>{
      'batchName': name,
      'fermentationTimeDays': fermentationTimeDays,
      'containerType': containerType,
      'coconutVariety': coconutVariety,
      'notes': notes.trim(),
    };

    if (bottleImageUrl != null) {
      changes['bottleImageUrl'] = bottleImageUrl;
    }

    await _batchesRef.doc(batchId).update(changes);
  }

  /// Deletes a batch and its sensor and Brix readings.
  ///
  /// If this batch is assigned to the ESP32, the device is moved to
  /// another batch first. The batch document is deleted last.
  Future<void> deleteBatch(String batchId) async {
    await _assertOwnsBatch(batchId);

    await _moveDeviceAwayFrom(batchId);

    await _deleteCollection(_sensorRef(batchId));
    await _deleteCollection(_brixRef(batchId));

    await _batchesRef.doc(batchId).delete();
  }

  /// If the device is assigned to [batchId], reassigns it to the
  /// signed-in user's newest remaining batch.
  ///
  /// If no other batch exists, removes activeBatchId.
  Future<void> _moveDeviceAwayFrom(String batchId) async {
    final uid = _requireUid();

    final deviceRef =
        FirebaseFirestore.instance.collection('devices').doc(_deviceId);

    final deviceDoc = await deviceRef.get();

    if (deviceDoc.data()?['activeBatchId'] != batchId) {
      return;
    }

    final snapshot = await _batchesRef.where('userId', isEqualTo: uid).get();

    final remaining = snapshot.docs
        .where((doc) => doc.id != batchId)
        .map((doc) => Batch.fromMap(doc.id, doc.data()))
        .toList();

    remaining.sort((a, b) => b.startDate.compareTo(a.startDate));

    await deviceRef.set(
      {
        'activeBatchId':
            remaining.isEmpty ? FieldValue.delete() : remaining.first.id,
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
  }

  static const int _deletePageSize = 400;

  Future<void> _deleteCollection(
    CollectionReference<Map<String, dynamic>> ref,
  ) async {
    while (true) {
      final snapshot = await ref.limit(_deletePageSize).get();

      if (snapshot.docs.isEmpty) return;

      final writeBatch = FirebaseFirestore.instance.batch();

      for (final doc in snapshot.docs) {
        writeBatch.delete(doc.reference);
      }

      await writeBatch.commit();

      if (snapshot.docs.length < _deletePageSize) return;
    }
  }

  // ================== Sensor readings ==================
  // batches/{batchId}/sensor_readings/{autoId}

  CollectionReference<Map<String, dynamic>> _sensorRef(
    String batchId,
  ) {
    return _batchesRef.doc(batchId).collection('sensor_readings');
  }

  Future<SensorReading> addSensorReading({
    required String batchId,
    required double temperature,
    required double pH,
    required String sensorId,
    DateTime? timestamp,
  }) async {
    if (!temperature.isFinite || temperature < -55 || temperature > 125) {
      throw const ReadingValidationException(
        'Temperature must be between -55 and 125 °C (DS18B20 range).',
      );
    }

    if (!pH.isFinite || pH < 0 || pH > 14) {
      throw const ReadingValidationException(
        'pH must be between 0 and 14.',
      );
    }

    await _assertOwnsBatch(batchId);

    final docRef = _sensorRef(batchId).doc();

    final reading = SensorReading(
      id: docRef.id,
      batchId: batchId,
      sensorId: sensorId,
      temperature: temperature,
      pH: pH,
      timestamp: timestamp ?? DateTime.now(),
    );

    await docRef.set(reading.toFirestore());

    return reading;
  }

  Query<Map<String, dynamic>> _sensorQuery(
    String batchId,
    int? limit,
  ) {
    final base = _sensorRef(batchId);

    return limit == null
        ? base.orderBy('timestamp')
        : base.orderBy('timestamp', descending: true).limit(limit);
  }

  List<SensorReading> _mapSensor(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    bool reverse,
  ) {
    final list = snapshot.docs.map(SensorReading.fromFirestore).toList();

    return reverse ? list.reversed.toList() : list;
  }

  /// Returns sensor readings from oldest to newest.
  /// With [limit], returns the most recent N readings in chronological order.
  Future<List<SensorReading>> getSensorReadings(
    String batchId, {
    int? limit,
  }) async {
    await _assertOwnsBatch(batchId);

    final snapshot = await _sensorQuery(batchId, limit).get();

    return _mapSensor(snapshot, limit != null);
  }

  /// Real-time stream for sensor readings.
  Stream<List<SensorReading>> watchSensorReadings(
    String batchId, {
    int? limit,
  }) async* {
    await _assertOwnsBatch(batchId);

    yield* _sensorQuery(batchId, limit)
        .snapshots()
        .map((snapshot) => _mapSensor(snapshot, limit != null));
  }

  // ================= Manual Brix readings =================
  // batches/{batchId}/brix_readings/{autoId}
  // Brix is measured manually using the handheld refractometer.

  CollectionReference<Map<String, dynamic>> _brixRef(
    String batchId,
  ) {
    return _batchesRef.doc(batchId).collection('brix_readings');
  }

  Future<BrixReading> addBrixReading({
    required String batchId,
    required double brix,
    String notes = '',
    DateTime? timestamp,
  }) async {
    if (!brix.isFinite || brix < 0 || brix > 32) {
      throw const ReadingValidationException(
        'Brix must be between 0 and 32 °Bx (refractometer range).',
      );
    }

    await _assertOwnsBatch(batchId);

    final docRef = _brixRef(batchId).doc();

    final reading = BrixReading(
      id: docRef.id,
      batchId: batchId,
      brix: brix,
      timestamp: timestamp ?? DateTime.now(),
      notes: notes.trim(),
    );

    await docRef.set(reading.toFirestore());

    return reading;
  }

  Query<Map<String, dynamic>> _brixQuery(
    String batchId,
    int? limit,
  ) {
    final base = _brixRef(batchId);

    return limit == null
        ? base.orderBy('timestamp')
        : base.orderBy('timestamp', descending: true).limit(limit);
  }

  List<BrixReading> _mapBrix(
    QuerySnapshot<Map<String, dynamic>> snapshot,
    bool reverse,
  ) {
    final list = snapshot.docs.map(BrixReading.fromFirestore).toList();

    return reverse ? list.reversed.toList() : list;
  }

  Future<List<BrixReading>> getBrixReadings(
    String batchId, {
    int? limit,
  }) async {
    await _assertOwnsBatch(batchId);

    final snapshot = await _brixQuery(batchId, limit).get();

    return _mapBrix(snapshot, limit != null);
  }

  Stream<List<BrixReading>> watchBrixReadings(
    String batchId, {
    int? limit,
  }) async* {
    await _assertOwnsBatch(batchId);

    yield* _brixQuery(batchId, limit)
        .snapshots()
        .map((snapshot) => _mapBrix(snapshot, limit != null));
  }

  // ========== Old names, kept for compatibility ==========

  Future<void> addReading(
    String batchId,
    SensorReading reading,
  ) async {
    await addSensorReading(
      batchId: batchId,
      temperature: reading.temperature,
      pH: reading.pH,
      sensorId: reading.sensorId,
      timestamp: reading.timestamp,
    );
  }

  Stream<List<SensorReading>> watchReadings(String batchId) {
    return watchSensorReadings(batchId);
  }
}
