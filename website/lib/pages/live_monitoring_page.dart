import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../widgets/app_shell.dart';
import '../widgets/charts/trend_chart.dart';
import '../widgets/reading_history_card.dart';

enum _SensorKey { temperature, ph, brix }

class _SensorInfo {
  final _SensorKey key;
  final String name;
  final String shortName;
  final String unit;
  final Color color;
  final IconData icon;
  final String hardware;
  final String instrumentRange;
  final double? refMin;
  final double? refMax;
  final int decimals;
  final bool manual;

  const _SensorInfo({
    required this.key,
    required this.name,
    required this.shortName,
    required this.unit,
    required this.color,
    required this.icon,
    required this.hardware,
    required this.instrumentRange,
    required this.decimals,
    this.refMin,
    this.refMax,
    this.manual = false,
  });

  String get refLabel {
    if (refMin == null || refMax == null) {
      return 'No reference range set';
    }
    return 'Provisional target: $refMin–$refMax $unit';
  }
}

const _sensors = <_SensorInfo>[
  _SensorInfo(
    key: _SensorKey.temperature,
    name: 'Temperature',
    shortName: 'Temp',
    unit: '°C',
    color: Color(0xFFF97316),
    icon: Icons.thermostat,
    hardware: 'DS18B20',
    instrumentRange: '-55 to 125 °C',
    refMin: 24,
    refMax: 30,
    decimals: 2,
  ),
  _SensorInfo(
    key: _SensorKey.ph,
    name: 'pH',
    shortName: 'pH',
    unit: 'pH',
    color: Color(0xFF0D9488),
    icon: Icons.water_drop_outlined,
    hardware: 'PH-4502C + E201-BNC',
    instrumentRange: '0–14 pH',
    refMin: 4.0,
    refMax: 4.5,
    decimals: 2,
  ),
  _SensorInfo(
    key: _SensorKey.brix,
    name: 'Brix (Sugar)',
    shortName: 'Brix',
    unit: '°Bx',
    color: Color(0xFFEAB308),
    icon: Icons.science_outlined,
    hardware: 'Handheld refractometer',
    instrumentRange: '0–32 °Bx',
    decimals: 1,
    manual: true,
  ),
];

class _SensorReading {
  final double? temperature;
  final double? ph;
  final DateTime? timestamp;

  const _SensorReading({
    required this.temperature,
    required this.ph,
    required this.timestamp,
  });

  factory _SensorReading.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final rawTimestamp = data['timestamp'];

    return _SensorReading(
      temperature: (data['temperature'] as num?)?.toDouble(),
      ph: (data['pH'] as num?)?.toDouble(),
      timestamp: rawTimestamp is Timestamp ? rawTimestamp.toDate() : null,
    );
  }
}

class _BrixReading {
  final double value;
  final DateTime? timestamp;

  const _BrixReading({
    required this.value,
    required this.timestamp,
  });

  factory _BrixReading.fromDocument(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final rawTimestamp = data['timestamp'];

    return _BrixReading(
      value: (data['brix'] as num?)?.toDouble() ?? 0,
      timestamp: rawTimestamp is Timestamp ? rawTimestamp.toDate() : null,
    );
  }
}

// One row in the Recent Readings table.
// - A live ESP32 row has temperature and/or pH (brix is null).
// - A manual Brix row has brix (temperature and pH are null).
class _RecentReading {
  final DateTime timestamp;
  final double? temperature;
  final double? ph;
  final double? brix;
  final String source;

  const _RecentReading({
    required this.timestamp,
    required this.source,
    this.temperature,
    this.ph,
    this.brix,
  });

  bool get isBrix => brix != null;

  String get measurement => isBrix ? 'Brix (Sugar)' : 'Live Sensor';
}

class LiveMonitoringPage extends StatefulWidget {
  const LiveMonitoringPage({super.key});

  @override
  State<LiveMonitoringPage> createState() => _LiveMonitoringPageState();
}

class _LiveMonitoringPageState extends State<LiveMonitoringPage> {
  static const String _deviceId = 'smarttuba-esp32-01';

  _SensorKey _selected = _SensorKey.temperature;

  // Recent Readings is collapsed by default.
  bool _recentExpanded = false;

  Stream<DocumentSnapshot<Map<String, dynamic>>> get _deviceStream =>
      FirebaseFirestore.instance
          .collection('devices')
          .doc(_deviceId)
          .snapshots();

  Stream<DocumentSnapshot<Map<String, dynamic>>> _batchStream(
    String batchId,
  ) {
    return FirebaseFirestore.instance
        .collection('batches')
        .doc(batchId)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _readingsStream(
    String batchId,
  ) {
    return FirebaseFirestore.instance
        .collection('batches')
        .doc(batchId)
        .collection('sensor_readings')
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> _brixStream(
    String batchId,
  ) {
    return FirebaseFirestore.instance
        .collection('batches')
        .doc(batchId)
        .collection('brix_readings')
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots();
  }

  _SensorInfo get _selectedInfo =>
      _sensors.firstWhere((sensor) => sensor.key == _selected);

  double? _currentValue(
    _SensorKey key,
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    if (key == _SensorKey.brix) {
      return brixReadings.isEmpty ? null : brixReadings.first.value;
    }

    if (readings.isEmpty) return null;

    switch (key) {
      case _SensorKey.temperature:
        return readings.first.temperature;
      case _SensorKey.ph:
        return readings.first.ph;
      case _SensorKey.brix:
        return brixReadings.isEmpty ? null : brixReadings.first.value;
    }
  }

  // Use the actual Firestore timestamps as the X coordinates.
  // The chart receives Unix epoch milliseconds for every measurement.
  List<FlSpot> _trendData(
    _SensorKey key,
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    if (key == _SensorKey.brix) {
      final ordered = brixReadings
          .where((reading) => reading.timestamp != null)
          .toList()
        ..sort((a, b) => a.timestamp!.compareTo(b.timestamp!));

      return [
        for (final reading in ordered)
          FlSpot(
            reading.timestamp!.millisecondsSinceEpoch.toDouble(),
            reading.value,
          ),
      ];
    }

    final ordered = readings
        .where((reading) => reading.timestamp != null)
        .toList()
      ..sort((a, b) => a.timestamp!.compareTo(b.timestamp!));

    final spots = <FlSpot>[];

    for (final reading in ordered) {
      final double? value =
          key == _SensorKey.temperature ? reading.temperature : reading.ph;

      if (value != null) {
        spots.add(
          FlSpot(
            reading.timestamp!.millisecondsSinceEpoch.toDouble(),
            value,
          ),
        );
      }
    }

    return spots;
  }

  Future<void> _showRecordBrixDialog(String batchId) async {
    final controller = TextEditingController();
    final notesController = TextEditingController();

    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record Brix'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Brix (°Bx)',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: controller,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  hintText: 'Reading from refractometer (0–32)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesController,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = double.tryParse(controller.text.trim());

              if (value == null || !value.isFinite || value < 0 || value > 32) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Enter a Brix value between 0 and 32.'),
                  ),
                );
                return;
              }

              Navigator.pop(ctx, value);
            },
            child: const Text('Save Reading'),
          ),
        ],
      ),
    );

    final notes = notesController.text.trim();
    controller.dispose();
    notesController.dispose();

    if (result == null || !mounted) return;

    try {
      await FirebaseFirestore.instance
          .collection('batches')
          .doc(batchId)
          .collection('brix_readings')
          .add({
        'brix': result,
        'notes': notes,
        'timestamp': FieldValue.serverTimestamp(),
      });

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Brix reading saved to the batch.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save Brix reading: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = FirebaseAuth.instance.currentUser;

    return AppShell(
      currentRoute: '/live-monitoring',
      child: user == null
          ? _message('Please sign in to view live monitoring.')
          : StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: _deviceStream,
              builder: (context, deviceSnapshot) {
                if (deviceSnapshot.hasError) {
                  return _message(
                    'Could not load the ESP32 configuration.\n'
                    '${deviceSnapshot.error}',
                  );
                }

                if (!deviceSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(),
                  );
                }

                final deviceData = deviceSnapshot.data!.data();
                final activeBatchId = deviceData?['activeBatchId'] as String?;

                if (activeBatchId == null || activeBatchId.isEmpty) {
                  return _message(
                    'No batch is assigned to the ESP32.\n\n'
                    'Assign a batch from the Dashboard first.',
                  );
                }

                return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                  stream: _batchStream(activeBatchId),
                  builder: (context, batchSnapshot) {
                    if (batchSnapshot.hasError) {
                      return _message(
                        'Could not load the active batch.\n'
                        '${batchSnapshot.error}',
                      );
                    }

                    if (!batchSnapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(),
                      );
                    }

                    final batchData = batchSnapshot.data!.data();

                    if (batchData == null) {
                      return _message(
                        'The assigned batch no longer exists.\n\n'
                        'Assign an existing batch from the Dashboard.',
                      );
                    }

                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _readingsStream(activeBatchId),
                      builder: (context, sensorSnapshot) {
                        if (sensorSnapshot.hasError) {
                          return _message(
                            'Could not load sensor readings.\n'
                            '${sensorSnapshot.error}',
                          );
                        }

                        if (!sensorSnapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }

                        final readings = sensorSnapshot.data!.docs
                            .map(_SensorReading.fromDocument)
                            .where((r) => r.timestamp != null)
                            .toList()
                          ..sort(
                            (a, b) => b.timestamp!.compareTo(a.timestamp!),
                          );

                        return StreamBuilder<
                            QuerySnapshot<Map<String, dynamic>>>(
                          stream: _brixStream(activeBatchId),
                          builder: (context, brixSnapshot) {
                            if (brixSnapshot.hasError) {
                              return _message(
                                'Could not load Brix readings.\n'
                                '${brixSnapshot.error}',
                              );
                            }

                            if (!brixSnapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }

                            final brixReadings = brixSnapshot.data!.docs
                                .map(_BrixReading.fromDocument)
                                .where((r) => r.timestamp != null)
                                .toList()
                              ..sort(
                                (a, b) => b.timestamp!.compareTo(a.timestamp!),
                              );

                            return LayoutBuilder(
                              builder: (context, constraints) {
                                const maxWidth = 1200.0;

                                final horizontalPadding =
                                    constraints.maxWidth > maxWidth + 56
                                        ? (constraints.maxWidth - maxWidth) / 2
                                        : 28.0;

                                return SingleChildScrollView(
                                  padding: EdgeInsets.fromLTRB(
                                    horizontalPadding,
                                    20,
                                    horizontalPadding,
                                    40,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      _header(
                                        batchData,
                                        readings,
                                        activeBatchId,
                                      ),
                                      const SizedBox(height: 20),
                                      _sensorCards(
                                        activeBatchId,
                                        readings,
                                        brixReadings,
                                      ),
                                      const SizedBox(height: 20),
                                      _trendCard(readings, brixReadings),
                                      const SizedBox(height: 20),
                                      ReadingHistoryCard(
                                        batchId: activeBatchId,
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        );
                      },
                    );
                  },
                );
              },
            ),
    );
  }

  Widget _message(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }

  Widget _header(
    Map<String, dynamic> batchData,
    List<_SensorReading> readings,
    String batchId,
  ) {
    final rawName = batchData['batchName']?.toString().trim();
    final batchName = rawName == null || rawName.isEmpty ? batchId : rawName;

    final latest = readings.isEmpty ? null : readings.first;

    final receiving = latest?.timestamp != null &&
        DateTime.now().difference(latest!.timestamp!).inSeconds >= 0 &&
        DateTime.now().difference(latest.timestamp!).inSeconds <= 60;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Live Monitoring',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'Batch: $batchName',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF374151),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                'Batch ID: $batchId',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                latest?.timestamp == null
                    ? 'Waiting for ESP32 readings'
                    : 'Last reading: ${DateFormat('MMM d, h:mm:ss a').format(latest!.timestamp!)}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 7,
          ),
          decoration: BoxDecoration(
            color:
                receiving ? const Color(0xFFDCFCE7) : const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                receiving ? Icons.wifi : Icons.wifi_off,
                size: 14,
                color:
                    receiving ? const Color(0xFF16A34A) : Colors.grey.shade600,
              ),
              const SizedBox(width: 6),
              Text(
                receiving ? 'Receiving data' : 'No new data',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: receiving
                      ? const Color(0xFF16A34A)
                      : Colors.grey.shade600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _sensorCards(
    String batchId,
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cards = _sensors
            .map(
              (sensor) => _sensorCard(
                sensor,
                batchId,
                readings,
                brixReadings,
              ),
            )
            .toList();

        if (constraints.maxWidth > 800) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < cards.length; i++) ...[
                  Expanded(child: cards[i]),
                  if (i < cards.length - 1) const SizedBox(width: 16),
                ],
              ],
            ),
          );
        }

        return Column(
          children: [
            for (var i = 0; i < cards.length; i++) ...[
              cards[i],
              if (i < cards.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _sensorCard(
    _SensorInfo sensor,
    String batchId,
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    final selected = sensor.key == _selected;
    final value = _currentValue(
      sensor.key,
      readings,
      brixReadings,
    );

    final latestTimestamp = sensor.key == _SensorKey.brix
        ? (brixReadings.isEmpty ? null : brixReadings.first.timestamp)
        : (readings.isEmpty ? null : readings.first.timestamp);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _selected = sensor.key),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? sensor.color : const Color(0xFFE5E7EB),
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: sensor.color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    sensor.icon,
                    color: sensor.color,
                    size: 20,
                  ),
                ),
                const Spacer(),
                _badge(
                  sensor.manual ? 'MANUAL' : 'LIVE',
                  sensor.manual
                      ? const Color(0xFFFEF3C7)
                      : const Color(0xFFDCFCE7),
                  sensor.manual
                      ? const Color(0xFFB45309)
                      : const Color(0xFF15803D),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value == null
                        ? '—'
                        : value.toStringAsFixed(sensor.decimals),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: sensor.color,
                    ),
                  ),
                  TextSpan(
                    text: '  ${sensor.unit}',
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sensor.name,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              sensor.hardware,
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              latestTimestamp == null
                  ? sensor.manual
                      ? 'No Brix reading recorded'
                      : 'Waiting for sensor reading'
                  : 'Updated ${DateFormat('MMM d, h:mm a').format(latestTimestamp)}',
              style: TextStyle(
                fontSize: 11,
                color: Colors.grey.shade600,
              ),
            ),
            if (sensor.key == _SensorKey.brix) ...[
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => _showRecordBrixDialog(batchId),
                  icon: const Icon(Icons.science_outlined, size: 16),
                  label: const Text('Record Brix'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _trendCard(
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    final sensor = _selectedInfo;
    final data = _trendData(
      sensor.key,
      readings,
      brixReadings,
    );

    final isBrix = sensor.key == _SensorKey.brix;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '${sensor.name} Trend',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
              for (final item in _sensors)
                ChoiceChip(
                  label: Text(item.shortName),
                  selected: _selected == item.key,
                  showCheckmark: false,
                  selectedColor: item.color.withOpacity(0.16),
                  onSelected: (_) {
                    setState(() => _selected = item.key);
                  },
                ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            isBrix
                ? 'Manually recorded refractometer readings'
                : 'Live sensor readings from your ESP32',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade600,
            ),
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 280,
            child: data.isEmpty
                ? Center(
                    child: Text(
                      isBrix
                          ? 'No Brix readings recorded for this batch.'
                          : 'Waiting for ${sensor.shortName} readings.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                  )
                : TrendChart(
                    key: ValueKey(sensor.key),
                    data: data,
                    lineColor: sensor.color,
                    curved: !isBrix,
                    showDots: isBrix || data.length == 1,
                    decimalPlaces: sensor.decimals,
                    yAxisLabel: sensor.key == _SensorKey.temperature
                        ? 'Temperature (°C)'
                        : sensor.key == _SensorKey.ph
                            ? 'pH'
                            : 'Brix (°Bx)',
                  ),
          ),
          const SizedBox(height: 8),
          Text(
            isBrix
                ? '${data.length} recorded Brix data point(s) · Range: ${sensor.instrumentRange}'
                : '${data.length} recorded data point(s) · Range: ${sensor.instrumentRange}',
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _recentReadingsCard(
    List<_SensorReading> readings,
    List<_BrixReading> brixReadings,
  ) {
    final rows = <_RecentReading>[];

    // One combined row per ESP32 document (temperature + pH together).
    for (final reading in readings) {
      final timestamp = reading.timestamp;
      if (timestamp == null) continue;

      // Skip only if the document has neither value.
      if (reading.temperature == null && reading.ph == null) continue;

      rows.add(
        _RecentReading(
          timestamp: timestamp,
          temperature: reading.temperature,
          ph: reading.ph,
          source: 'ESP32 / Live',
        ),
      );
    }

    // Each manual Brix reading keeps its own row.
    for (final reading in brixReadings) {
      final timestamp = reading.timestamp;
      if (timestamp == null) continue;

      rows.add(
        _RecentReading(
          timestamp: timestamp,
          brix: reading.value,
          source: 'Manual',
        ),
      );
    }

    rows.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    final recentRows = rows.take(30).toList();

    final entryLabel =
        recentRows.length == 1 ? '1 entry' : '${recentRows.length} entries';

    TextStyle headingStyle() => const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF64748B),
        );

    Widget cell(Widget child) => Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 11,
          ),
          child: child,
        );

    Widget valueText(double? value, int decimals, String unit) {
      if (value == null) {
        return Text(
          '—',
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.grey.shade500,
          ),
        );
      }

      final suffix = unit.isEmpty ? '' : ' $unit';

      return Text(
        '${value.toStringAsFixed(decimals)}$suffix',
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      );
    }

    TableRow headerRow() => TableRow(
          decoration: const BoxDecoration(
            color: Color(0xFFF3F4F6),
          ),
          children: [
            for (final heading in [
              'Measurement',
              'Temperature',
              'pH',
              'Brix',
              'Date & Time',
              'Source',
            ])
              cell(Text(heading, style: headingStyle())),
          ],
        );

    return Material(
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE5E7EB)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Clickable header (always visible).
          InkWell(
            onTap: () {
              setState(() => _recentExpanded = !_recentExpanded);
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(
                children: [
                  const Text(
                    'Recent Readings',
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      entryLabel,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    turns: _recentExpanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeInOut,
                    child: Icon(
                      Icons.keyboard_arrow_down,
                      size: 22,
                      color: Colors.grey.shade700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Collapsible content.
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: !_recentExpanded
                ? const SizedBox(width: double.infinity, height: 0)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFE5E7EB),
                      ),
                      if (recentRows.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
                          child: Text(
                            'No readings available yet.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        )
                      else
                        LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth < 820
                                ? 820.0
                                : constraints.maxWidth;

                            return SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: SizedBox(
                                width: width,
                                child: Table(
                                  columnWidths: const {
                                    0: FlexColumnWidth(1.5),
                                    1: FlexColumnWidth(1.2),
                                    2: FlexColumnWidth(0.8),
                                    3: FlexColumnWidth(1.1),
                                    4: FlexColumnWidth(2.3),
                                    5: FlexColumnWidth(1.3),
                                  },
                                  defaultVerticalAlignment:
                                      TableCellVerticalAlignment.middle,
                                  children: [
                                    headerRow(),
                                    for (final reading in recentRows)
                                      TableRow(
                                        children: [
                                          cell(
                                            Text(
                                              reading.measurement,
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                              ),
                                            ),
                                          ),
                                          cell(
                                            valueText(
                                              reading.temperature,
                                              2,
                                              '°C',
                                            ),
                                          ),
                                          cell(
                                            valueText(
                                              reading.ph,
                                              2,
                                              '',
                                            ),
                                          ),
                                          cell(
                                            valueText(
                                              reading.brix,
                                              1,
                                              '°Bx',
                                            ),
                                          ),
                                          cell(
                                            Text(
                                              DateFormat(
                                                'MMM d, yyyy, h:mm:ss a',
                                              ).format(reading.timestamp),
                                              style: const TextStyle(
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                          cell(
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: _badge(
                                                reading.source,
                                                reading.source == 'Manual'
                                                    ? const Color(0xFFFEF3C7)
                                                    : const Color(0xFFDCFCE7),
                                                reading.source == 'Manual'
                                                    ? const Color(0xFFB45309)
                                                    : const Color(0xFF15803D),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
                        child: Text(
                          'Showing up to the 30 most recent entries from the active batch.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _badge(String label, Color background, Color foreground) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: 8,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: foreground,
        ),
      ),
    );
  }
}
