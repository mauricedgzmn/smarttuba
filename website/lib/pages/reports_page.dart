import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../data/real_prediction_data.dart';
import '../models/batch.dart' show Batch;
import '../models/brix_reading.dart';
import '../models/prediction_result.dart';
import '../models/sensor_reading.dart';
import '../services/batch_service.dart';
import '../widgets/app_shell.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportData {
  final List<SensorReading> sensors; // oldest to newest
  final List<BrixReading> brix; // oldest to newest
  const _ReportData(this.sensors, this.brix);
}

class _Stats {
  final int used;
  final int excluded;
  final DateTime? first;
  final DateTime? last;
  final double? tMin, tMean, tMax;
  final double? pMean, pLatest;
  final double? tLatest;
  final Duration? biggestGap;
  final DateTime? gapStart;

  const _Stats({
    required this.used,
    required this.excluded,
    this.first,
    this.last,
    this.tMin,
    this.tMean,
    this.tMax,
    this.pMean,
    this.pLatest,
    this.tLatest,
    this.biggestGap,
    this.gapStart,
  });
}

class _ReportsPageState extends State<ReportsPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);
  static const int _readLimit = 2000;
  static const Duration _gapThreshold = Duration(minutes: 30);

  final BatchService _service = BatchService();
  late final Stream<List<Batch>> _batchesStream = _service.watchBatches();

  String? _selectedId;
  final Map<String, Future<_ReportData>> _futures = {};

  Future<_ReportData> _futureFor(String id) {
    return _futures.putIfAbsent(id, () async {
      final sensors = await _service.getSensorReadings(id, limit: _readLimit);
      final brix = await _service.getBrixReadings(id);
      return _ReportData(sensors, brix);
    });
  }

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _fmt(DateTime? t) =>
      t == null ? '-' : DateFormat('MMM d, yyyy h:mm a').format(t.toLocal());

  String _span(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes} min';
    if (d.inHours < 48) return '${d.inHours} h';
    return '${d.inDays} days';
  }

  _Stats _stats(List<SensorReading> all) {
    final good = all
        .where((r) =>
            r.pH >= 1 &&
            r.pH <= 14 &&
            r.temperature >= 15 &&
            r.temperature <= 40)
        .toList();
    final excluded = all.length - good.length;
    if (good.isEmpty) return _Stats(used: 0, excluded: excluded);

    double tMin = good.first.temperature;
    double tMax = good.first.temperature;
    double tSum = 0;
    double pSum = 0;
    Duration biggest = Duration.zero;
    DateTime? gapStart;

    for (var i = 0; i < good.length; i++) {
      final r = good[i];
      if (r.temperature < tMin) tMin = r.temperature;
      if (r.temperature > tMax) tMax = r.temperature;
      tSum += r.temperature;
      pSum += r.pH;
      if (i > 0) {
        final gap = r.timestamp.difference(good[i - 1].timestamp);
        if (gap > biggest) {
          biggest = gap;
          gapStart = good[i - 1].timestamp;
        }
      }
    }

    return _Stats(
      used: good.length,
      excluded: excluded,
      first: good.first.timestamp,
      last: good.last.timestamp,
      tMin: tMin,
      tMean: tSum / good.length,
      tMax: tMax,
      pMean: pSum / good.length,
      pLatest: good.last.pH,
      tLatest: good.last.temperature,
      biggestGap: biggest,
      gapStart: gapStart,
    );
  }

  PredictionResult? _predictionFor(String batchId) {
    for (final p in getPredictions()) {
      if (p.batchId == batchId) return p;
    }
    return null;
  }

  // ---------- CSV ----------
  String _cell(Object? v) {
    final s = '${v ?? ''}';
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  String _row(List<Object?> cells) => cells.map(_cell).join(',');

  String _buildCsv(Batch b, _ReportData d, _Stats s, PredictionResult? p) {
    final hasGap = s.biggestGap != null && s.biggestGap! > _gapThreshold;
    final lines = <String>[
      _row(['SmartTuba report (proof of concept)']),
      _row(['Generated', DateTime.now().toIso8601String()]),
      '',
      _row(['Batch information']),
      _row(['Batch name', b.batchName]),
      _row(['Batch id', b.id]),
      _row(['Start date', DateFormat('yyyy-MM-dd').format(b.startDate)]),
      _row(['Sensor id', b.sensorId]),
      _row(['Container', b.containerType]),
      _row(['Coconut variety', b.coconutVariety]),
      _row(['Location', b.location]),
      _row(['Saved stage (user label)', _cap(b.stage.name)]),
      _row(['Notes', b.notes]),
      '',
      _row(['Sensor summary (newest up to $_readLimit readings)']),
      _row(['Readings used', s.used]),
      _row(['Readings excluded as glitches', s.excluded]),
      _row(['First reading', s.first?.toIso8601String() ?? '']),
      _row(['Last reading', s.last?.toIso8601String() ?? '']),
      _row([
        'Largest gap between readings',
        hasGap ? _span(s.biggestGap!) : 'none over 30 min'
      ]),
      _row(['Temperature min C', s.tMin?.toStringAsFixed(2) ?? '']),
      _row(['Temperature mean C', s.tMean?.toStringAsFixed(2) ?? '']),
      _row(['Temperature max C', s.tMax?.toStringAsFixed(2) ?? '']),
      _row([
        'pH mean (UNVERIFIED, calibrated once with pH 4.01 and 6.86 buffers)',
        s.pMean?.toStringAsFixed(2) ?? ''
      ]),
      '',
      _row(['Manual Brix entries (refractometer)']),
      _row(['Time', 'Brix', 'Notes']),
      for (final x in d.brix)
        _row([
          x.timestamp.toIso8601String(),
          x.brix.toStringAsFixed(1),
          x.notes
        ]),
      '',
      _row(['AI prediction snapshot (offline, proof of concept)']),
      if (p == null)
        _row(['No snapshot for this batch'])
      else ...[
        _row(['Snapshot generated', predictionGeneratedAt]),
        _row(['Predicted stage', p.stage.label]),
        _row([
          'Tree agreement (NOT accuracy)',
          '${(p.confidence * 100).round()}%'
        ]),
        _row(['Note', predictionTestSummary]),
      ],
    ];
    return lines.join('\n');
  }

  Future<void> _copyCsv(String csv) async {
    await Clipboard.setData(ClipboardData(text: csv));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
      content: Text('CSV copied. Paste it into Notepad and save as .csv'),
    ));
  }

  // ---------- Build ----------
  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/reports',
      child: LayoutBuilder(builder: (context, constraints) {
        const maxContentWidth = 1200.0;
        final hPad = constraints.maxWidth > maxContentWidth + 56
            ? (constraints.maxWidth - maxContentWidth) / 2
            : 28.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 40),
          child: StreamBuilder<List<Batch>>(
            stream: _batchesStream,
            builder: (context, snap) {
              if (snap.hasError) {
                return _message('Could not load batches',
                    'Check that the emulators are running and you are signed in.\n${snap.error}');
              }
              if (!snap.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child:
                      Center(child: CircularProgressIndicator(strokeWidth: 3)),
                );
              }
              final batches = snap.data!;
              if (batches.isEmpty) {
                return _message('No reports yet',
                    'Reports appear once a batch has been created.');
              }

              Batch selected = batches.first;
              for (final b in batches) {
                if (b.id == _selectedId) selected = b;
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _header(),
                  const SizedBox(height: 14),
                  _banner(),
                  const SizedBox(height: 16),
                  _chips(batches, selected.id),
                  const SizedBox(height: 16),
                  _reportFor(selected),
                ],
              );
            },
          ),
        );
      }),
    );
  }

  Widget _message(String title, String body) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style:
                  const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(body,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
        ],
      ),
    );
  }

  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Reports',
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text('Batch summaries built from the saved readings',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
      ],
    );
  }

  Widget _banner() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 18, color: Color(0xFFB45309)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Figures come from the saved batch data. Sensor statistics '
              'cover only the newest $_readLimit readings. pH was calibrated '
              'once with pH 4.01 and pH 6.86 buffers. '
              'The AI prediction is an '
              'offline proof-of-concept snapshot, not a quality verdict. '
              'The only export is Copy CSV.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chips(List<Batch> batches, String selectedId) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final b in batches)
          ChoiceChip(
            label: Text(b.batchName.isEmpty ? b.id : b.batchName),
            selected: b.id == selectedId,
            showCheckmark: false,
            selectedColor: _green,
            backgroundColor: Colors.white,
            side: BorderSide(
                color: b.id == selectedId ? _green : Colors.grey.shade300),
            labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color:
                    b.id == selectedId ? Colors.white : Colors.grey.shade700),
            onSelected: (_) => setState(() => _selectedId = b.id),
          ),
      ],
    );
  }

  Widget _reportFor(Batch b) {
    return FutureBuilder<_ReportData>(
      future: _futureFor(b.id),
      builder: (context, snap) {
        if (snap.hasError) {
          return _message('Could not load this report', '${snap.error}');
        }
        if (!snap.hasData) {
          return const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
          );
        }
        final data = snap.data!;
        final s = _stats(data.sensors);
        final p = _predictionFor(b.id);
        final csv = _buildCsv(b, data, s, p);

        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _reportHeader(b, csv),
                _section('Batch Information', _batchInfo(b)),
                _section(
                    'Sensor Summary', _sensorBlock(s, data.sensors.length)),
                _section('Manual Brix Entries', _brixBlock(data.brix)),
                _section('AI Prediction Snapshot (proof of concept)',
                    _predictionBlock(b, p)),
                _footer(b),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _reportHeader(Batch b, String csv) {
    return Container(
      width: double.infinity,
      color: _green.withOpacity(0.07),
      padding: const EdgeInsets.all(20),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        runSpacing: 12,
        spacing: 16,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('SMARTTUBA FERMENTATION REPORT',
                  style: TextStyle(
                      fontSize: 10.5,
                      letterSpacing: 0.6,
                      fontWeight: FontWeight.w600,
                      color: _green)),
              const SizedBox(height: 6),
              Text(b.batchName,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 4),
              Text(
                'Generated: ${DateFormat('M/d/yyyy, h:mm a').format(DateTime.now())}',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ],
          ),
          FilledButton.icon(
            onPressed: () => _copyCsv(csv),
            style: FilledButton.styleFrom(
              backgroundColor: _green,
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
            icon: const Icon(Icons.copy_all_outlined, size: 16),
            label: const Text('Copy CSV'),
          ),
        ],
      ),
    );
  }

  Widget _section(String title, Widget body) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
          const SizedBox(height: 14),
          body,
        ],
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(k, style: const TextStyle(fontSize: 11, color: Color(0xFF0D9488))),
        const SizedBox(height: 2),
        Text(v.isEmpty ? '-' : v,
            style: const TextStyle(fontSize: 13, color: _ink)),
      ],
    );
  }

  Widget _grid(List<MapEntry<String, String>> items) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 800 ? 3 : (c.maxWidth > 480 ? 2 : 1);
      const gap = 16.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: 14,
        children: [
          for (final e in items) SizedBox(width: w, child: _kv(e.key, e.value)),
        ],
      );
    });
  }

  Widget _tile(String value, String label, Color color, {String? sub}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value,
              textAlign: TextAlign.center,
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(label,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 10, color: Colors.grey.shade500)),
          ],
        ],
      ),
    );
  }

  Widget _tiles(List<Widget> tiles) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 800 ? 4 : 2;
      const gap = 12.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [for (final t in tiles) SizedBox(width: w, child: t)],
      );
    });
  }

  Widget _batchInfo(Batch b) {
    return _grid([
      MapEntry('Start date', DateFormat('yyyy-MM-dd').format(b.startDate)),
      MapEntry('Sensor ID', b.sensorId),
      MapEntry('Container', b.containerType),
      MapEntry('Coconut variety', b.coconutVariety),
      MapEntry('Location', b.location),
      MapEntry('Saved stage (your label)', _cap(b.stage.name)),
      MapEntry('Notes', b.notes),
    ]);
  }

  Widget _sensorBlock(_Stats s, int fetched) {
    if (s.used == 0) {
      return Text(
          'No usable sensor readings saved for this batch '
          '(${s.excluded} excluded as glitches).',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600));
    }

    String t(double? v) => v == null ? '-' : '${v.toStringAsFixed(1)} °C';
    final hasGap = s.biggestGap != null && s.biggestGap! > _gapThreshold;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tiles([
          _tile(t(s.tMean), 'Mean temperature', const Color(0xFFF97316),
              sub: 'min ${t(s.tMin)} · max ${t(s.tMax)}'),
          _tile(t(s.tLatest), 'Latest temperature', const Color(0xFFEAB308)),
          _tile(s.pMean!.toStringAsFixed(2), 'Mean pH (unverified)',
              const Color(0xFF0D9488),
              sub: 'latest ${s.pLatest!.toStringAsFixed(2)}'),
          _tile('${s.used}', 'Readings used', const Color(0xFF8B5CF6),
              sub: '${s.excluded} excluded as glitches'),
        ]),
        const SizedBox(height: 14),
        Text('Covers ${_fmt(s.first)} to ${_fmt(s.last)}',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
        if (hasGap) ...[
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'Data gap: no readings were saved for ${_span(s.biggestGap!)} '
              'after ${_fmt(s.gapStart)}. This span is not continuous '
              'monitoring.',
              style: const TextStyle(fontSize: 12, color: Color(0xFF9A3412)),
            ),
          ),
        ],
        if (fetched >= _readLimit) ...[
          const SizedBox(height: 8),
          Text(
              'This batch has more readings than the $_readLimit read here. '
              'Statistics cover only the newest $_readLimit.',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
        ],
      ],
    );
  }

  Widget _brixBlock(List<BrixReading> brix) {
    if (brix.isEmpty) {
      return Text('No manual Brix entries for this batch.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600));
    }

    Widget headCell(String text, {double? width}) {
      final child = Text(text,
          style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade600));
      return width == null
          ? Expanded(child: child)
          : SizedBox(width: width, child: child);
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.grey.shade200),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(10)),
            ),
            child: Row(children: [
              headCell('Time', width: 200),
              headCell('Brix', width: 90),
              headCell('Notes'),
            ]),
          ),
          for (var i = 0; i < brix.length; i++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: Colors.grey.shade200)),
              ),
              child: Row(children: [
                SizedBox(
                  width: 200,
                  child: Text(_fmt(brix[i].timestamp),
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.grey.shade700)),
                ),
                SizedBox(
                  width: 90,
                  child: Text('${brix[i].brix.toStringAsFixed(1)} °Bx',
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
                Expanded(
                  child: Text(brix[i].notes.isEmpty ? '-' : brix[i].notes,
                      style:
                          TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _predictionBlock(Batch b, PredictionResult? p) {
    if (p == null) {
      return Text(
          'No saved prediction snapshot for this batch. The live prediction '
          'is on the AI Prediction page.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600));
    }
    final matches = p.stage.name == b.stage.name;
    final stageColor = p.stage == FermentationStage.fresh
        ? const Color(0xFF16A34A)
        : (p.stage == FermentationStage.bahal
            ? const Color(0xFFEAB308)
            : const Color(0xFFB45309));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Predicted stage:',
                  style:
                      TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
              _pill(p.stage.label, stageColor),
              Text(
                  'Tree agreement ${(p.confidence * 100).round()}% '
                  '(not an accuracy)',
                  style:
                      TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
              _pill(
                matches ? 'Agrees with your label' : 'Differs from your label',
                matches ? const Color(0xFF16A34A) : const Color(0xFFEA580C),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
              'Offline snapshot generated $predictionGeneratedAt. '
              '$predictionTestSummary With one batch per stage and an '
              'unverified pH, this is not a validated result.',
              style: TextStyle(
                  fontSize: 12, height: 1.4, color: Colors.grey.shade700)),
        ],
      ),
    );
  }

  Widget _footer(Batch b) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Text(
        'SmartTuba · Coconut Wine Fermentation Monitoring · Batch ID: ${b.id}',
        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
      ),
    );
  }
}
