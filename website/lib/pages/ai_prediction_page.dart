import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/prediction_result.dart';
import '../widgets/app_shell.dart';
import '../widgets/prediction_history_card.dart';

class AiPredictionPage extends StatefulWidget {
  const AiPredictionPage({super.key});

  @override
  State<AiPredictionPage> createState() => _AiPredictionPageState();
}

class _AiPredictionPageState extends State<AiPredictionPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);

  // Live document written by ml/live_predict.py (the only writer).
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _liveStream =
      FirebaseFirestore.instance
          .collection('devices')
          .doc('smarttuba-esp32-01')
          .collection('prediction')
          .doc('latest')
          .snapshots();

  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // Re-check "is the live prediction stale?" every 30 seconds.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Color _stageColor(FermentationStage s) {
    switch (s) {
      case FermentationStage.fresh:
        return const Color(0xFF16A34A);
      case FermentationStage.bahal:
        return const Color(0xFFEAB308);
      case FermentationStage.bahalina:
        return const Color(0xFFB45309);
    }
  }

  FermentationStage? _stageFromText(dynamic text) {
    if (text is! String) return null;
    switch (text.toLowerCase()) {
      case 'fresh':
        return FermentationStage.fresh;
      case 'bahal':
        return FermentationStage.bahal;
      case 'bahalina':
        return FermentationStage.bahalina;
    }
    return null;
  }

  double _num(dynamic v) => v is num ? v.toDouble() : 0.0;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/ai-prediction',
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
              _pocBanner(),
              const SizedBox(height: 16),
              _liveSection(),
              const SizedBox(height: 16),
              const PredictionHistoryCard(),
            ],
          ),
        );
      }),
    );
  }

  // ---------- Header / banner ----------
  Widget _header() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('AI Quality Prediction',
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text(
          'Fermentation stage classification (Fresh / Bahal / Bahalina)',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),
      ],
    );
  }

  Widget _pocBanner() {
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
              'Proof of concept. A Random Forest trained on this project\'s own '
              'sensor data (one batch per stage). The live section below is '
              'computed once a minute by a Python script on this computer; the '
              'app only displays it. The pH probe was calibrated once with '
              'pH 4.01 and 6.86 buffers, and its readings rise and '
              'fall with temperature. These results are not validated. A live '
              'prediction on a new sample is an untested use of the model and '
              'may be wrong.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  // =====================================================================
  // LIVE SECTION
  // =====================================================================
  Widget _sectionTitle(String title, String subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 2),
        Text(subtitle,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
      ],
    );
  }

  Widget _liveMessage(IconData icon, String title, String body) {
    return _card(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: Colors.grey.shade500),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(body,
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _liveSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Live prediction',
            'Active batch of the ESP32, last 30 minutes of readings'),
        const SizedBox(height: 10),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _liveStream,
          builder: (context, snap) {
            if (snap.hasError) {
              return _liveMessage(
                Icons.error_outline,
                'Could not read the live prediction',
                'Check that the Firebase emulators are running.\n${snap.error}',
              );
            }
            if (!snap.hasData) {
              return _card(
                child: const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                ),
              );
            }

            final data = snap.data!.data();
            if (data == null) {
              return _liveMessage(
                Icons.hourglass_empty,
                'No live prediction yet',
                'The prediction script has not written anything. Start it with: '
                    'python ml\\live_predict.py',
              );
            }

            final status = data['status'] as String? ?? '';
            final at = (data['predictedAt'] as Timestamp?)?.toDate();
            final stale = at == null ||
                DateTime.now().difference(at) > const Duration(minutes: 3);

            Widget body;
            if (status == 'no_batch') {
              body = _liveMessage(
                Icons.inventory_2_outlined,
                'No active batch',
                'Create or select a batch so the ESP32 readings have somewhere '
                    'to go. The prediction needs readings from the active batch.',
              );
            } else if (status == 'collecting') {
              body = _collectingCard(data);
            } else if (status == 'ok') {
              body = _liveResultCard(data);
            } else {
              body = _liveMessage(
                Icons.help_outline,
                'Unknown status',
                'The live document has status "$status".',
              );
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (stale) ...[
                  _staleBanner(at),
                  const SizedBox(height: 10),
                ],
                body,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _staleBanner(DateTime? at) {
    final when = at == null
        ? 'unknown time'
        : DateFormat('MMM d, h:mm a').format(at.toLocal());
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFEE2E2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded,
              size: 18, color: Color(0xFFB91C1C)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This prediction is old (last update $when). The prediction '
              'script may have stopped, so the values below are not current.',
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF991B1B)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _collectingCard(Map<String, dynamic> data) {
    final count = _num(data['readingCount']).round();
    final min = _num(data['minReadings']).round();
    final window = _num(data['windowMinutes']).round();
    final name = data['batchName'] as String? ?? 'Active batch';
    final double fraction =
        min == 0 ? 0.0 : (count / min).clamp(0.0, 1.0).toDouble();

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(
              child: Text(name,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w700)),
            ),
            _badge(),
          ]),
          const SizedBox(height: 10),
          const Text('Collecting data',
              style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            '$count of $min readings in the last $window minutes. A prediction '
            'needs at least $min readings. If the ESP32 is off or posting to '
            'another batch, this will not fill up.',
            style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: fraction,
              minHeight: 10,
              backgroundColor: Colors.grey.shade200,
              valueColor: const AlwaysStoppedAnimation(_green),
            ),
          ),
        ],
      ),
    );
  }

  Widget _liveResultCard(Map<String, dynamic> data) {
    final stage = _stageFromText(data['predictedStage']);
    if (stage == null) {
      return _liveMessage(
        Icons.help_outline,
        'Unreadable prediction',
        'The live document has no valid predicted stage.',
      );
    }

    final color = _stageColor(stage);
    final double agreement =
        _num(data['confidence']).clamp(0.0, 1.0).toDouble();
    final name = data['batchName'] as String? ?? 'Active batch';
    final savedStage = _stageFromText(data['savedStage']);
    final matches = data['matchesSavedStage'] == true;
    final at = (data['predictedAt'] as Timestamp?)?.toDate();
    final count = _num(data['readingCount']).round();
    final window = _num(data['windowMinutes']).round();

    final ring = Column(children: [
      SizedBox(
        width: 120,
        height: 120,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: agreement,
              strokeWidth: 10,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${(agreement * 100).round()}%',
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
            Text('tree agreement',
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Share of trees voting for this stage',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      const SizedBox(height: 2),
      Text('Not a measured accuracy',
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
    ]);

    final result = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tile(
          'Predicted Stage',
          stage.label,
          subtitle: stage.description,
          color: color,
        ),
        const SizedBox(height: 12),
        _tile(
          'Stage saved on this batch',
          savedStage?.label ?? 'Not set',
          subtitle: matches
              ? 'Prediction agrees with the saved label'
              : 'Prediction differs from the saved label',
          color: matches ? _green : const Color(0xFFB45309),
        ),
      ],
    );

    final inputs = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Model input (last $window min)',
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          _kv('Mean temperature',
              '${_num(data['meanTemperature']).toStringAsFixed(1)} °C'),
          _kv('Mean pH', _num(data['meanPh']).toStringAsFixed(2)),
          _kv('pH variation', _num(data['phVariation']).toStringAsFixed(3)),
          _kv('pH slope per hour',
              _num(data['phSlopePerHour']).toStringAsFixed(3)),
          _kv('Readings used', '$count'),
        ],
      ),
    );

    // Tree votes per stage.
    final probs = (data['probabilities'] as Map?) ?? {};
    final voteRows = <Widget>[];
    for (final s in FermentationStage.values) {
      final key = s.name; // fresh / bahal / bahalina
      final double p = _num(probs[key]).clamp(0.0, 1.0).toDouble();
      voteRows.add(_barRow(
        s.label,
        p,
        '${(p * 100).round()}%',
        _stageColor(s),
      ));
    }

    // Feature importance (percent, from the trained forest).
    final imp = <MapEntry<String, double>>[];
    final rawImp = (data['importances'] as Map?) ?? {};
    rawImp.forEach((k, v) => imp.add(MapEntry(k.toString(), _num(v))));
    imp.sort((a, b) => b.value.compareTo(a.value));
    final maxImp =
        imp.isEmpty ? 1.0 : (imp.first.value <= 0 ? 1.0 : imp.first.value);

    final accuracy = _num(data['testAccuracy']);
    final testWindows = _num(data['testWindows']).round();
    final trainedAt = data['modelTrainedAt'] as String? ?? '';

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              padding: const EdgeInsets.all(9),
              decoration: BoxDecoration(
                color: _green.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.psychology_outlined,
                  color: _green, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                    at == null
                        ? 'Live'
                        : 'Live - updated ${DateFormat('MMM d, h:mm:ss a').format(at.toLocal())}',
                    style:
                        TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
            _badge(),
          ]),
          const SizedBox(height: 20),
          LayoutBuilder(builder: (context, c) {
            if (c.maxWidth > 800) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 200, child: Center(child: ring)),
                  const SizedBox(width: 16),
                  Expanded(child: result),
                  const SizedBox(width: 16),
                  Expanded(child: inputs),
                ],
              );
            }
            return Column(children: [
              ring,
              const SizedBox(height: 16),
              result,
              const SizedBox(height: 16),
              inputs,
            ]);
          }),
          const SizedBox(height: 18),
          const Text('Tree votes per stage',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          ...voteRows,
          const SizedBox(height: 14),
          const Text('Feature importance (from the trained forest)',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(
              'pH and temperature are correlated in this data, so credit is shared between them.',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
          const SizedBox(height: 6),
          for (final e in imp)
            _barRow(e.key, e.value / maxImp, '${e.value.toStringAsFixed(0)}%',
                const Color(0xFF3B82F6)),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'How much to trust this: on its own small test (the later 30% of '
              'each training batch, $testWindows windows) this model scored '
              '${(accuracy * 100).toStringAsFixed(1)}%. That test was one batch '
              'per stage, so it says little about a new sample. This live '
              'prediction is an untested use of the model and may be wrong.'
              '${trainedAt.isEmpty ? '' : ' Model trained: $trainedAt.'}',
              style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(children: [
        Expanded(
          child: Text(label,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
        ),
        Text(value,
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
      ]),
    );
  }

  Widget _barRow(String label, double fraction, String valueText, Color color) {
    final double f = fraction.isNaN ? 0.0 : fraction.clamp(0.0, 1.0).toDouble();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(
          width: 130,
          child: Text(label,
              style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
        ),
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            return Stack(children: [
              Container(
                height: 14,
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
              Container(
                height: 14,
                width: c.maxWidth * f,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(7),
                ),
              ),
            ]);
          }),
        ),
        SizedBox(
          width: 48,
          child: Text(valueText,
              textAlign: TextAlign.right,
              style:
                  const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ),
      ]),
    );
  }

  Widget _tile(String label, String value,
      {required String subtitle, required Color color}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w700, color: color)),
          const SizedBox(height: 2),
          Text(subtitle,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  // ---------- Helpers ----------
  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }

  Widget _badge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Text('PROOF OF CONCEPT',
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(0xFFB45309))),
    );
  }
}
