import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/batch.dart';
import '../models/brix_reading.dart';
import '../models/sensor_reading.dart';

/// Thrown when an operation needs a signed-in user and there isn't one.
class NotSignedInException implements Exception {
  final String message;
  const NotSignedInException(
      [this.message = 'You must be signed in to do this.']);
  @override
  String toString() => message;
}

/// Thrown when a batch doesn't exist or belongs to another user.
/// (Same message for both so we don't reveal which batches exist.)
class BatchAccessException implements Exception {
  final String message;
  const BatchAccessException(
      [this.message = 'Batch not found or you do not have access to it.']);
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

  String _requireUid() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw const NotSignedInException();
    return uid;
  }

  /// Confirms the batch exists and belongs to the signed-in user.
  Future<void> _assertOwnsBatch(String batchId) async {
    final uid = _requireUid();
    final doc = await _batchesRef.doc(batchId).get();
    final data = doc.data();
    if (!doc.exists || data == null || data['userId'] != uid) {
      throw const BatchAccessException();
    }
  }

  // ====================== Batches ======================

  /// Creates batches/{autoId} owned by the signed-in user.
  /// Note: temperature / pH / sugarBrix / sensorId on the batch document are
  /// manually entered INITIAL values, not sensor history. History goes in
  /// sensor_readings and brix_readings.
  Future<Batch> createBatch(Batch draft) async {
    final uid = _requireUid();
    final docRef = _batchesRef.doc(); // auto-generated ID
    await docRef.set({
      ...draft.toMap(),
      'userId': uid,
      'status': 'active',
      'createdAt': FieldValue.serverTimestamp(),
    });
    return draft.copyWith(id: docRef.id, userId: uid, status: 'active');
  }

  /// Kept so any existing caller still compiles.
  Future<void> addBatch(Batch batch) async {
    await createBatch(batch);
  }

  /// Only the signed-in user's batches, newest first (sorted in Dart so no
  /// composite index is needed).
  Stream<List<Batch>> watchBatches() {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return Stream.value(<Batch>[]);

    return _batchesRef.where('userId', isEqualTo: uid).snapshots().map(
      (snapshot) {
        final list = snapshot.docs
            .map((doc) => Batch.fromMap(doc.id, doc.data()))
            .toList();
        list.sort((a, b) => b.startDate.compareTo(a.startDate));
        return list;
      },
    );
  }

  /// Returns null if the batch doesn't exist or belongs to someone else.
  Future<Batch?> getBatch(String batchId) async {
    final uid = _auth.currentUser?.uid;
    if (uid == null) return null;
    final doc = await _batchesRef.doc(batchId).get();
    if (!doc.exists) return null;
    final data = doc.data()!;
    if (data['userId'] != uid) return null;
    return Batch.fromMap(doc.id, data);
  }

  /// Deletes a batch AND its sensor_readings and brix_readings.
  ///
  /// Firestore does not delete subcollections when a parent is deleted, so
  /// they are removed explicitly first. The batch document is deleted LAST:
  /// if something fails midway the batch still exists, the user can retry,
  /// and no orphaned readings are left under a missing parent.
  ///
  /// LIMITATION: this runs on the client in pages of [_deletePageSize]
  /// documents, and it is not one atomic transaction across pages. That is
  /// fine for a capstone-sized dataset. For large production data, use a
  /// Cloud Function / Firebase "recursive delete" instead.
  Future<void> deleteBatch(String batchId) async {
    await _assertOwnsBatch(batchId); // throws if not signed in / not yours

    await _deleteCollection(_sensorRef(batchId));
    await _deleteCollection(_brixRef(batchId));
    await _batchesRef.doc(batchId).delete();
  }

  static const int _deletePageSize = 400; // Firestore limit is 500 per commit

  Future<void> _deleteCollection(
      CollectionReference<Map<String, dynamic>> ref) async {
    while (true) {
      final snap = await ref.limit(_deletePageSize).get();
      if (snap.docs.isEmpty) return;

      final writeBatch = FirebaseFirestore.instance.batch();
      for (final doc in snap.docs) {
        writeBatch.delete(doc.reference);
      }
      await writeBatch.commit();

      if (snap.docs.length < _deletePageSize) return;
    }
  }

  // ================== Sensor readings ==================
  // batches/{batchId}/sensor_readings/{autoId}
  // temperature (DS18B20) + pH (PH-4502C). Written by the ESP32 later.

  CollectionReference<Map<String, dynamic>> _sensorRef(String batchId) =>
      _batchesRef.doc(batchId).collection('sensor_readings');

  Future<SensorReading> addSensorReading({
    required String batchId,
    required double temperature,
    required double pH,
    required String sensorId,
    DateTime? timestamp,
  }) async {
    if (!temperature.isFinite || temperature < -55 || temperature > 125) {
      throw const ReadingValidationException(
          'Temperature must be between -55 and 125 °C (DS18B20 range).');
    }
    if (!pH.isFinite || pH < 0 || pH > 14) {
      throw const ReadingValidationException('pH must be between 0 and 14.');
    }
    await _assertOwnsBatch(batchId);

    final docRef = _sensorRef(batchId).doc(); // auto-generated ID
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

  Query<Map<String, dynamic>> _sensorQuery(String batchId, int? limit) {
    final base = _sensorRef(batchId);
    return limit == null
        ? base.orderBy('timestamp')
        : base.orderBy('timestamp', descending: true).limit(limit);
  }

  List<SensorReading> _mapSensor(
      QuerySnapshot<Map<String, dynamic>> snap, bool reverse) {
    final list = snap.docs.map(SensorReading.fromFirestore).toList();
    return reverse ? list.reversed.toList() : list;
  }

  /// Oldest → newest. With [limit], returns the most recent N, still oldest → newest.
  Future<List<SensorReading>> getSensorReadings(String batchId,
      {int? limit}) async {
    await _assertOwnsBatch(batchId);
    final snap = await _sensorQuery(batchId, limit).get();
    return _mapSensor(snap, limit != null);
  }

  /// Real-time stream for the future Live Monitoring page.
  Stream<List<SensorReading>> watchSensorReadings(String batchId,
      {int? limit}) async* {
    await _assertOwnsBatch(batchId);
    yield* _sensorQuery(batchId, limit)
        .snapshots()
        .map((snap) => _mapSensor(snap, limit != null));
  }

  // ================= Manual Brix readings =================
  // batches/{batchId}/brix_readings/{autoId}
  // Typed in from the handheld refractometer. NOT from the ESP32.

  CollectionReference<Map<String, dynamic>> _brixRef(String batchId) =>
      _batchesRef.doc(batchId).collection('brix_readings');

  Future<BrixReading> addBrixReading({
    required String batchId,
    required double brix,
    String notes = '',
    DateTime? timestamp,
  }) async {
    if (!brix.isFinite || brix < 0 || brix > 32) {
      throw const ReadingValidationException(
          'Brix must be between 0 and 32 °Bx (refractometer range).');
    }
    await _assertOwnsBatch(batchId);

    final docRef = _brixRef(batchId).doc(); // auto-generated ID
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

  Query<Map<String, dynamic>> _brixQuery(String batchId, int? limit) {
    final base = _brixRef(batchId);
    return limit == null
        ? base.orderBy('timestamp')
        : base.orderBy('timestamp', descending: true).limit(limit);
  }

  List<BrixReading> _mapBrix(
      QuerySnapshot<Map<String, dynamic>> snap, bool reverse) {
    final list = snap.docs.map(BrixReading.fromFirestore).toList();
    return reverse ? list.reversed.toList() : list;
  }

  Future<List<BrixReading>> getBrixReadings(String batchId,
      {int? limit}) async {
    await _assertOwnsBatch(batchId);
    final snap = await _brixQuery(batchId, limit).get();
    return _mapBrix(snap, limit != null);
  }

  Stream<List<BrixReading>> watchBrixReadings(String batchId,
      {int? limit}) async* {
    await _assertOwnsBatch(batchId);
    yield* _brixQuery(batchId, limit)
        .snapshots()
        .map((snap) => _mapBrix(snap, limit != null));
  }

  // ========== Old names, kept so existing callers compile ==========

  Future<void> addReading(String batchId, SensorReading reading) async {
    await addSensorReading(
      batchId: batchId,
      temperature: reading.temperature,
      pH: reading.pH,
      sensorId: reading.sensorId,
      timestamp: reading.timestamp,
    );
  }

  Stream<List<SensorReading>> watchReadings(String batchId) =>
      watchSensorReadings(batchId);
}
