import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../data/mock_dashboard_data.dart' show DataSourceBadge, DataSourceType;
import '../data/mock_recommendation_data.dart';
import '../models/recommendation_item.dart';
import '../widgets/app_shell.dart';

class RecommendationsPage extends StatefulWidget {
  const RecommendationsPage({super.key});

  @override
  State<RecommendationsPage> createState() => _RecommendationsPageState();
}

class _RecommendationsPageState extends State<RecommendationsPage> {
  static const _green = Color(0xFF16A34A);
  static const _ink = Color(0xFF111827);

  late final List<RecommendationItem> _items = getRecommendations();
  late final List<GuidanceItem> _guidance = getGuidance();

  // Local, non-persistent UI state (demo only).
  final Set<String> _resolved = {};
  final Set<String> _snoozed = {};
  final Set<String> _collapsed = {};
  RecommendationSeverity? _filter; // null = All
  bool _showClosed = false;

  bool _isActive(RecommendationItem i) =>
      !_resolved.contains(i.id) && !_snoozed.contains(i.id);

  int _count(RecommendationSeverity s) =>
      _items.where((i) => i.severity == s && _isActive(i)).length;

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

  bool get _isDemo => recommendationDataSource != DataSourceType.live;

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final closedCount = _items.where((i) => !_isActive(i)).length;
    final visible = _items
        .where((i) =>
            (_filter == null || i.severity == _filter) &&
            (_isActive(i) || _showClosed))
        .toList()
      ..sort((a, b) {
        final aa = _isActive(a) ? 0 : 1;
        final bb = _isActive(b) ? 0 : 1;
        return aa.compareTo(bb);
      });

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
              if (_isDemo) ...[
                const SizedBox(height: 14),
                _demoBanner(),
              ],
              const SizedBox(height: 18),
              _summaryCards(),
              const SizedBox(height: 18),
              _filterChips(closedCount),
              const SizedBox(height: 18),
              Row(children: [
                const Text('Batch-Specific Alerts',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
                const SizedBox(width: 8),
                if (_isDemo)
                  _badge(DataSourceBadge.forType(recommendationDataSource)),
              ]),
              const SizedBox(height: 10),
              if (visible.isEmpty)
                _emptyState()
              else
                for (final item in visible) ...[
                  _recCard(item),
                  const SizedBox(height: 12),
                ],
              const SizedBox(height: 16),
              Row(children: [
                const Text('General Fermentation Guidance',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: _ink)),
                const SizedBox(width: 8),
                if (_isDemo)
                  _badge(DataSourceBadge.forType(recommendationDataSource)),
              ]),
              const SizedBox(height: 10),
              _guidanceGrid(),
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
        const Text('AI Recommendations',
            style: TextStyle(
                fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
        const SizedBox(height: 4),
        Text(
          'Guidance based on temperature, pH, Brix, and fermentation time',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
        ),
      ],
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
              'Demo recommendations using simulated data. No recommendation '
              'engine or AI model exists yet, and nothing on this page comes '
              'from sensors. Ranges shown are provisional.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Summary ----------
  Widget _summaryCards() {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth > 800;
      final cards = RecommendationSeverity.values.map(_summaryCard).toList();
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

  Widget _summaryCard(RecommendationSeverity s) {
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
          Text('${_count(s)}',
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
                  ? 'Hide resolved/snoozed ($closedCount)'
                  : 'Show resolved/snoozed ($closedCount)',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
      ],
    );
  }

  // ---------- Recommendation card ----------
  Widget _recCard(RecommendationItem item) {
    final color = _color(item.severity);
    final collapsed = _collapsed.contains(item.id);
    final resolved = _resolved.contains(item.id);
    final snoozed = _snoozed.contains(item.id);
    final closed = resolved || snoozed;

    return Opacity(
      opacity: closed ? 0.6 : 1,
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
                            if (resolved) _pill('Resolved', Colors.grey),
                            if (snoozed) _pill('Snoozed', Colors.grey),
                            if (_isDemo)
                              _badge(DataSourceBadge.forType(item.source)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${item.batchName} · ${DateFormat('MMM d, h:mm a').format(item.createdAt)}',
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
                    if (!closed) ...[
                      _action('Mark Resolved', color, () {
                        setState(() => _resolved.add(item.id));
                        _toast('Marked resolved (demo, not saved)');
                      }),
                      _action('Snooze 1hr', _green, () {
                        setState(() => _snoozed.add(item.id));
                        _toast('Snoozed for 1 hour (demo, not saved)');
                      }),
                    ] else
                      _action(resolved ? 'Reopen' : 'Unsnooze', _green, () {
                        setState(() {
                          _resolved.remove(item.id);
                          _snoozed.remove(item.id);
                        });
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
        const Text('All caught up',
            style: TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text('No active recommendations for this filter',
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
