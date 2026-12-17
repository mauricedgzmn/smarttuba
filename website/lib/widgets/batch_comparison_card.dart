import 'dart:async';
import 'dart:math' show min;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/batch.dart' show Batch;

enum _Metric { temperature, ph, brix }

class _Sample {
  final DateTime time;
  final double temp;
  final double ph;
  const _Sample(this.time, this.temp, this.ph);
}

class _BrixPoint {
  final DateTime time;
  final double brix;
  const _BrixPoint(this.time, this.brix);
}

class _Series {
  final Batch batch;
  final Color color;
  final List<_Sample> samples;
  final List<_BrixPoint> brix;
  final Duration gap; // a jump bigger than this is drawn as a break
  final String? error; // set when this batch could not be loaded

  const _Series({
    required this.batch,
    required this.color,
    required this.samples,
    required this.brix,
    required this.gap,
    this.error,
  });
}

double _pickTemp(_Sample s) => s.temp;
double _pickPh(_Sample s) => s.ph;

/// Compares all batches on one time axis. Read only.
/// Batches load one at a time. Each batch is summarized by up to 36 samples
/// spread evenly from its first to its last reading (each sample = average of
/// up to 5 readings). If a batch fails, the others still show.
class BatchComparisonCard extends StatefulWidget {
  final List<Batch> batches;

  const BatchComparisonCard({super.key, required this.batches});

  @override
  State<BatchComparisonCard> createState() => _BatchComparisonCardState();
}

class _BatchComparisonCardState extends State<BatchComparisonCard> {
  static const _ink = Color(0xFF111827);
  static const _green = Color(0xFF16A34A);

  static const int _maxPoints = 36;
  static const int _retryPoints = 18;
  static const int _chunk = 4;
  static const int _perSample = 5;
  static const Duration _minGap = Duration(hours: 3);
  static const Duration _perBatchTimeout = Duration(seconds: 40);

  static const List<Color> _palette = [
    Color(0xFF16A34A),
    Color(0xFFF97316),
    Color(0xFF0D9488),
    Color(0xFF4F46E5),
    Color(0xFFDC2626),
    Color(0xFFEAB308),
  ];

  _Metric _metric = _Metric.temperature;
  Future<List<_Series>>? _future;
  String _key = '';
  final ValueNotifier<String> _progress = ValueNotifier<String>('');

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  // ---------- helpers ----------
  DateTime? _toDate(dynamic v) {
    if (v is Timestamp) return v.toDate();
    if (v is DateTime) return v;
    if (v is String) return DateTime.tryParse(v);
    return null;
  }

  double? _toNum(dynamic v) => v is num ? v.toDouble() : null;

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _fmt(DateTime t) => DateFormat('MMM d, h:mm a').format(t.toLocal());

  String _span(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    if (d.inHours < 48) return '${d.inHours} h';
    return '${d.inDays} days';
  }

  // ---------- loading ----------
  Future<_Sample?> _sampleAt(
    CollectionReference<Map<String, dynamic>> sensors,
    DateTime at,
  ) async {
    final snap = await sensors
        .where('timestamp', isGreaterThanOrEqualTo: Timestamp.fromDate(at))
        .orderBy('timestamp')
        .limit(_perSample)
        .get();

    if (snap.docs.isEmpty) return null;

    final first = _toDate(snap.docs.first.data()['timestamp']);
    if (first == null) return null;

    var n = 0;
    var tSum = 0.0;
    var pSum = 0.0;
    for (final d in snap.docs) {
      final data = d.data();
      final t = _toNum(data['temperature']);
      final p = _toNum(data['pH']);
      if (t == null || p == null) continue;
      // Same glitch filter as the model training.
      if (p < 1 || p > 14 || t < 15 || t > 40) continue;
      n++;
      tSum += t;
      pSum += p;
    }
    if (n == 0) return null;
    return _Sample(first, tSum / n, pSum / n);
  }

  Future<_Series> _loadOne(Batch b, Color color, int points) async {
    final batchRef = FirebaseFirestore.instance.collection('batches').doc(b.id);
    final sensors = batchRef.collection('sensor_readings');

    final firstSnap = await sensors.orderBy('timestamp').limit(1).get();
    final lastSnap =
        await sensors.orderBy('timestamp', descending: true).limit(1).get();

    final samples = <_Sample>[];
    var gap = _minGap;

    if (firstSnap.docs.isNotEmpty && lastSnap.docs.isNotEmpty) {
      final start = _toDate(firstSnap.docs.first.data()['timestamp']);
      final end = _toDate(lastSnap.docs.first.data()['timestamp']);

      if (start != null && end != null) {
        final spanMs = end.difference(start).inMilliseconds;
        final count =
            spanMs <= 0 ? 1 : min(points, end.difference(start).inHours + 2);
        final stepMs = count <= 1 ? 0 : (spanMs / (count - 1)).round();

        final scaled = Duration(milliseconds: stepMs) * 2.5;
        if (scaled > gap) gap = scaled;

        final times = <DateTime>[
          for (var i = 0; i < count; i++)
            start.add(Duration(milliseconds: stepMs * i)),
        ];

        final seen = <int>{};
        for (var i = 0; i < times.length; i += _chunk) {
          final part = times.sublist(i, min(i + _chunk, times.length));
          final results = await Future.wait<_Sample?>(
            part.map((t) => _sampleAt(sensors, t)),
          );
          for (final r in results) {
            if (r == null) continue;
            // Points that fall inside a recording gap all return the same
            // first reading after it, so keep only one.
            if (seen.add(r.time.millisecondsSinceEpoch)) samples.add(r);
          }
        }
        samples.sort((a, b) => a.time.compareTo(b.time));
      }
    }

    final brixSnap =
        await batchRef.collection('brix_readings').orderBy('timestamp').get();
    final brix = <_BrixPoint>[];
    for (final d in brixSnap.docs) {
      final data = d.data();
      final t = _toDate(data['timestamp']);
      final v = _toNum(data['brix']);
      if (t != null && v != null && t.millisecondsSinceEpoch > 0) {
        brix.add(_BrixPoint(t, v));
      }
    }

    return _Series(
      batch: b,
      color: color,
      samples: samples,
      brix: brix,
      gap: gap,
    );
  }

  Future<_Series> _loadWithRetry(Batch b, Color color) async {
    String? lastError;
    for (final points in [_maxPoints, _retryPoints]) {
      try {
        return await _loadOne(b, color, points).timeout(_perBatchTimeout);
      } catch (e) {
        lastError = e is TimeoutException
            ? 'timed out after ${_perBatchTimeout.inSeconds} seconds'
            : '$e';
      }
    }
    return _Series(
      batch: b,
      color: color,
      samples: const [],
      brix: const [],
      gap: _minGap,
      error: lastError,
    );
  }

  Future<List<_Series>> _loadAll(List<Batch> batches) async {
    final sorted = [...batches]
      ..sort((a, b) => a.startDate.compareTo(b.startDate));
    final out = <_Series>[];
    for (var i = 0; i < sorted.length; i++) {
      final b = sorted[i];
      _progress.value =
          'Loading ${b.batchName} (${i + 1} of ${sorted.length})...';
      out.add(await _loadWithRetry(b, _palette[i % _palette.length]));
    }
    _progress.value = '';
    return out;
  }

  Future<List<_Series>> _futureFor(List<Batch> batches) {
    final ids = (batches.map((b) => b.id).toList()..sort()).join(',');
    if (_future == null || ids != _key) {
      _key = ids;
      _future = _loadAll(batches);
    }
    return _future!;
  }

  // ---------- chart data ----------
  List<List<FlSpot>> _segments(
    List<_Sample> samples,
    double Function(_Sample) pick,
    Duration gap,
  ) {
    final out = <List<FlSpot>>[];
    var current = <FlSpot>[];
    DateTime? previous;

    for (final s in samples) {
      final p = previous;
      if (p != null && s.time.difference(p) > gap) {
        if (current.isNotEmpty) out.add(current);
        current = <FlSpot>[];
      }
      current.add(FlSpot(s.time.millisecondsSinceEpoch.toDouble(), pick(s)));
      previous = s.time;
    }
    if (current.isNotEmpty) out.add(current);
    return out;
  }

  LineChartBarData _bar(List<FlSpot> spots, Color color, {required bool dots}) {
    return LineChartBarData(
      spots: spots,
      isCurved: false,
      color: color,
      barWidth: 2.2,
      isStrokeCapRound: true,
      dotData: FlDotData(show: dots),
      belowBarData: BarAreaData(show: false),
    );
  }

  List<String> _notes(List<_Series> series) {
    final notes = <String>[];
    for (final s in series) {
      if (s.error != null) {
        notes.add('${s.batch.batchName}: could not be loaded (${s.error}). '
            'Press the reload arrow to try again.');
        continue;
      }
      var biggest = Duration.zero;
      DateTime? after;
      for (var i = 1; i < s.samples.length; i++) {
        final g = s.samples[i].time.difference(s.samples[i - 1].time);
        if (g > biggest) {
          biggest = g;
          after = s.samples[i - 1].time;
        }
      }
      if (biggest > s.gap && after != null) {
        notes.add('Data gap - ${s.batch.batchName}: no readings for about '
            '${_span(biggest)} after ${_fmt(after)}.');
      }
    }
    return notes;
  }

  // ---------- build ----------
  @override
  Widget build(BuildContext context) {
    final batches = widget.batches;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EEE5)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF14532D).withOpacity(0.035),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Expanded(
              child: Text('Batch Comparison Over Time',
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: _ink)),
            ),
            IconButton(
              tooltip: 'Reload',
              onPressed: batches.isEmpty
                  ? null
                  : () {
                      final next = _loadAll(batches);
                      setState(() {
                        _future = next;
                      });
                    },
              icon: const Icon(Icons.refresh, size: 20),
            ),
          ]),
          Text('All batches on one time axis. Recorded data only.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
          const SizedBox(height: 12),
          _metricChips(),
          const SizedBox(height: 14),
          if (batches.isEmpty)
            _message('No batches yet.')
          else
            FutureBuilder<List<_Series>>(
              future: _futureFor(batches),
              builder: (context, snap) {
                if (snap.hasError) {
                  return _message('Could not load the comparison: '
                      '${snap.error}');
                }
                if (snap.connectionState != ConnectionState.done ||
                    !snap.hasData) {
                  return Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(strokeWidth: 3),
                          const SizedBox(height: 12),
                          ValueListenableBuilder<String>(
                            valueListenable: _progress,
                            builder: (context, text, _) => Text(
                                text.isEmpty
                                    ? 'Loading samples from every batch...'
                                    : text,
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final series = snap.data!;
                final notes = _notes(series);

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _chart(series),
                    const SizedBox(height: 12),
                    _legend(series),
                    const SizedBox(height: 16),
                    _table(series),
                    const SizedBox(height: 12),
                    for (final n in notes)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(n,
                            style: const TextStyle(
                                fontSize: 11.5, color: Color(0xFF9A3412))),
                      ),
                    const SizedBox(height: 6),
                    Text(
                        'Each batch is shown with up to $_maxPoints samples '
                        'spread evenly from its first to its last reading '
                        '(each sample is the average of up to $_perSample '
                        'readings), not every reading, so short changes are '
                        'not shown. A broken line means no readings were '
                        'saved for several hours. pH is unverified and '
                        'follows temperature. Brix is entered by hand. The '
                        'batches are different samples started at different '
                        'times in different conditions, so this shows what '
                        'was recorded, not which batch is better.',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade600)),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _message(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Text(text,
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
    );
  }

  Widget _metricChips() {
    Widget chip(String label, _Metric m) {
      final on = _metric == m;
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: _green,
        backgroundColor: Colors.white,
        side: BorderSide(color: on ? _green : Colors.grey.shade300),
        labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: on ? Colors.white : Colors.grey.shade700),
        onSelected: (_) => setState(() => _metric = m),
      );
    }

    return Wrap(spacing: 8, runSpacing: 8, children: [
      chip('Temperature', _Metric.temperature),
      chip('pH (unverified)', _Metric.ph),
      chip('Brix (manual)', _Metric.brix),
    ]);
  }

  Widget _legend(List<_Series> series) {
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        for (final s in series)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: s.color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text('${s.batch.batchName} (${_cap(s.batch.stage.name)})',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          ]),
      ],
    );
  }

  Widget _chart(List<_Series> series) {
    final dec = _metric == _Metric.ph ? 2 : 1;
    final bars = <LineChartBarData>[];
    final owners = <String>[];

    var minX = double.infinity;
    var maxX = -double.infinity;
    var minY = double.infinity;
    var maxY = -double.infinity;

    void track(FlSpot s) {
      if (s.x < minX) minX = s.x;
      if (s.x > maxX) maxX = s.x;
      if (s.y < minY) minY = s.y;
      if (s.y > maxY) maxY = s.y;
    }

    for (final s in series) {
      if (s.error != null) continue;
      if (_metric == _Metric.brix) {
        if (s.brix.isEmpty) continue;
        final spots = [
          for (final p in s.brix)
            FlSpot(p.time.millisecondsSinceEpoch.toDouble(), p.brix),
        ];
        spots.forEach(track);
        bars.add(_bar(spots, s.color, dots: true));
        owners.add(s.batch.batchName);
      } else {
        final pick = _metric == _Metric.temperature ? _pickTemp : _pickPh;
        for (final seg in _segments(s.samples, pick, s.gap)) {
          seg.forEach(track);
          bars.add(_bar(seg, s.color, dots: seg.length == 1));
          owners.add(s.batch.batchName);
        }
      }
    }

    if (bars.isEmpty) {
      return _message('No data to plot for this metric.');
    }

    final xPad = (maxX - minX) <= 0 ? 30 * 60 * 1000.0 : 0.0;
    final lo = minX - xPad;
    final hi = maxX + xPad;
    final span = hi - lo;

    final yRange = maxY - minY;
    final yPad = yRange == 0 ? 0.5 : yRange * 0.12;
    final yLo = minY - yPad;
    final yHi = maxY + yPad;
    final yStep = (yHi - yLo) / 5;

    const axisColor = Color(0xFF64748B);
    const gridColor = Color(0xFFE2E8F0);

    return SizedBox(
      height: 300,
      child: LineChart(
        LineChartData(
          minX: lo,
          maxX: hi,
          minY: yLo,
          maxY: yHi,
          gridData: FlGridData(
            show: true,
            horizontalInterval: yStep,
            drawVerticalLine: true,
            getDrawingHorizontalLine: (value) => FlLine(
              color: gridColor,
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
            getDrawingVerticalLine: (value) => FlLine(
              color: gridColor.withOpacity(0.55),
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            rightTitles: const AxisTitles(
              sideTitles: SideTitles(showTitles: false),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 48,
                interval: yStep,
                getTitlesWidget: (value, meta) => Padding(
                  padding: const EdgeInsets.only(right: 5),
                  child: Text(value.toStringAsFixed(dec),
                      style: const TextStyle(fontSize: 10, color: axisColor)),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 30,
                interval: span > 2 * 24 * 3600 * 1000
                    ? (span / (24 * 3600 * 1000) / 6).ceil() *
                        24 *
                        3600 *
                        1000.0
                    : span / 4,
                getTitlesWidget: (value, meta) {
                  final atStart = (value - lo).abs() < 1000;
                  final atEnd = (hi - value).abs() < 1000;
                  final inside =
                      (value - lo) > span * 0.08 && (hi - value) > span * 0.08;
                  if (!atStart && !atEnd && !inside) {
                    return const SizedBox.shrink();
                  }
                  final pattern =
                      span > 2 * 24 * 3600 * 1000 ? 'MMM d' : 'MMM d h a';
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      DateFormat(pattern).format(
                          DateTime.fromMillisecondsSinceEpoch(value.round())),
                      style: const TextStyle(fontSize: 10, color: axisColor),
                    ),
                  );
                },
              ),
            ),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            enabled: true,
            touchTooltipData: LineTouchTooltipData(
              tooltipBgColor: const Color(0xFFF0FDFA),
              getTooltipItems: (touched) {
                return touched.map((t) {
                  final name =
                      t.barIndex < owners.length ? owners[t.barIndex] : '';
                  final when = DateFormat('MMM d, h:mm a')
                      .format(DateTime.fromMillisecondsSinceEpoch(t.x.round()));
                  return LineTooltipItem(
                    '$name\n$when\n${t.y.toStringAsFixed(dec)}',
                    const TextStyle(
                      color: Color(0xFF0F172A),
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                    ),
                  );
                }).toList();
              },
            ),
          ),
          lineBarsData: bars,
        ),
      ),
    );
  }

  Widget _table(List<_Series> series) {
    String one(double v) => v.toStringAsFixed(1);

    final rows = <DataRow>[];
    for (final s in series) {
      final smp = s.samples;
      var covers = s.error != null ? 'Could not load' : '-';
      var temp = '-';
      var ph = '-';

      if (smp.isNotEmpty) {
        var tMin = smp.first.temp;
        var tMax = smp.first.temp;
        var tSum = 0.0;
        var pSum = 0.0;
        for (final x in smp) {
          if (x.temp < tMin) tMin = x.temp;
          if (x.temp > tMax) tMax = x.temp;
          tSum += x.temp;
          pSum += x.ph;
        }
        covers = '${_fmt(smp.first.time)} to ${_fmt(smp.last.time)}';
        temp = '${one(tSum / smp.length)} (${one(tMin)}-${one(tMax)})';
        ph = (pSum / smp.length).toStringAsFixed(2);
      }

      final brix = s.brix.isEmpty
          ? '-'
          : '${one(s.brix.first.brix)} to ${one(s.brix.last.brix)} '
              '(${s.brix.length})';

      rows.add(DataRow(cells: [
        DataCell(Text(s.batch.batchName)),
        DataCell(Text(_cap(s.batch.stage.name))),
        DataCell(Text('${smp.length}')),
        DataCell(Text(covers)),
        DataCell(Text(temp)),
        DataCell(Text(ph)),
        DataCell(Text(brix)),
      ]));
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        columnSpacing: 24,
        headingTextStyle: const TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600, color: _ink),
        dataTextStyle: const TextStyle(fontSize: 12, color: _ink),
        columns: const [
          DataColumn(label: Text('Batch')),
          DataColumn(label: Text('Saved stage')),
          DataColumn(label: Text('Samples')),
          DataColumn(label: Text('Covers')),
          DataColumn(label: Text('Temp C: mean (min-max)')),
          DataColumn(label: Text('Mean pH (unverified)')),
          DataColumn(label: Text('Brix: first to last (entries)')),
        ],
        rows: rows,
      ),
    );
  }
}
