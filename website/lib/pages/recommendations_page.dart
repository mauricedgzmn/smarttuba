import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_dashboard_data.dart' show DataSourceType;
import '../models/batch.dart';
import '../models/brix_reading.dart';
import '../models/recommendation_item.dart';
import '../models/sensor_reading.dart';
import '../services/batch_service.dart';
import '../services/recommendation_engine.dart';
import '../widgets/app_shell.dart';

class RecommendationsPage extends StatefulWidget {
  const RecommendationsPage({super.key});

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);

  final BatchService _service = BatchService();

  late final Stream<String?> _activeStream = _service.watchActiveBatchId();
  late final Stream<List<Batch>> _batchesStream = _service.watchBatches();

  // Live prediction written by ml/live_predict.py (read only here).
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _predStream =
      FirebaseFirestore.instance
          .collection('devices')
          .doc('smarttuba-esp32-01')
          .collection('prediction')
          .doc('latest')
          .snapshots();

  // Streams for the active batch. Rebuilt only when the active batch changes.
  String? _streamBatchId;
  Stream<List<SensorReading>>? _sensorStream;
  Stream<List<BrixReading>>? _brixStream;

  Timer? _tick;

  // Local only. Not saved anywhere.
  final Set<String> _dismissed = {};
  final Set<String> _collapsed = {};
  RecommendationSeverity? _filter; // null = All
  bool _showClosed = false;

  final List<GuidanceItem> _guidance = const [
    GuidanceItem(
      severity: RecommendationSeverity.info,
      title: 'Fermentation Temperature',
      body: 'Provisional range: 24-30 C (not literature-sourced). Keep the '
          'container away from direct heat and drafts, and review the '
          'temperature readings regularly.',
    ),
    GuidanceItem(
      severity: RecommendationSeverity.warning,
      title: 'pH Is Not Used For Alerts',
      body: 'The pH probe was calibrated once with pH 4.01 and 6.86 buffers, '
          'but it has not been rechecked since those buffers became '
          'contaminated, and its readings rise and fall with temperature. '
          'Treat pH values as unverified and do not make decisions from '
          'them alone.',
    ),
    GuidanceItem(
      severity: RecommendationSeverity.info,
      title: 'Stage Review Checklist',
      body: '(1) Record Brix with the refractometer at regular intervals. '
          '(2) Note appearance, smell and taste. (3) Compare with the AI '
          'stage note on this page, which is a proof of concept. (4) Add '
          'observations to the batch notes.',
    ),
    GuidanceItem(
      severity: RecommendationSeverity.warning,
      title: 'If Brix Readings Look Unexpected',
      body: 'Re-measure with the refractometer: clean the prism, calibrate '
          'it with distilled water, and let temperature compensation '
          'settle. Then record the new reading.',
    ),
  ];

  @override
  void initState() {
    super.initState();
    // Re-evaluate "reading is old" every 30 seconds.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  void _ensureStreams(String batchId) {
    if (_streamBatchId == batchId) return;
    _streamBatchId = batchId;
    _sensorStream = _service.watchSensorReadings(batchId, limit: 1);
    _brixStream = _service.watchBrixReadings(batchId);
  }

  bool _isActive(RecommendationItem i) => !_dismissed.contains(i.id);

  int _count(List<RecommendationItem> items, RecommendationSeverity s) =>
      items.where((i) => i.severity == s && _isActive(i)).length;

  Color _color(RecommendationSeverity s) {
    switch (s) {
      case RecommendationSeverity.critical:
        return const Color(0xFFDC2626);
      case RecommendationSeverity.warning:
        return const Color(0xFFF97316);
      case RecommendationSeverity.info:
        return const Color(0xFF0D9488);
      case RecommendationSeverity.success:
        return const Color(0xFF16A34A);
    }
  }

  IconData _icon(RecommendationSeverity s) {
    switch (s) {
      case RecommendationSeverity.critical:
        return Icons.warning_amber_rounded;
      case RecommendationSeverity.warning:
        return Icons.monitor_heart_outlined;
      case RecommendationSeverity.info:
        return Icons.info_outline;
      case RecommendationSeverity.success:
        return Icons.check_circle_outline;
    }
  }

  // ---------- AI stage note (from the live prediction document) ----------
  String _stageLabel(String s) {
    switch (s) {
      case 'fresh':
        return 'Fresh';
      case 'bahal':
        return 'Bahal';
      case 'bahalina':
        return 'Bahalina';
    }
    return s.isEmpty ? 'unknown' : s;
  }

  String _table1(String s) {
    switch (s) {
      case 'fresh':
        return 'The classification rules in the proposal (Table 1) describe '
            'Fresh as about 0-1 day old.';
      case 'bahal':
        return 'The classification rules in the proposal (Table 1) describe '
            'Bahal as about 1-2 days old.';
      case 'bahalina':
        return 'The classification rules in the proposal (Table 1) describe '
            'Bahalina as months to a year old.';
    }
    return '';
  }

  List<RecommendationItem> _aiItems(
    Map<String, dynamic>? data,
    String batchId,
    String batchName,
  ) {
    final now = DateTime.now();

    RecommendationItem unavailable(String why) => RecommendationItem(
          id: 'ai:unavailable',
          severity: RecommendationSeverity.info,
          title: 'AI Stage Note Not Available',
          batchName: batchName,
          createdAt: now,
          message: '$why The fixed-rule alerts are not affected.',
          source: DataSourceType.live,
        );

    if (data == null) {
      return [
        unavailable('The prediction script has not written a prediction. '
            'Start it with: python ml\\live_predict.py.')
      ];
    }

    final at = (data['predictedAt'] as Timestamp?)?.toDate();
    if (at == null || now.difference(at) > const Duration(minutes: 3)) {
      return [
        unavailable('The last prediction is old, so the prediction script '
            'may have stopped.')
      ];
    }

    if (data['batchId'] != batchId) {
      return [unavailable('The latest prediction is for a different batch.')];
    }

    final status = data['status'] as String? ?? '';
    if (status == 'collecting') {
      return [
        unavailable('The model is still collecting readings (it needs 30 '
            'readings from the last 30 minutes).')
      ];
    }
    if (status != 'ok') {
      return [unavailable('There is no prediction for this batch yet.')];
    }

    final stage = (data['predictedStage'] as String? ?? '').toLowerCase();
    final saved = (data['savedStage'] as String? ?? '').toLowerCase();
    final c = data['confidence'];
    final double agreement = c is num ? c.toDouble() : 0.0;
    final pct = (agreement * 100).round();
    final label = _stageLabel(stage);
    final savedLabel = _stageLabel(saved);
    final matches = stage == saved;

    final items = <RecommendationItem>[];

    items.add(RecommendationItem(
      id: 'ai:stage-note',
      severity: RecommendationSeverity.info,
      title: 'AI Stage Note: Model Predicts $label',
      batchName: batchName,
      createdAt: at,
      message: 'For the last 30 minutes of readings the model predicts '
          '$label, with $pct% of its trees agreeing (this is not an '
          'accuracy). ${_table1(stage)} This is a proof-of-concept model '
          'and may be wrong. Confirm with a Brix reading, smell and taste '
          'before acting.'
          '${pct < 60 ? ' The trees are split, so treat this as uncertain.' : ''}'
          '${matches ? ' It agrees with the saved label, which is weak evidence if this batch was part of the training data.' : ''}',
      source: DataSourceType.live,
    ));

    if (!matches && saved.isNotEmpty) {
      items.add(RecommendationItem(
        id: 'ai:label-mismatch',
        severity: RecommendationSeverity.warning,
        title: 'AI Prediction Differs From Saved Label',
        batchName: batchName,
        createdAt: at,
        message: 'The model predicts $label but this batch is labeled '
            '$savedLabel. This can mean the sample has moved to a different '
            'stage, or that the model is wrong (it was trained on one batch '
            'per stage, and pH follows temperature). Check the Brix entries '
            'and your notes. Do not change the label just to match the '
            'model.',
        source: DataSourceType.live,
      ));
    }

    return items;
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/recommendations',
      child: LayoutBuilder(builder: (context, constraints) {
        const maxContentWidth = 1200.0;
        final hPad = constraints.maxWidth > maxContentWidth + 56
            ? (constraints.maxWidth - maxContentWidth) / 2
            : 28.0;

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(hPad, 20, hPad, 40),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _header(),
              const SizedBox(height: 14),
              _banner(),
              const SizedBox(height: 18),
              _liveContent(),
              const SizedBox(height: 16),
              const Text('General Guidance',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 10),
              _guidanceGrid(),
            ],
          ),
        );
      }),
    );
  }

  // ---------- Data wiring ----------
  Widget _loading() {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
    );
  }

  Widget _errorBox(Object error) {
    return _plainCard(
      'Could not load alerts',
      'Check that the Firebase emulators are running and that you are '
          'signed in.\n$error',
    );
  }

  Widget _plainCard(String title, String body) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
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

  Widget _liveContent() {
    return StreamBuilder<String?>(
      stream: _activeStream,
      builder: (context, active) {
        if (active.hasError) return _errorBox(active.error!);
        if (!active.hasData &&
            active.connectionState == ConnectionState.waiting) {
          return _loading();
        }

        final batchId = active.data;
        if (batchId == null) {
          return _body([buildNoActiveBatchAlert(DateTime.now())]);
        }

        _ensureStreams(batchId);

        return StreamBuilder<List<Batch>>(
          stream: _batchesStream,
          builder: (context, batches) {
            var name = batchId;
            for (final b in batches.data ?? const <Batch>[]) {
              if (b.id == batchId) {
                name = b.batchName;
                break;
              }
            }

            return StreamBuilder<List<SensorReading>>(
              stream: _sensorStream,
              builder: (context, sensor) {
                return StreamBuilder<List<BrixReading>>(
                  stream: _brixStream,
                  builder: (context, brix) {
                    if (sensor.hasError) return _errorBox(sensor.error!);
                    if (brix.hasError) return _errorBox(brix.error!);
                    if (!sensor.hasData || !brix.hasData) return _loading();

                    final readings = sensor.data!;
                    final ruleItems = buildRecommendations(
                      batchId: batchId,
                      batchName: name,
                      isMonitored: true,
                      latestReading: readings.isEmpty ? null : readings.last,
                      brixReadings: brix.data!,
                      now: DateTime.now(),
                    );

                    return StreamBuilder<
                        DocumentSnapshot<Map<String, dynamic>>>(
                      stream: _predStream,
                      builder: (context, pred) {
                        final Map<String, dynamic>? predData =
                            pred.data?.data();
                        final aiItems = _aiItems(predData, batchId, name);
                        return _body([...ruleItems, ...aiItems]);
                      },
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _body(List<RecommendationItem> items) {
    final closedCount = items.where((i) => !_isActive(i)).length;
    final visible = items
        .where((i) =>
            (_filter == null || i.severity == _filter) &&
            (_isActive(i) || _showClosed))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _summaryCards(items),
        const SizedBox(height: 18),
        _filterChips(closedCount),
        const SizedBox(height: 18),
        const Text('Notes For The Active Batch',
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 10),
        if (visible.isEmpty)
          _emptyState()
        else
          for (final item in visible) ...[
            _recCard(item),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  // ---------- Header / banner ----------
  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Recommendations',
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text(
          'Fixed-rule alerts plus an AI stage note for the active batch',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),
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
              'Two kinds of notes appear here. Alerts about temperature, an '
              'old reading, or a Brix check come from simple fixed rules, '
              'not AI, and their limits (temperature 24-30 C, reading older '
              'than 5 minutes, Brix every 24 hours) are provisional and not '
              'yet checked against literature or tuba producers. The AI '
              'stage note comes from the proof-of-concept Random Forest and '
              'may be wrong. pH is not used for alerts. These are reminders '
              'to check your batch, not a verdict on its quality.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Summary ----------
  Widget _summaryCards(List<RecommendationItem> items) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 800;
      final cards = RecommendationSeverity.values
          .map((s) => _summaryCard(items, s))
          .toList();
      if (wide) {
        return Row(children: [
          for (var i = 0; i < cards.length; i++) ...[
            Expanded(child: cards[i]),
            if (i < cards.length - 1) const SizedBox(width: 14),
          ],
        ]);
      }
      final w = (c.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final card in cards) SizedBox(width: w, child: card)],
      );
    });
  }

  Widget _summaryCard(
      List<RecommendationItem> items, RecommendationSeverity s) {
    final color = _color(s);
    final selected = _filter == s;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => setState(() => _filter = selected ? null : s),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
              color: selected ? color : Colors.transparent, width: 1.6),
        ),
        child: Column(children: [
          Icon(_icon(s), color: color, size: 22),
          const SizedBox(height: 6),
          Text('${_count(items, s)}',
              style: TextStyle(
                  fontSize: 22, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(s.label,
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ]),
      ),
    );
  }

  // ---------- Filters ----------
  Widget _filterChips(int closedCount) {
    Widget chip(String label, RecommendationSeverity? value) {
      final on = _filter == value;
      final color = value == null ? _green : _color(value);
      return ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: color,
        backgroundColor: Colors.white,
        side: BorderSide(color: on ? color : Colors.grey.shade300),
        labelStyle: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: on ? Colors.white : Colors.grey.shade700),
        onSelected: (_) => setState(() => _filter = value),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        chip('All', null),
        for (final s in RecommendationSeverity.values) chip(s.label, s),
        if (closedCount > 0)
          TextButton.icon(
            onPressed: () => setState(() => _showClosed = !_showClosed),
            icon: Icon(
                _showClosed
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 16,
                color: Colors.grey.shade600),
            label: Text(
              _showClosed
                  ? 'Hide dismissed ($closedCount)'
                  : 'Show dismissed ($closedCount)',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
      ],
    );
  }

  // ---------- Note card ----------
  Widget _recCard(RecommendationItem item) {
    final color = _color(item.severity);
    final collapsed = _collapsed.contains(item.id);
    final dismissed = _dismissed.contains(item.id);
    final isAi = item.id.startsWith('ai:');

    return Opacity(
      opacity: dismissed ? 0.6 : 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Container(
            width: double.infinity,
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(22, 16, 10, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Container(
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(_icon(item.severity), color: color, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(item.title,
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: _ink)),
                            _pill(item.severity.label, color),
                            _pill(isAi ? 'AI (proof of concept)' : 'Fixed rule',
                                isAi ? const Color(0xFF4F46E5) : Colors.grey),
                            if (dismissed) _pill('Dismissed', Colors.grey),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item.batchName} - ${DateFormat('MMM d, h:mm a').format(item.createdAt)}',
                          style: TextStyle(
                              fontSize: 11.5, color: Colors.grey.shade500),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: collapsed ? 'Expand' : 'Collapse',
                    onPressed: () => setState(() {
                      collapsed
                          ? _collapsed.remove(item.id)
                          : _collapsed.add(item.id);
                    }),
                    icon: Icon(
                        collapsed ? Icons.expand_more : Icons.expand_less,
                        color: Colors.grey.shade500),
                  ),
                ]),
                if (!collapsed) ...[
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Text(item.message,
                        style: TextStyle(
                            fontSize: 13,
                            height: 1.4,
                            color: Colors.grey.shade800)),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (!dismissed)
                      _action('Dismiss (this screen only)', color, () {
                        setState(() => _dismissed.add(item.id));
                      })
                    else
                      _action('Show again', _green, () {
                        setState(() => _dismissed.remove(item.id));
                      }),
                  ]),
                ],
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Container(width: 4, color: color),
          ),
        ]),
      ),
    );
  }

  // ---------- Guidance ----------
  Widget _guidanceGrid() {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 800;
      final w = wide ? (c.maxWidth - 14) / 2 : c.maxWidth;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final g in _guidance)
            SizedBox(width: w, child: _guidanceCard(g)),
        ],
      );
    });
  }

  Widget _guidanceCard(GuidanceItem g) {
    final color = _color(g.severity);
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(children: [
        Container(
          width: double.infinity,
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(22, 16, 16, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(_icon(g.severity), color: color, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(g.title,
                        style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _ink)),
                    const SizedBox(height: 4),
                    Text(g.body,
                        style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: Colors.grey.shade700)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: Container(width: 4, color: color),
        ),
      ]),
    );
  }

  // ---------- Empty state ----------
  Widget _emptyState() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(children: [
        Icon(Icons.check_circle_outline, size: 36, color: Colors.grey.shade400),
        const SizedBox(height: 10),
        const Text('No notes right now',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
            'No rule was triggered for this filter. This does not mean the '
            'batch is fine.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
      ]),
    );
  }

  // ---------- Helpers ----------
  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
    );
  }

  Widget _action(String label, Color color, VoidCallback onTap) {
    return TextButton(
      style: TextButton.styleFrom(
        backgroundColor: color.withOpacity(0.10),
        foregroundColor: color,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      onPressed: onTap,
      child: Text(label),
    );
  }
}
