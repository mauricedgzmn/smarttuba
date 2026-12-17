import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

// Reading History for the Live Monitoring page.
// - Day boundaries use Asia/Manila (fixed UTC+8, no daylight saving).
// - Queries use Firestore Timestamps, never formatted date strings.
// - Collapsed by default, so no queries run until it is opened.

class _HistoryRow {
  final DateTime timestamp;
  final double? temperature;
  final double? ph;
  final double? brix;
  final String source;

  const _HistoryRow({
    required this.timestamp,
    required this.source,
    this.temperature,
    this.ph,
    this.brix,
  });

  String get measurement => brix != null ? 'Brix (Sugar)' : 'Live Sensor';
}

class ReadingHistoryCard extends StatefulWidget {
  final String batchId;

  const ReadingHistoryCard({super.key, required this.batchId});

  @override
  State<ReadingHistoryCard> createState() => _ReadingHistoryCardState();
}

class _ReadingHistoryCardState extends State<ReadingHistoryCard> {
  static const int _pageSize = 100;
  static const Duration _manilaOffset = Duration(hours: 8);
  static const Color _green = Color(0xFF16A34A);

  bool _expanded = false;

  // Calendar dates are DateTime.utc(year, month, day) = a Manila calendar date.
  late DateTime _today;
  late DateTime _selected;
  late DateTime _visibleMonth;

  int _limit = _pageSize;
  int? _total;
  Set<int> _markedDays = {};
  int _markerToken = 0;
  int _countToken = 0;

  Stream<QuerySnapshot<Map<String, dynamic>>>? _sensorStream;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _brixStream;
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

  DocumentReference<Map<String, dynamic>> get _batchRef =>
      FirebaseFirestore.instance.collection('batches').doc(widget.batchId);

  Query<Map<String, dynamic>> _sensorQueryFor(DateTime day) {
    return _batchRef
        .collection('sensor_readings')
        .where(
          'timestamp',
          isGreaterThanOrEqualTo: Timestamp.fromDate(_dayStart(day)),
        )
        .where('timestamp', isLessThan: Timestamp.fromDate(_dayEnd(day)))
        .orderBy('timestamp', descending: true);
  }

  Query<Map<String, dynamic>> _brixQueryFor(DateTime day) {
    return _batchRef
        .collection('brix_readings')
        .where(
          'timestamp',
          isGreaterThanOrEqualTo: Timestamp.fromDate(_dayStart(day)),
        )
        .where('timestamp', isLessThan: Timestamp.fromDate(_dayEnd(day)))
        .orderBy('timestamp', descending: true);
  }

  void _subscribe() {
    _sensorStream = _sensorQueryFor(_selected).limit(_limit).snapshots();
    _brixStream = _brixQueryFor(_selected).limit(500).snapshots();
  }

  Future<void> _loadTotal() async {
    final token = ++_countToken;

    try {
      final sensorCount = await _sensorQueryFor(_selected).count().get();
      final brixCount = await _brixQueryFor(_selected).count().get();

      if (!mounted || token != _countToken) return;

      setState(() {
        _total = (sensorCount.count ?? 0) + (brixCount.count ?? 0);
      });
    } catch (_) {
      if (!mounted || token != _countToken) return;
      setState(() => _total = null);
    }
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
          final snap = await _sensorQueryFor(day).limit(1).get();
          if (snap.docs.isNotEmpty) marked.add(d);
        }());
      }

      final monthStart = _dayStart(DateTime.utc(month.year, month.month, 1));
      final monthEnd = _dayStart(DateTime.utc(month.year, month.month + 1, 1));

      checks.add(() async {
        final snap = await _batchRef
            .collection('brix_readings')
            .where(
              'timestamp',
              isGreaterThanOrEqualTo: Timestamp.fromDate(monthStart),
            )
            .where('timestamp', isLessThan: Timestamp.fromDate(monthEnd))
            .get();

        for (final doc in snap.docs) {
          final raw = doc.data()['timestamp'];
          if (raw is Timestamp) {
            marked.add(_toManila(raw.toDate()).day);
          }
        }
      }());

      await Future.wait(checks);
    } catch (_) {
      // Markers are only a visual hint; the table still works without them.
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

    // Checks for a new Manila day twice a minute.
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _tick());
  }

  @override
  void didUpdateWidget(covariant ReadingHistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.batchId != widget.batchId) {
      _limit = _pageSize;
      _total = null;
      _markedDays = {};

      if (_expanded) {
        _subscribe();
        _loadTotal();
        _loadMarkers();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _tick() {
    if (!mounted) return;

    final today = _manilaToday();

    if (today != _today) {
      final followedToday = _selected == _today;

      setState(() {
        _today = today;

        if (followedToday) {
          _selected = today;
          _visibleMonth = DateTime.utc(today.year, today.month, 1);
          _limit = _pageSize;
          _total = null;
          if (_expanded) _subscribe();
        }
      });

      if (_expanded) {
        _loadTotal();
        _loadMarkers();
      }
    } else if (_expanded && _selected == _today) {
      _loadTotal();
    }
  }

  // ---------- Actions ----------

  void _toggle() {
    setState(() {
      _expanded = !_expanded;
      if (_expanded && _sensorStream == null) _subscribe();
    });

    if (_expanded) {
      _loadTotal();
      _loadMarkers();
    }
  }

  void _selectDay(DateTime day) {
    setState(() {
      _selected = day;
      _limit = _pageSize;
      _total = null;
      _subscribe();
    });
    _loadTotal();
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
      _limit = _pageSize;
      _total = null;
      _subscribe();
    });
    _loadTotal();
    _loadMarkers();
  }

  void _loadMore() {
    setState(() {
      _limit += _pageSize;
      _subscribe();
    });
  }

  // ---------- UI ----------

  @override
  Widget build(BuildContext context) {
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
          InkWell(
            onTap: _toggle,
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
                      'History by date',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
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
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            alignment: Alignment.topCenter,
            child: !_expanded
                ? const SizedBox(width: double.infinity, height: 0)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFE5E7EB),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: LayoutBuilder(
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
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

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
              navButton(
                Icons.keyboard_double_arrow_left,
                'Previous year',
                () => _changeMonth(-12),
              ),
              navButton(
                Icons.chevron_left,
                'Previous month',
                () => _changeMonth(-1),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_visibleMonth),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
              navButton(
                Icons.chevron_right,
                'Next month',
                () => _changeMonth(1),
              ),
              navButton(
                Icons.keyboard_double_arrow_right,
                'Next year',
                () => _changeMonth(12),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final label in ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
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
                decoration: const BoxDecoration(
                  color: _green,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Has recorded readings',
                style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600),
              ),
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

  Widget _results() {
    final sensorStream = _sensorStream;
    final brixStream = _brixStream;

    if (sensorStream == null || brixStream == null) {
      return _loadingBox();
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: sensorStream,
      builder: (context, sensorSnap) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: brixStream,
          builder: (context, brixSnap) {
            if (sensorSnap.hasError || brixSnap.hasError) {
              final error = sensorSnap.error ?? brixSnap.error;
              return _messageBox(
                Icons.error_outline,
                'Could not load readings for this date.\n$error',
                Colors.red.shade700,
              );
            }

            if (!sensorSnap.hasData || !brixSnap.hasData) {
              return _loadingBox();
            }

            final rows = <_HistoryRow>[];

            for (final doc in sensorSnap.data!.docs) {
              final data = doc.data();
              final raw = data['timestamp'];
              if (raw is! Timestamp) continue;

              rows.add(
                _HistoryRow(
                  timestamp: raw.toDate(),
                  temperature: (data['temperature'] as num?)?.toDouble(),
                  ph: (data['pH'] as num?)?.toDouble(),
                  source: 'ESP32 / Live',
                ),
              );
            }

            for (final doc in brixSnap.data!.docs) {
              final data = doc.data();
              final raw = data['timestamp'];
              if (raw is! Timestamp) continue;

              rows.add(
                _HistoryRow(
                  timestamp: raw.toDate(),
                  brix: (data['brix'] as num?)?.toDouble(),
                  source: 'Manual',
                ),
              );
            }

            rows.sort((a, b) => b.timestamp.compareTo(a.timestamp));

            final hasMoreSensor = sensorSnap.data!.docs.length >= _limit;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _resultsHeader(rows.length),
                const SizedBox(height: 12),
                if (rows.isEmpty)
                  _messageBox(
                    Icons.event_busy_outlined,
                    'No readings recorded on '
                    '${DateFormat('MMMM d, yyyy').format(_selected)}.',
                    Colors.grey.shade600,
                  )
                else
                  _table(rows),
                if (hasMoreSensor) ...[
                  const SizedBox(height: 10),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: _loadMore,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _green,
                        side: const BorderSide(color: _green),
                      ),
                      icon: const Icon(Icons.expand_more, size: 18),
                      label: const Text('Load more readings'),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Dates and times use Asia/Manila (UTC+8). '
                  'Newest first. Brix values are manual entries.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _resultsHeader(int shown) {
    final isToday = _selected == _today;
    final total = _total;

    final countText = total == null
        ? '$shown shown'
        : shown >= total
            ? '$total reading${total == 1 ? '' : 's'}'
            : 'Showing $shown of $total readings';

    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          DateFormat('EEEE, MMMM d, yyyy').format(_selected),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Color(0xFF111827),
          ),
        ),
        if (isToday)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'Today',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF15803D),
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F6),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            countText,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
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
    );
  }

  Widget _table(List<_HistoryRow> rows) {
    TextStyle heading() => const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF64748B),
        );

    Widget cell(Widget child) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: child,
        );

    Widget value(double? v, int decimals, String unit) {
      if (v == null) {
        return Text(
          '—',
          style: TextStyle(fontSize: 12.5, color: Colors.grey.shade500),
        );
      }

      final suffix = unit.isEmpty ? '' : ' $unit';

      return Text(
        '${v.toStringAsFixed(decimals)}$suffix',
        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
      );
    }

    Widget badge(String label, Color background, Color foreground) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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

    final headerRow = TableRow(
      decoration: const BoxDecoration(color: Color(0xFFF3F4F6)),
      children: [
        for (final h in [
          'Measurement',
          'Temperature',
          'pH',
          'Brix',
          'Date & Time',
          'Source',
        ])
          cell(Text(h, style: heading())),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE5E7EB)),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width =
              constraints.maxWidth < 820 ? 820.0 : constraints.maxWidth;

          return ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 520),
            child: SingleChildScrollView(
              child: SingleChildScrollView(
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
                    defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                    children: [
                      headerRow,
                      for (final row in rows)
                        TableRow(
                          children: [
                            cell(
                              Text(
                                row.measurement,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                            cell(value(row.temperature, 2, '°C')),
                            cell(value(row.ph, 2, '')),
                            cell(value(row.brix, 1, '°Bx')),
                            cell(
                              Text(
                                DateFormat('MMM d, yyyy, h:mm:ss a')
                                    .format(_toManila(row.timestamp)),
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                            cell(
                              Align(
                                alignment: Alignment.centerLeft,
                                child: badge(
                                  row.source,
                                  row.source == 'Manual'
                                      ? const Color(0xFFFEF3C7)
                                      : const Color(0xFFDCFCE7),
                                  row.source == 'Manual'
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
              ),
            ),
          );
        },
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

  Widget _messageBox(IconData icon, String message, Color color) {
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
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: color),
          ),
        ],
      ),
    );
  }
}
