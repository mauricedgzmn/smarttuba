import 'package:intl/intl.dart';

import '../data/mock_dashboard_data.dart' show DataSourceType;
import '../models/brix_reading.dart';
import '../models/recommendation_item.dart';
import '../models/sensor_reading.dart';

/// RULE-BASED alerts. No AI model is involved.
/// All limits below are PROVISIONAL (not literature-sourced).
const double kTempMinC = 24;
const double kTempMaxC = 30;
const Duration kStaleAfter = Duration(minutes: 5);
const Duration kBrixEvery = Duration(hours: 24);

const double _glitchPhMin = 1;
const double _glitchPhMax = 14;
const double _glitchTempMin = 15;
const double _glitchTempMax = 40;

String _ago(Duration d) {
  if (d.inMinutes < 60) return '${d.inMinutes} min';
  if (d.inHours < 48) return '${d.inHours} h';
  return '${d.inDays} days';
}

String _when(DateTime t) => DateFormat('MMM d, h:mm a').format(t);

bool _validTime(DateTime t) => t.millisecondsSinceEpoch > 0;

RecommendationItem buildNoActiveBatchAlert(DateTime now) {
  return RecommendationItem(
    id: 'device:no-active-batch',
    severity: RecommendationSeverity.warning,
    title: 'ESP32 Not Assigned To A Batch',
    batchName: 'Device',
    createdAt: now,
    message: 'The ESP32 is not assigned to any batch, so its readings are '
        'not being saved. Create a batch (put the probes in the sample '
        'first) or choose an active batch.',
    source: DataSourceType.live,
  );
}

/// [brixReadings] must be oldest to newest.
List<RecommendationItem> buildRecommendations({
  required String batchId,
  required String batchName,
  required bool isMonitored,
  required SensorReading? latestReading,
  required List<BrixReading> brixReadings,
  required DateTime now,
}) {
  const source = DataSourceType.live;
  final items = <RecommendationItem>[];

  final r = latestReading;
  final DateTime? rTime =
      (r != null && _validTime(r.timestamp)) ? r.timestamp : null;

  final brix = brixReadings.where((b) => _validTime(b.timestamp)).toList();
  final BrixReading? latestBrix = brix.isEmpty ? null : brix.last;

  if (isMonitored) {
    if (r == null) {
      items.add(RecommendationItem(
        id: '$batchId:no-reading',
        severity: RecommendationSeverity.warning,
        title: 'No Sensor Readings',
        batchName: batchName,
        createdAt: now,
        message: 'No temperature or pH readings have been saved for this '
            'batch yet. Check that the ESP32 is powered, connected to Wi-Fi, '
            'and that the emulators are running.',
        source: source,
      ));
    } else {
      // A just-written reading can briefly have no server time.
      final Duration age =
          rTime == null ? Duration.zero : now.difference(rTime);

      if (age > kStaleAfter) {
        items.add(RecommendationItem(
          id: '$batchId:no-reading',
          severity: RecommendationSeverity.warning,
          title: 'No Recent Sensor Reading',
          batchName: batchName,
          createdAt: rTime ?? now,
          message: 'The newest reading is ${_ago(age)} old (alert after '
              '${kStaleAfter.inMinutes} min). Check that the ESP32 is '
              'powered and connected to Wi-Fi, and that the emulators are '
              'running.',
          source: source,
        ));
      } else {
        final t = r.temperature;
        final p = r.pH;

        if (p < _glitchPhMin ||
            p > _glitchPhMax ||
            t < _glitchTempMin ||
            t > _glitchTempMax) {
          items.add(RecommendationItem(
            id: '$batchId:glitch',
            severity: RecommendationSeverity.critical,
            title: 'Possible Sensor Glitch',
            batchName: batchName,
            createdAt: rTime ?? now,
            message: 'Latest reading: ${t.toStringAsFixed(1)} °C, pH '
                '${p.toStringAsFixed(2)}. This is outside the range the '
                'sensors normally report here. Check the probe wiring and '
                'that the probes are in the sample. A cold sample can also '
                'read low.',
            source: source,
          ));
        } else if (t > kTempMaxC) {
          items.add(RecommendationItem(
            id: '$batchId:temp-high',
            severity: RecommendationSeverity.warning,
            title: 'Temperature Above Provisional Range',
            batchName: batchName,
            createdAt: rTime ?? now,
            message: 'Temperature is ${t.toStringAsFixed(1)} °C, above the '
                'provisional ${kTempMinC.toStringAsFixed(0)}-'
                '${kTempMaxC.toStringAsFixed(0)} °C range (not literature-'
                'sourced). Consider a cooler spot, then check the next '
                'reading.',
            source: source,
          ));
        } else if (t < kTempMinC) {
          items.add(RecommendationItem(
            id: '$batchId:temp-low',
            severity: RecommendationSeverity.warning,
            title: 'Temperature Below Provisional Range',
            batchName: batchName,
            createdAt: rTime ?? now,
            message: 'Temperature is ${t.toStringAsFixed(1)} °C, below the '
                'provisional ${kTempMinC.toStringAsFixed(0)}-'
                '${kTempMaxC.toStringAsFixed(0)} °C range (not literature-'
                'sourced). Check that the container is away from drafts or '
                'cold spots, then check the next reading.',
            source: source,
          ));
        }
      }
    }

    if (brixReadings.isEmpty) {
      items.add(RecommendationItem(
        id: '$batchId:brix-due',
        severity: RecommendationSeverity.info,
        title: 'Brix Reading Due',
        batchName: batchName,
        createdAt: now,
        message: 'No Brix reading is recorded for this batch. Measure with '
            'the handheld refractometer and enter it using Record Brix.',
        source: source,
      ));
    } else if (latestBrix != null &&
        now.difference(latestBrix.timestamp) > kBrixEvery) {
      items.add(RecommendationItem(
        id: '$batchId:brix-due',
        severity: RecommendationSeverity.info,
        title: 'Brix Reading Due',
        batchName: batchName,
        createdAt: latestBrix.timestamp,
        message: 'The last Brix entry (${latestBrix.brix.toStringAsFixed(1)} '
            '°Bx) is ${_ago(now.difference(latestBrix.timestamp))} old '
            '(provisional interval: ${kBrixEvery.inHours} h). Measure with '
            'the handheld refractometer and enter it using Record Brix.',
        source: source,
      ));
    }
  } else {
    final String lastSensor = rTime != null
        ? 'Last sensor reading: ${_when(rTime)}.'
        : (r == null
            ? 'No sensor readings were saved for this batch.'
            : 'Last sensor reading time is not available yet.');
    final String lastBrix = latestBrix == null
        ? 'No Brix entries.'
        : 'Last Brix: ${latestBrix.brix.toStringAsFixed(1)} °Bx on '
            '${_when(latestBrix.timestamp)}.';

    items.add(RecommendationItem(
      id: '$batchId:not-monitored',
      severity: RecommendationSeverity.info,
      title: 'Not Monitored',
      batchName: batchName,
      createdAt: rTime ?? now,
      message: 'The ESP32 is on another batch, so no new temperature or pH '
          'readings are being saved for this one. $lastSensor $lastBrix '
          'Temperature and "no reading" alerts are off for this batch.',
      source: source,
    ));
  }

  // Brix trend: manual entries only, so it does not depend on pH.
  if (brix.length >= 2) {
    final first = brix.first;
    final last = brix.last;
    final diff = last.brix - first.brix;
    final span = last.timestamp.difference(first.timestamp);
    final String text = diff.abs() < 0.05
        ? 'Brix is unchanged at ${last.brix.toStringAsFixed(1)} °Bx'
        : 'Brix ${diff < 0 ? 'fell' : 'rose'} from '
            '${first.brix.toStringAsFixed(1)} to '
            '${last.brix.toStringAsFixed(1)} °Bx';
    items.add(RecommendationItem(
      id: '$batchId:brix-trend',
      severity: RecommendationSeverity.success,
      title: 'Brix Trend',
      batchName: batchName,
      createdAt: last.timestamp,
      message: '$text over ${_ago(span)} (${brix.length} manual refractometer '
          'entries). This is a trend note only. It does not decide the '
          'stage. Confirm with smell, taste and your own judgement.',
      source: source,
    ));
  }

  return items;
}
