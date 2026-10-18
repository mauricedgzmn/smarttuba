import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_dashboard_data.dart';
import '../data/mock_prediction_data.dart';
import '../data/mock_recommendation_data.dart';
import '../data/mock_report_data.dart';
import '../models/prediction_result.dart';
import '../models/recommendation_item.dart';
import '../models/report_data.dart';
import '../widgets/app_shell.dart';

class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);

  late final List<ReportData> _reports = getReports();
  int _selected = 0;

  bool get _isDemo =>
      predictionDataSource != DataSourceType.live ||
      temperatureDataSource != DataSourceType.live ||
      pHDataSource != DataSourceType.live;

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

  Color _sevColor(RecommendationSeverity s) {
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

  void _notImplemented(String what) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$what is not implemented yet (demo preview)')),
    );
  }

  PredictionResult? _predictionFor(String batchName) {
    for (final p in getPredictions()) {
      if (p.batchName == batchName) return p;
    }
    return null;
  }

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
          child: _reports.isEmpty
              ? _emptyState()
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _header(),
                    if (_isDemo) ...[
                      const SizedBox(height: 14),
                      _demoBanner(),
                    ],
                    const SizedBox(height: 16),
                    _batchChips(),
                    const SizedBox(height: 16),
                    _reportCard(_reports[_selected]),
                  ],
                ),
        );
      }),
    );
  }

  // ---------- Header ----------
  Widget _header() {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      runSpacing: 12,
      spacing: 16,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Reports',
                style: TextStyle(
                    fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
            const SizedBox(height: 4),
            Text('Generate and download fermentation reports',
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
          ],
        ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          _exportBtn('Export PDF', Icons.picture_as_pdf_outlined,
              const Color(0xFFDC2626)),
          _exportBtn('Export Excel', Icons.grid_on_outlined, _green),
          _exportBtn('Export CSV', Icons.table_chart_outlined,
              const Color(0xFF0D9488)),
          _exportBtn(
              'Print Report', Icons.print_outlined, const Color(0xFF4F46E5)),
        ]),
      ],
    );
  }

  Widget _exportBtn(String label, IconData icon, Color color) {
    return OutlinedButton.icon(
      onPressed: () => _notImplemented(label),
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color.withOpacity(0.5)),
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      ),
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }

  Widget _demoBanner() {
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
              'Demo report using simulated data. Readings, predictions, and '
              'recommendations are placeholders, not measurements or model '
              'output. Export buttons are not functional yet.',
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
        for (var i = 0; i < _reports.length; i++)
          ChoiceChip(
            label: Text(_reports[i].batchName),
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

  // ---------- Report card ----------
  Widget _reportCard(ReportData r) {
    final pred = _predictionFor(r.batchName);
    final recs =
        getRecommendations().where((x) => x.batchName == r.batchName).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: double.infinity,
        color: Colors.white,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _reportHeader(r, pred),
            _section('Batch Information', _batchInfo(r)),
            _section('Sensor Data Summary', _sensorTiles(r)),
            _section('AI Prediction Results', _predictionBlock(pred),
                badge:
                    pred == null ? null : DataSourceBadge.forType(pred.source)),
            _section('Recommendations', _recsBlock(recs),
                badge: DataSourceBadge.forType(recommendationDataSource)),
            _footer(r),
          ],
        ),
      ),
    );
  }

  Widget _reportHeader(ReportData r, PredictionResult? pred) {
    final stageColor = pred == null ? Colors.grey : _stageColor(pred.stage);

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('SMARTTUBA FERMENTATION REPORT',
            style: TextStyle(
                fontSize: 10.5,
                letterSpacing: 0.6,
                fontWeight: FontWeight.w600,
                color: _green)),
        const SizedBox(height: 6),
        Text(r.batchName,
            style: const TextStyle(
                fontSize: 19, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text(
          'Generated: ${DateFormat('M/d/yyyy, h:mm a').format(DateTime.now())}',
          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
        ),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text('Predicted Stage',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
        const SizedBox(height: 2),
        Text(pred?.stage.label ?? '—',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w700, color: stageColor)),
        if (pred != null)
          Text(
            '${(pred.confidence * 100).round()}% confidence · '
            'Quality: ${pred.stage.qualityLabel}',
            style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
          ),
        if (pred != null) ...[
          const SizedBox(height: 6),
          _badge(DataSourceBadge.forType(pred.source)),
        ],
      ],
    );

    return Container(
      width: double.infinity,
      color: _green.withOpacity(0.07),
      padding: const EdgeInsets.all(20),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth > 560) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [Expanded(child: left), right],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [left, const SizedBox(height: 14), right],
        );
      }),
    );
  }

  Widget _section(String title, Widget body, {DataSourceBadge? badge}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(title,
                style: const TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w600, color: _ink)),
            if (badge != null) ...[
              const SizedBox(width: 8),
              _badge(badge),
            ],
          ]),
          const SizedBox(height: 14),
          body,
        ],
      ),
    );
  }

  // ---------- Batch info ----------
  Widget _batchInfo(ReportData r) {
    final items = <MapEntry<String, String>>[
      MapEntry('Start Date', DateFormat('yyyy-MM-dd').format(r.startDate)),
      MapEntry('Sensor ID', r.sensorId),
      MapEntry('Container', r.container),
      MapEntry('Coconut Variety', r.variety),
      MapEntry('Location', r.location),
      MapEntry('Fermentation Time',
          '${r.fermentationDays} day${r.fermentationDays == 1 ? '' : 's'}'),
    ];

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 800 ? 3 : (c.maxWidth > 480 ? 2 : 1);
      const gap = 16.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return Wrap(
        spacing: gap,
        runSpacing: 14,
        children: [
          for (final e in items)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(e.key,
                      style: const TextStyle(
                          fontSize: 11, color: Color(0xFF0D9488))),
                  const SizedBox(height: 2),
                  Text(e.value,
                      style: const TextStyle(fontSize: 13, color: _ink)),
                ],
              ),
            ),
        ],
      );
    });
  }

  // ---------- Sensor tiles ----------
  Widget _sensorTiles(ReportData r) {
    final tiles = [
      _tile('${r.temperature.toStringAsFixed(1)}°C', 'Temperature',
          const Color(0xFFF97316),
          badge: DataSourceBadge.forType(temperatureDataSource)),
      _tile(r.pH.toStringAsFixed(2), 'pH Level', const Color(0xFF0D9488),
          badge: DataSourceBadge.forType(pHDataSource)),
      _tile('${r.brix.toStringAsFixed(1)}°Bx', 'Brix (refractometer)',
          const Color(0xFFEAB308),
          badge: DataSourceBadge.forType(brixDataSource),
          sub: 'Last recorded: ${r.brixLastRecorded}'),
      _tile('${r.fermentationDays}', 'Fermentation Days',
          const Color(0xFF8B5CF6)),
    ];

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth > 800) {
        return IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < tiles.length; i++) ...[
              Expanded(child: tiles[i]),
              if (i < tiles.length - 1) const SizedBox(width: 12),
            ],
          ]),
        );
      }
      final w = (c.maxWidth - 12) / 2;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final t in tiles) SizedBox(width: w, child: t)],
      );
    });
  }

  Widget _tile(String value, String label, Color color,
      {DataSourceBadge? badge, String? sub}) {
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
          if (badge != null) ...[
            const SizedBox(height: 8),
            _badge(badge),
          ],
        ],
      ),
    );
  }

  // ---------- Prediction ----------
  Widget _predictionBlock(PredictionResult? p) {
    if (p == null) {
      return Text('No prediction available for this batch.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600));
    }
    final color = _stageColor(p.stage);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _green.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(p.stage.label,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: color)),
              ),
              Text('Confidence: ${(p.confidence * 100).toStringAsFixed(1)}%',
                  style: const TextStyle(fontSize: 12.5)),
              Text('Quality (Table 1): ${p.stage.qualityLabel}',
                  style:
                      TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
            ],
          ),
          const SizedBox(height: 10),
          Text(p.reasoning,
              style: TextStyle(
                  fontSize: 12.5, height: 1.4, color: Colors.grey.shade800)),
        ],
      ),
    );
  }

  // ---------- Recommendations ----------
  Widget _recsBlock(List<RecommendationItem> recs) {
    if (recs.isEmpty) {
      return Text('No recommendations for this batch.',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final x in recs)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 1),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: _sevColor(x.severity).withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(x.severity.label.toUpperCase(),
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _sevColor(x.severity))),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(TextSpan(children: [
                    TextSpan(
                        text: '${x.title}: ',
                        style: const TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600)),
                    TextSpan(
                        text: x.message,
                        style: TextStyle(
                            fontSize: 12.5, color: Colors.grey.shade800)),
                  ])),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _footer(ReportData r) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        border: Border(top: BorderSide(color: Colors.grey.shade200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Text(
        'SmartTuba · Coconut Wine Fermentation Monitoring · '
        '${_isDemo ? 'DEMO REPORT' : 'Report'} ID: ${r.reportId}',
        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
      ),
    );
  }

  // ---------- Empty state ----------
  Widget _emptyState() {
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Center(
        child: Column(children: [
          Icon(Icons.description_outlined,
              size: 40, color: Colors.grey.shade400),
          const SizedBox(height: 10),
          const Text('No reports yet',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Reports appear once a batch has been created',
              style: TextStyle(color: Colors.grey.shade500, fontSize: 13)),
        ]),
      ),
    );
  }

  // ---------- Helpers ----------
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
