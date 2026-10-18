import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_dashboard_data.dart' show DataSourceBadge, DataSourceType;
import '../data/mock_prediction_data.dart';
import '../models/prediction_result.dart';
import '../widgets/app_shell.dart';

class AiPredictionPage extends StatefulWidget {
  const AiPredictionPage({super.key});

  @override
  State<AiPredictionPage> createState() => _AiPredictionPageState();
}

class _AiPredictionPageState extends State<AiPredictionPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);

  late final List<PredictionResult> _predictions = getPredictions();
  int _selected = 0;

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
          child: _predictions.isEmpty
              ? _emptyState()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    const SizedBox(height: 14),
                    _demoBanner(),
                    const SizedBox(height: 16),
                    _batchChips(),
                    const SizedBox(height: 16),
                    _resultCard(_predictions[_selected]),
                    const SizedBox(height: 16),
                    _importanceCard(_predictions[_selected]),
                    const SizedBox(height: 16),
                    _historyCard(_predictions[_selected]),
                  ],
                ),
        );
      }),
    );
  }

  // ---------- Header / banner / chips ----------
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

  Widget _demoBanner() {
    if (predictionDataSource == DataSourceType.live) {
      return const SizedBox.shrink();
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF3C7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: Color(0xFFB45309)),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Demo preview. The Random Forest model has not been trained yet. '
              'All predictions, confidence values, and feature importances '
              'on this page are placeholders for UI testing only.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _batchChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (var i = 0; i < _predictions.length; i++)
          ChoiceChip(
            label: Text(_predictions[i].batchName),
            selected: i == _selected,
            showCheckmark: false,
            selectedColor: _green,
            backgroundColor: Colors.white,
            side: BorderSide(
                color: i == _selected ? _green : Colors.grey.shade300),
            labelStyle: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: i == _selected ? Colors.white : Colors.grey.shade700),
            onSelected: (_) => setState(() => _selected = i),
          ),
      ],
    );
  }

  // ---------- Main result card ----------
  Widget _resultCard(PredictionResult p) {
    final color = _stageColor(p.stage);

    final ring = Column(children: [
      SizedBox(
        width: 120,
        height: 120,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: p.confidence,
              strokeWidth: 10,
              backgroundColor: color.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          Column(mainAxisSize: MainAxisSize.min, children: [
            Text('${(p.confidence * 100).round()}%',
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
            Text('confidence',
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
          ]),
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Prediction Confidence',
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    ]);

    final result = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tile(
          'Predicted Stage',
          p.stage.label,
          subtitle: p.stage.description,
          color: color,
        ),
        const SizedBox(height: 12),
        _tile(
          'Quality Classification',
          p.stage.qualityLabel,
          subtitle: 'Per classification rules (Table 1)',
          color: _green,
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
          const Text('Model Input Features',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          for (final f in p.inputs)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(children: [
                Expanded(
                  child: Text(f.label,
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.grey.shade600)),
                ),
                Text(f.value,
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600)),
              ]),
            ),
        ],
      ),
    );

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
                  Text(p.batchName,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w700)),
                  Text(
                    'Demo prediction · ${DateFormat('MMM d, h:mm a').format(p.predictedAt)}',
                    style:
                        TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                  ),
                ],
              ),
            ),
            _badge(DataSourceBadge.forType(p.source)),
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
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _green.withOpacity(0.06),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.trending_up, size: 15, color: _green),
                  const SizedBox(width: 6),
                  const Text('AI Reasoning',
                      style: TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 6),
                Text(p.reasoning,
                    style:
                        TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
              ],
            ),
          ),
        ],
      ),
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

  // ---------- Feature importance ----------
  Widget _importanceCard(PredictionResult p) {
    final maxVal =
        p.importances.map((e) => e.percent).reduce((a, b) => a > b ? a : b);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('Feature Importance',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            const Spacer(),
            _badge(DataSourceBadge.forType(p.source)),
          ]),
          const SizedBox(height: 4),
          Text('How much each input contributed to the prediction',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
          const SizedBox(height: 16),
          for (final f in p.importances)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(
                  width: 130,
                  child: Text(f.label,
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.grey.shade700)),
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
                        width: c.maxWidth * (f.percent / maxVal),
                        decoration: BoxDecoration(
                          color: Color(f.colorValue),
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                    ]);
                  }),
                ),
                SizedBox(
                  width: 48,
                  child: Text('${f.percent.toStringAsFixed(0)}%',
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                          fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  // ---------- History ----------
  Widget _historyCard(PredictionResult p) {
    final rows = p.history.reversed.toList(); // newest first

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            const Text('Prediction History',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            const Spacer(),
            _badge(DataSourceBadge.forType(p.source)),
          ]),
          const SizedBox(height: 12),
          for (var i = 0; i < rows.length; i++)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color:
                    i == 0 ? _green.withOpacity(0.07) : const Color(0xFFF9FAFB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(children: [
                Icon(Icons.schedule, size: 16, color: Colors.grey.shade500),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(DateFormat('yyyy-MM-dd').format(rows[i].date),
                          style: const TextStyle(fontSize: 12.5)),
                      if (i == 0)
                        const Text('Latest',
                            style: TextStyle(fontSize: 10.5, color: _green)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(
                    color: _stageColor(rows[i].stage).withOpacity(0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(rows[i].stage.label,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: _stageColor(rows[i].stage))),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 52,
                  child: Text(
                      '${(rows[i].confidence * 100).toStringAsFixed(1)}%',
                      textAlign: TextAlign.right,
                      style: TextStyle(
                          fontSize: 12.5, color: Colors.grey.shade700)),
                ),
              ]),
            ),
        ],
      ),
    );
  }

  // ---------- Empty state ----------
  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Center(
        child: Column(children: [
          Icon(Icons.psychology_outlined,
              size: 40, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          const Text('No predictions yet',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Predictions will appear here once a batch has readings',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
        ]),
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

  Widget _badge(DataSourceBadge b) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Color(b.backgroundColorValue),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(b.label,
          style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: Color(b.textColorValue))),
    );
  }
}
