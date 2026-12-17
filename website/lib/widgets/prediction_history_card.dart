import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Shows the entries saved by ml/live_predict.py in
/// devices/smarttuba-esp32-01/prediction_history. Read only.
/// - Pick a date on the calendar to see that day's entries.
/// - Day boundaries use Asia/Manila (fixed UTC+8, no daylight saving),
///   the same as the Reading History card on Live Monitoring.
/// - Queries use Firestore Timestamps, never formatted date strings.
class PredictionHistoryCard extends StatefulWidget {
  const PredictionHistoryCard({super.key});

  @override
  State<PredictionHistoryCard> createState() => _PredictionHistoryCardState();
}

class _PredictionHistoryCardState extends State<PredictionHistoryCard> {
  static const _green = Color(0xFF16A34A);
  static const Duration _manilaOffset = Duration(hours: 8);
  static const int _maxPerDay = 200;

  // Calendar dates are DateTime.utc(year, month, day) = a Manila calendar date.
  late DateTime _today;
  late DateTime _selected;
  late DateTime _visibleMonth;

  Set<int> _markedDays = {};
  int _markerToken = 0;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _stream;
  Timer? _timer;

  // ---------- Manila time helpers ----------

  // Returns a DateTime whose fields (year, hour, ...) show Manila wall time.
  DateTime _toManila(DateTime time) => time.toUtc().add(_manilaOffset);

  DateTime _manilaToday() {
    final now = _toManila(DateTime.now());
    return DateTime.utc(now.year, now.month, now.day);
  }

  // The exact instant when a Manila calendar day begins.
  DateTime _dayStart(DateTime day) {
    return DateTime.utc(day.year, day.month, day.day).subtract(_manilaOffset);
  }

  DateTime _dayEnd(DateTime day) {
    return _dayStart(day).add(const Duration(days: 1));
  }

  // ---------- Queries ----------

  CollectionReference<Map<String, dynamic>> get _history =>
      FirebaseFirestore.instance
          .collection('devices')
          .doc('smarttuba-esp32-01')
          .collection('prediction_history');

  Query<Map<String, dynamic>> _queryFor(DateTime day) {
    return _history
        .where(
          'predictedAt',
          isGreaterThanOrEqualTo: Timestamp.fromDate(_dayStart(day)),
        )
        .where('predictedAt', isLessThan: Timestamp.fromDate(_dayEnd(day)))
        .orderBy('predictedAt', descending: true);
  }

  void _subscribe() {
    _stream = _queryFor(_selected).limit(_maxPerDay).snapshots();
  }

  Future<void> _loadMarkers() async {
    final token = ++_markerToken;
    final month = _visibleMonth;
    final daysInMonth = DateTime.utc(month.year, month.month + 1, 0).day;
    final marked = <int>{};

    try {
      final checks = <Future<void>>[];

      for (var d = 1; d <= daysInMonth; d++) {
        final day = DateTime.utc(month.year, month.month, d);
        if (day.isAfter(_today)) break;

        checks.add(() async {
          final snap = await _queryFor(day).limit(1).get();
          if (snap.docs.isNotEmpty) marked.add(d);
        }());
      }

      await Future.wait(checks);
    } catch (_) {
      // Markers are only a visual hint; the list still works without them.
    }

    if (!mounted || token != _markerToken) return;
    setState(() => _markedDays = marked);
  }

  // ---------- Lifecycle ----------

  @override
  void initState() {
    super.initState();
    _today = _manilaToday();
    _selected = _today;
    _visibleMonth = DateTime.utc(_today.year, _today.month, 1);
    _subscribe();
    _loadMarkers();

    // Checks for a new Manila day twice a minute.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;

    final today = _manilaToday();
    if (today == _today) return;

    final followedToday = _selected == _today;

    setState(() {
      _today = today;
      if (followedToday) {
        _selected = today;
        _visibleMonth = DateTime.utc(today.year, today.month, 1);
        _subscribe();
      }
    });
    _loadMarkers();
  }

  // ---------- Actions ----------

  void _selectDay(DateTime day) {
    setState(() {
      _selected = day;
      _subscribe();
    });
  }

  void _changeMonth(int months) {
    setState(() {
      _visibleMonth = DateTime.utc(
        _visibleMonth.year,
        _visibleMonth.month + months,
        1,
      );
      _markedDays = {};
    });
    _loadMarkers();
  }

  void _goToToday() {
    setState(() {
      _today = _manilaToday();
      _selected = _today;
      _visibleMonth = DateTime.utc(_today.year, _today.month, 1);
      _subscribe();
    });
    _loadMarkers();
  }

  // ---------- Small helpers ----------

  Color _stageColor(String s) {
    switch (s.toLowerCase()) {
      case 'fresh':
        return const Color(0xFF16A34A);
      case 'bahal':
        return const Color(0xFFEAB308);
      case 'bahalina':
        return const Color(0xFFB45309);
    }
    return Colors.grey;
  }

  String _label(String s) =>
      s.isEmpty ? '-' : s[0].toUpperCase() + s.substring(1);

  double _num(dynamic v) => v is num ? v.toDouble() : 0.0;

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withOpacity(0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style: TextStyle(
              fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
    );
  }

  Widget _message(IconData icon, String text, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 30, color: color),
          const SizedBox(height: 8),
          Text(text,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: color)),
        ],
      ),
    );
  }

  Widget _loadingBox() {
    return const SizedBox(
      height: 140,
      child: Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: _green),
      ),
    );
  }

  // ---------- Rows ----------

  Widget _row(Map<String, dynamic> d, bool latest) {
    final at = (d['predictedAt'] as Timestamp?)?.toDate();
    final stage = (d['predictedStage'] as String?) ?? '';
    final saved = (d['savedStage'] as String?) ?? '';
    final name = (d['batchName'] as String?) ?? '';
    final matches = d['matchesSavedStage'] == true;
    final agreement = (_num(d['confidence']) * 100).round();
    final temp = _num(d['meanTemperature']).toStringAsFixed(1);
    final ph = _num(d['meanPh']).toStringAsFixed(2);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: latest ? _green.withOpacity(0.07) : const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 170,
            child: Text(
              at == null
                  ? '-'
                  : DateFormat('MMM d, yyyy, h:mm a').format(_toManila(at)),
              style: const TextStyle(fontSize: 12.5),
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(name,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: Colors.grey.shade700)),
          ),
          _pill(_label(stage), _stageColor(stage)),
          Text('$agreement% tree agreement',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
          _pill(
            matches
                ? 'Agrees with label (${_label(saved)})'
                : 'Differs from label (${_label(saved)})',
            matches ? _green : const Color(0xFFEA580C),
          ),
          Text('$temp °C, pH $ph',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
        ],
      ),
    );
  }

  // ---------- Results ----------

  Widget _results() {
    final stream = _stream;
    if (stream == null) return _loadingBox();

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return _message(
            Icons.error_outline,
            'Could not load history for this date.\n${snap.error}',
            Colors.red.shade700,
          );
        }
        if (!snap.hasData) return _loadingBox();

        final docs = snap.data!.docs;
        final isToday = _selected == _today;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  DateFormat('EEEE, MMMM d, yyyy').format(_selected),
                  style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827)),
                ),
                if (isToday)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCFCE7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('Today',
                        style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF15803D))),
                  ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F4F6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${docs.length} entr${docs.length == 1 ? 'y' : 'ies'}',
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700),
                  ),
                ),
                if (!isToday)
                  TextButton.icon(
                    onPressed: _goToToday,
                    style: TextButton.styleFrom(foregroundColor: _green),
                    icon: const Icon(Icons.today, size: 16),
                    label: const Text('Today'),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (docs.isEmpty)
              _message(
                Icons.event_busy_outlined,
                'No prediction history saved on '
                '${DateFormat('MMMM d, yyyy').format(_selected)}.',
                Colors.grey.shade600,
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 520),
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (var i = 0; i < docs.length; i++)
                        _row(docs[i].data(), i == 0),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Dates and times use Asia/Manila (UTC+8). Newest first.',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        );
      },
    );
  }

  // ---------- Calendar ----------

  Widget _calendar() {
    final first = DateTime.utc(_visibleMonth.year, _visibleMonth.month, 1);
    final daysInMonth =
        DateTime.utc(_visibleMonth.year, _visibleMonth.month + 1, 0).day;
    final leading = first.weekday % 7; // Sunday = 0

    final cells = <Widget>[];
    for (var i = 0; i < leading; i++) {
      cells.add(const SizedBox());
    }
    for (var d = 1; d <= daysInMonth; d++) {
      cells.add(_dayCell(DateTime.utc(first.year, first.month, d)));
    }

    Widget navButton(IconData icon, String tip, VoidCallback onTap) {
      return IconButton(
        icon: Icon(icon, size: 18),
        tooltip: tip,
        visualDensity: VisualDensity.compact,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
        onPressed: onTap,
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              navButton(Icons.keyboard_double_arrow_left, 'Previous year',
                  () => _changeMonth(-12)),
              navButton(
                  Icons.chevron_left, 'Previous month', () => _changeMonth(-1)),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_visibleMonth),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827)),
                ),
              ),
              navButton(
                  Icons.chevron_right, 'Next month', () => _changeMonth(1)),
              navButton(Icons.keyboard_double_arrow_right, 'Next year',
                  () => _changeMonth(12)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final label in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Center(
                    child: Text(label,
                        style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade600)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.05,
            children: cells,
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration:
                    const BoxDecoration(color: _green, shape: BoxShape.circle),
              ),
              const SizedBox(width: 6),
              Text('Has saved predictions',
                  style:
                      TextStyle(fontSize: 10.5, color: Colors.grey.shade600)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _dayCell(DateTime day) {
    final isSelected = day == _selected;
    final isToday = day == _today;
    final isFuture = day.isAfter(_today);
    final hasData = _markedDays.contains(day.day);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: isFuture ? null : () => _selectDay(day),
      child: Container(
        margin: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          color: isSelected ? _green : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: isToday && !isSelected
              ? Border.all(color: _green, width: 1.2)
              : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              '${day.day}',
              style: TextStyle(
                fontSize: 12,
                fontWeight:
                    isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? Colors.white
                    : isFuture
                        ? Colors.grey.shade400
                        : const Color(0xFF111827),
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 5,
              height: 5,
              decoration: BoxDecoration(
                color: hasData
                    ? (isSelected ? Colors.white : _green)
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- Build ----------

  @override
  Widget build(BuildContext context) {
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
          Row(children: [
            const Text('Prediction History',
                style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
            const Spacer(),
            Container(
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
            ),
          ]),
          const SizedBox(height: 4),
          Text(
              'History by date. One entry about every 30 minutes, saved '
              'while the prediction script runs. This is a log of what the '
              'unvalidated model said, not a test result. It starts from '
              'when the script was first run with history on.',
              style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 760) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 290, child: _calendar()),
                    const SizedBox(width: 18),
                    Expanded(child: _results()),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _calendar(),
                  const SizedBox(height: 16),
                  _results(),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
