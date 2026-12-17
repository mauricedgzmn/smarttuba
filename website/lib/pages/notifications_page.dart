import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/batch.dart' show Batch;
import '../models/brix_reading.dart';
import '../models/recommendation_item.dart';
import '../models/sensor_reading.dart';
import '../services/batch_service.dart';
import '../services/recommendation_engine.dart';
import '../widgets/app_shell.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  static const _ink = Color(0xFF111827);
  static const _green = Color(0xFF16A34A);

  final BatchService _service = BatchService();

  late final Stream<String?> _activeStream = _service.watchActiveBatchId();
  late final Stream<List<Batch>> _batchesStream = _service.watchBatches();

  String? _streamBatchId;
  Stream<List<SensorReading>>? _sensorStream;
  Stream<List<BrixReading>>? _brixStream;

  Timer? _tick;

  // Screen only. Not saved anywhere.
  final Set<String> _read = {};
  RecommendationSeverity? _filter; // null = All
  bool _showRead = false;

  @override
  void initState() {
    super.initState();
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

  // Device-status notices are pinned at the top.
  bool _isPinned(RecommendationItem i) =>
      i.id == 'device:no-active-batch' || i.id.endsWith(':no-reading');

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

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/notifications',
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
              const Text('Notifications',
                  style: TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w700, color: _ink)),
              const SizedBox(height: 4),
              Text('In-app alerts for the active batch',
                  style:
                      TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
              const SizedBox(height: 14),
              _banner(),
              const SizedBox(height: 18),
              _content(),
            ],
          ),
        );
      }),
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
              'These notifications appear only inside the app while it is '
              'open. Push, email and SMS notifications are not built yet. '
              'They use the same simple fixed rules as the Recommendations '
              'page (not AI), and the limits are provisional and not '
              'validated. "Mark read" only changes this screen and is not '
              'saved.',
              style: TextStyle(fontSize: 12.5, color: Color(0xFF92400E)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loading() {
    return const Padding(
      padding: EdgeInsets.all(32),
      child: Center(child: CircularProgressIndicator(strokeWidth: 3)),
    );
  }

  Widget _errorBox(Object error) {
    return _plain('Could not load notifications',
        'Check that the Firebase emulators are running and that you are signed in.\n$error');
  }

  Widget _plain(String title, String body) {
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

  Widget _content() {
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
          return _list([buildNoActiveBatchAlert(DateTime.now())]);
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
                    final items = buildRecommendations(
                      batchId: batchId,
                      batchName: name,
                      isMonitored: true,
                      latestReading: readings.isEmpty ? null : readings.last,
                      brixReadings: brix.data!,
                      now: DateTime.now(),
                    );
                    return _list(items);
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _list(List<RecommendationItem> items) {
    final sorted = [...items]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt)); // newest first

    final pinned = sorted.where(_isPinned).toList();
    final rest = sorted.where((i) => !_isPinned(i)).toList();

    final unread = sorted.where((i) => !_read.contains(i.id)).length;
    final readCount = rest.where((i) => _read.contains(i.id)).length;

    final visible = rest
        .where((i) =>
            (_filter == null || i.severity == _filter) &&
            (_showRead || !_read.contains(i.id)))
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Text('$unread unread',
              style: const TextStyle(
                  fontSize: 15, fontWeight: FontWeight.w700, color: _ink)),
          const Spacer(),
          if (unread > 0)
            TextButton(
              onPressed: () =>
                  setState(() => _read.addAll(sorted.map((i) => i.id))),
              child: const Text('Mark all read'),
            ),
        ]),
        const SizedBox(height: 8),
        if (pinned.isNotEmpty) ...[
          Row(children: [
            const Icon(Icons.push_pin_outlined, size: 16, color: _ink),
            const SizedBox(width: 6),
            const Text('Device status',
                style: TextStyle(
                    fontSize: 13.5, fontWeight: FontWeight.w700, color: _ink)),
          ]),
          const SizedBox(height: 8),
          for (final item in pinned) ...[
            _card(item, pinned: true),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 6),
        ],
        _filterChips(readCount),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          _plain(
              pinned.isEmpty
                  ? 'No notifications right now'
                  : 'No other notifications',
              'No rule was triggered for this filter, or they are marked '
              'read. This does not mean the batch is fine.')
        else
          for (final item in visible) ...[
            _card(item),
            const SizedBox(height: 10),
          ],
      ],
    );
  }

  Widget _filterChips(int readCount) {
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
        if (readCount > 0)
          TextButton.icon(
            onPressed: () => setState(() => _showRead = !_showRead),
            icon: Icon(
                _showRead
                    ? Icons.visibility_off_outlined
                    : Icons.visibility_outlined,
                size: 16,
                color: Colors.grey.shade600),
            label: Text(
              _showRead ? 'Hide read ($readCount)' : 'Show read ($readCount)',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
            ),
          ),
      ],
    );
  }

  Widget _card(RecommendationItem item, {bool pinned = false}) {
    final color = _color(item.severity);
    final isRead = _read.contains(item.id);

    return Opacity(
      opacity: isRead ? 0.6 : 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: pinned ? color.withOpacity(0.05) : Colors.white,
              border: pinned
                  ? Border.all(color: color.withOpacity(0.4), width: 1.2)
                  : null,
              borderRadius: BorderRadius.circular(14),
            ),
            padding: const EdgeInsets.fromLTRB(22, 14, 12, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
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
                          if (!isRead)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  color: color, shape: BoxShape.circle),
                            ),
                          Text(item.title,
                              style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: _ink)),
                          Text(item.severity.label,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: color)),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.batchName} - ${DateFormat('MMM d, h:mm a').format(item.createdAt)}',
                        style: TextStyle(
                            fontSize: 11.5, color: Colors.grey.shade500),
                      ),
                      const SizedBox(height: 8),
                      Text(item.message,
                          style: TextStyle(
                              fontSize: 13,
                              height: 1.4,
                              color: Colors.grey.shade800)),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() {
                    isRead ? _read.remove(item.id) : _read.add(item.id);
                  }),
                  child: Text(isRead ? 'Mark unread' : 'Mark read',
                      style: TextStyle(
                          fontSize: 12,
                          color: isRead ? Colors.grey.shade600 : _green)),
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
      ),
    );
  }
}
