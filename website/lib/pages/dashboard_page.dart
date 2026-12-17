import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../models/batch.dart';
import '../models/app_user.dart';
import '../services/batch_service.dart';
import '../services/auth_service.dart';
import '../widgets/app_shell.dart';
import '../widgets/charts/trend_chart.dart';
import '../widgets/active_batch_selector.dart';
import '../widgets/batch_comparison_card.dart';

const Color _green = Color(0xFF16A34A);
const Color _darkGreen = Color(0xFF15803D);
const Color _background = Color(0xFFF5FAF5);
const Color _textDark = Color(0xFF111827);
const Color _orange = Color(0xFFF97316);
const Color _teal = Color(0xFF0D9488);
const Color _blue = Color(0xFF0EA5E9);
const Color _yellow = Color(0xFFEAB308);

enum DataSourceType {
  live,
  manual,
}

class DataSourceBadge {
  final String label;
  final int backgroundColorValue;
  final int textColorValue;

  const DataSourceBadge({
    required this.label,
    required this.backgroundColorValue,
    required this.textColorValue,
  });

  factory DataSourceBadge.forType(DataSourceType type) {
    switch (type) {
      case DataSourceType.live:
        return const DataSourceBadge(
          label: 'LIVE',
          backgroundColorValue: 0xFFDCFCE7,
          textColorValue: 0xFF15803D,
        );
      case DataSourceType.manual:
        return const DataSourceBadge(
          label: 'MANUAL',
          backgroundColorValue: 0xFFFEF3C7,
          textColorValue: 0xFF92400E,
        );
    }
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  Stream<QuerySnapshot<Map<String, dynamic>>> _sensorStream() {
    final firestore = FirebaseFirestore.instance;

    return firestore
        .collection('devices')
        .doc('smarttuba-esp32-01')
        .snapshots()
        .asyncExpand((deviceSnapshot) {
      final activeBatchId = deviceSnapshot.data()?['activeBatchId'];

      if (activeBatchId is! String || activeBatchId.isEmpty) {
        return Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
      }

      return firestore
          .collection('batches')
          .doc(activeBatchId)
          .collection('sensor_readings')
          .orderBy('timestamp', descending: true)
          .limit(50)
          .snapshots();
    });
  }

  Future<void> _showRecordBrixDialog(
    BuildContext context,
    List<Batch> batches,
  ) async {
    Batch? selectedBatch = batches.isNotEmpty ? batches.first : null;
    final brixController = TextEditingController();
    final batchService = BatchService();
    var isSaving = false;
    String? errorMessage;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> save() async {
            final batch = selectedBatch;

            if (batch == null) {
              setDialogState(() => errorMessage = 'Create a batch first.');
              return;
            }

            final value = double.tryParse(brixController.text.trim());

            if (value == null || value < 0 || value > 32) {
              setDialogState(
                () => errorMessage = 'Enter a Brix value from 0 to 32.',
              );
              return;
            }

            setDialogState(() {
              isSaving = true;
              errorMessage = null;
            });

            try {
              await batchService.addBrixReading(
                batchId: batch.id,
                brix: value,
              );

              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Saved ${value.toStringAsFixed(1)} °Bx '
                      'for ${batch.batchName}.',
                    ),
                  ),
                );
              }
            } on ReadingValidationException catch (e) {
              setDialogState(() {
                isSaving = false;
                errorMessage = e.message;
              });
            } on BatchAccessException catch (e) {
              setDialogState(() {
                isSaving = false;
                errorMessage = e.message;
              });
            } on NotSignedInException catch (e) {
              setDialogState(() {
                isSaving = false;
                errorMessage = e.message;
              });
            } catch (_) {
              setDialogState(() {
                isSaving = false;
                errorMessage =
                    'Could not save. Check that the emulators are running.';
              });
            }
          }

          return AlertDialog(
            title: const Text('Record Brix'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Batch',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<Batch>(
                    initialValue: selectedBatch,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: batches
                        .map(
                          (batch) => DropdownMenuItem<Batch>(
                            value: batch,
                            child: Text(
                              batch.batchName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: isSaving
                        ? null
                        : (value) {
                            setDialogState(() => selectedBatch = value);
                          },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Brix (°Bx)',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: brixController,
                    enabled: !isSaving,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      hintText: 'e.g. 16.2',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Time: ${DateFormat('h:mm a, MMM d').format(DateTime.now())}',
                    style: TextStyle(color: Colors.grey.shade600),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      errorMessage!,
                      style: TextStyle(
                        color: Colors.red.shade700,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSaving ? null : () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: _green),
                onPressed: isSaving ? null : save,
                child: isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save Reading'),
              ),
            ],
          );
        },
      ),
    );

    brixController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final batchService = BatchService();
    final authService = AuthService();

    return AppShell(
      currentRoute: '/dashboard',
      child: Container(
        color: _background,
        child: LayoutBuilder(
          builder: (context, constraints) {
            const maxContentWidth = 1200.0;
            final horizontalPadding =
                constraints.maxWidth > maxContentWidth + 56
                    ? (constraints.maxWidth - maxContentWidth) / 2
                    : 28.0;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                24,
                horizontalPadding,
                40,
              ),
              child: StreamBuilder<List<Batch>>(
                stream: batchService.watchBatches(),
                builder: (context, batchSnapshot) {
                  final batches = batchSnapshot.data ?? [];

                  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _sensorStream(),
                    builder: (context, sensorSnapshot) {
                      final readings = sensorSnapshot.data?.docs.toList() ?? [];

                      readings.sort((a, b) {
                        final aTime = _readTimestamp(a.data()) ??
                            DateTime.fromMillisecondsSinceEpoch(0);
                        final bTime = _readTimestamp(b.data()) ??
                            DateTime.fromMillisecondsSinceEpoch(0);
                        return bTime.compareTo(aTime);
                      });

                      final latest = readings.isNotEmpty
                          ? readings.first.data()
                          : <String, dynamic>{};

                      final temperature = _readNumber(latest['temperature']);
                      final ph = _readNumber(latest['pH']);
                      final latestTime = _readTimestamp(latest);

                      final tempData = _chartData(readings, 'temperature');
                      final phData = _chartData(readings, 'pH');

                      final hasError = sensorSnapshot.hasError;
                      final hasTemperature = temperature != null;
                      final hasPH = ph != null;

                      final tempBadge = _sensorBadge(
                        isLive: hasTemperature && !hasError,
                      );
                      final phBadge = _sensorBadge(
                        isLive: hasPH && !hasError,
                      );
                      final brixBadge =
                          DataSourceBadge.forType(DataSourceType.manual);

                      final sensorConnected =
                          !hasError && (hasTemperature || hasPH);

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: BoxDecoration(
                                  color: hasError
                                      ? Colors.red
                                      : sensorConnected
                                          ? _green
                                          : _yellow,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  hasError
                                      ? 'Sensor Connection Error'
                                      : sensorConnected
                                          ? 'Sensor Connected'
                                          : 'Waiting for Sensor Data',
                                  style: TextStyle(
                                    color: hasError
                                        ? Colors.red
                                        : sensorConnected
                                            ? _darkGreen
                                            : const Color(0xFF92400E),
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (sensorSnapshot.connectionState ==
                                  ConnectionState.waiting)
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: _green,
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            latestTime == null
                                ? 'No sensor timestamp available'
                                : 'Last sensor reading: '
                                    '${DateFormat('MMM d, yyyy · h:mm:ss a').format(latestTime)}',
                            style: TextStyle(
                              color: Colors.grey.shade600,
                              fontSize: 12,
                            ),
                          ),
                          if (hasError) ...[
                            const SizedBox(height: 8),
                            Text(
                              'Could not load sensor readings. Check your '
                              'Firestore emulator and connection.',
                              style: TextStyle(
                                color: Colors.red.shade700,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 16),
                          ActiveBatchSelector(batches: batches),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Expanded(
                                child: FutureBuilder<AppUser?>(
                                  future: authService.getCurrentAppUser(),
                                  builder: (context, userSnapshot) {
                                    final stored =
                                        userSnapshot.data?.fullName.trim() ??
                                            '';
                                    final name = stored.isNotEmpty
                                        ? stored
                                        : authService.fallbackName;
                                    final first =
                                        name == null || name.trim().isEmpty
                                            ? ''
                                            : name
                                                .trim()
                                                .split(RegExp(r'\s+'))
                                                .first;

                                    return Text(
                                      first.isEmpty
                                          ? 'Hello 👋'
                                          : 'Hello, $first 👋',
                                      style: const TextStyle(
                                        fontSize: 25,
                                        fontWeight: FontWeight.w800,
                                        color: _textDark,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _showRecordBrixDialog(context, batches),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: _green,
                                  side: const BorderSide(color: _green),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.science_outlined,
                                  size: 17,
                                ),
                                label: const Text('Record Brix'),
                              ),
                              const SizedBox(width: 8),
                              FilledButton.icon(
                                onPressed: () =>
                                    context.go('/fermentation-input'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: _green,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 12,
                                  ),
                                ),
                                icon: const Icon(Icons.add, size: 18),
                                label: const Text('New Batch'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          const Text(
                            'Fermentation Overview',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _textDark,
                            ),
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, cardConstraints) {
                              final width = cardConstraints.maxWidth;
                              final columns = width > 1000
                                  ? 4
                                  : width > 620
                                      ? 2
                                      : 1;
                              const gap = 12.0;
                              final cardWidth =
                                  (width - (columns - 1) * gap) / columns;

                              final cards = <Widget>[
                                _StatCard(
                                  icon: Icons.science_outlined,
                                  iconColor: _green,
                                  value: '${batches.length}',
                                  label: 'Active Batches',
                                  sub: 'From your batch records',
                                ),
                                _StatCard(
                                  icon: Icons.thermostat,
                                  iconColor: _orange,
                                  value: temperature == null
                                      ? '—'
                                      : '${temperature.toStringAsFixed(1)}°C',
                                  label: 'Current Temperature',
                                  sub: temperature == null
                                      ? 'No temperature reading available'
                                      : 'Latest Firestore sensor reading',
                                  badge: tempBadge,
                                ),
                                _StatCard(
                                  icon: Icons.water_drop_outlined,
                                  iconColor: _blue,
                                  value:
                                      ph == null ? '—' : ph.toStringAsFixed(2),
                                  label: 'Current pH',
                                  sub: ph == null
                                      ? 'No pH reading available'
                                      : 'Latest Firestore sensor reading',
                                  badge: phBadge,
                                ),
                                _LatestBrixCard(badge: brixBadge),
                              ];

                              return Wrap(
                                spacing: gap,
                                runSpacing: gap,
                                children: cards
                                    .map(
                                      (card) => SizedBox(
                                        width: cardWidth,
                                        child: card,
                                      ),
                                    )
                                    .toList(),
                              );
                            },
                          ),
                          const SizedBox(height: 24),
                          const Text(
                            'Live Sensor Trends',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: _textDark,
                            ),
                          ),
                          const SizedBox(height: 12),
                          LayoutBuilder(
                            builder: (context, chartConstraints) {
                              final wide = chartConstraints.maxWidth > 760;

                              final tempChart = _ChartCard(
                                title: 'Temperature Over Time',
                                badge: tempBadge,
                                child: tempData.isEmpty
                                    ? const _EmptyChart(
                                        message:
                                            'Waiting for temperature readings',
                                      )
                                    : TrendChart(
                                        data: tempData,
                                        lineColor: _orange,
                                        decimalPlaces: 2,
                                      ),
                              );

                              final phChart = _ChartCard(
                                title: 'pH Level Over Time',
                                badge: phBadge,
                                child: phData.isEmpty
                                    ? const _EmptyChart(
                                        message: 'Waiting for pH readings',
                                      )
                                    : TrendChart(
                                        data: phData,
                                        lineColor: _teal,
                                        decimalPlaces: 2,
                                      ),
                              );

                              if (wide) {
                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: tempChart),
                                    const SizedBox(width: 16),
                                    Expanded(child: phChart),
                                  ],
                                );
                              }

                              return Column(
                                children: [
                                  tempChart,
                                  const SizedBox(height: 16),
                                  phChart,
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 16),
                          _BrixChartCard(badge: brixBadge),
                          const SizedBox(height: 16),
                          BatchComparisonCard(batches: batches),
                          const SizedBox(height: 28),
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'My Fermentation Batches',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: _textDark,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    context.go('/fermentation-input'),
                                icon: const Icon(
                                  Icons.add,
                                  size: 16,
                                  color: _green,
                                ),
                                label: const Text(
                                  'Add New',
                                  style: TextStyle(color: _green),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (batchSnapshot.hasError)
                            const _InfoPanel(
                              message:
                                  'Could not load batches. Please check your '
                                  'batch service and Firestore connection.',
                            )
                          else if (batches.isEmpty)
                            const _InfoPanel(
                              icon: Icons.science_outlined,
                              title: 'No batches yet',
                              message:
                                  'Create your first batch to start monitoring.',
                            )
                          else
                            LayoutBuilder(
                              builder: (context, batchConstraints) {
                                final wide = batchConstraints.maxWidth > 760;
                                final batchWidth = wide
                                    ? (batchConstraints.maxWidth - 16) / 2
                                    : batchConstraints.maxWidth;

                                return Wrap(
                                  spacing: 16,
                                  runSpacing: 16,
                                  children: batches.map((batch) {
                                    return SizedBox(
                                      width: batchWidth,
                                      child: GestureDetector(
                                        onTap: () =>
                                            context.go('/batch/${batch.id}'),
                                        child: _BatchCard(batch: batch),
                                      ),
                                    );
                                  }).toList(),
                                );
                              },
                            ),
                        ],
                      );
                    },
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

DataSourceBadge _sensorBadge({required bool isLive}) {
  if (isLive) {
    return DataSourceBadge.forType(DataSourceType.live);
  }

  return const DataSourceBadge(
    label: 'NO DATA',
    backgroundColorValue: 0xFFF3F4F6,
    textColorValue: 0xFF6B7280,
  );
}

double? _readNumber(dynamic value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

DateTime? _readTimestamp(Map<String, dynamic> data) {
  final value = data['timestamp'];

  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;

  if (value is String) {
    return DateTime.tryParse(value);
  }

  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }

  return null;
}

List<FlSpot> _chartData(
  List<QueryDocumentSnapshot<Map<String, dynamic>>> readings,
  String field,
) {
  final points = <FlSpot>[];

  for (final doc in readings) {
    final data = doc.data();
    final value = _readNumber(data[field]);
    final time = _readTimestamp(data);

    if (value != null && value.isFinite && time != null) {
      points.add(
        FlSpot(time.millisecondsSinceEpoch.toDouble(), value),
      );
    }
  }

  points.sort((a, b) => a.x.compareTo(b.x));

  return points;
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;
  final String? sub;
  final DataSourceBadge? badge;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
    this.sub,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 116),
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: iconColor.withOpacity(0.11),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: _textDark,
                      ),
                    ),
                    if (badge != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Color(badge!.backgroundColorValue),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          badge!.label,
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Color(badge!.textColorValue),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade700,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (sub != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    sub!,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: Colors.grey.shade500,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  final String title;
  final DataSourceBadge badge;
  final Widget child;

  const _ChartCard({
    required this.title,
    required this.badge,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 275,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: _textDark,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Color(badge.backgroundColorValue),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  badge.label,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: Color(badge.textColorValue),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _EmptyChart extends StatelessWidget {
  final String message;

  const _EmptyChart({required this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.show_chart, size: 32, color: Colors.grey.shade400),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.grey.shade500,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  final IconData icon;
  final String? title;
  final String message;

  const _InfoPanel({
    this.icon = Icons.info_outline,
    this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5EEE5)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 34, color: Colors.grey.shade400),
          if (title != null) ...[
            const SizedBox(height: 10),
            Text(
              title!,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 5),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchCard extends StatelessWidget {
  final Batch batch;

  const _BatchCard({required this.batch});

  Color _stageColor(FermentationStage stage) {
    switch (stage) {
      case FermentationStage.fresh:
        return _green;
      case FermentationStage.bahal:
        return const Color(0xFFEA580C);
      case FermentationStage.bahalina:
        return const Color(0xFF0F766E);
    }
  }

  Widget _photoPlaceholder(String message) {
    return Container(
      height: 150,
      width: double.infinity,
      color: const Color(0xFFF3F4F6),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.image_outlined,
            size: 28,
            color: Colors.grey.shade400,
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bottlePhoto() {
    final url = batch.bottleImageUrl;

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: url.isEmpty
          ? _photoPlaceholder('No bottle photo')
          : Image.network(
              url,
              height: 150,
              width: double.infinity,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) {
                if (progress == null) return child;
                return _photoPlaceholder('Loading photo...');
              },
              errorBuilder: (context, error, stackTrace) {
                return _photoPlaceholder('Photo unavailable');
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stageColor = _stageColor(batch.stage);

    return Container(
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
          _bottlePhoto(),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Text(
                  batch.batchName,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: _textDark,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: stageColor.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  batch.stage.label,
                  style: TextStyle(
                    color: stageColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '${batch.sensorId.isEmpty ? "—" : batch.sensorId} · '
            '${batch.location.isEmpty ? "—" : batch.location}',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _sensorMiniStat(
                  field: 'temperature',
                  label: 'Temp · Latest sensor',
                  color: _orange,
                  format: (v) => '${v.toStringAsFixed(1)}°C',
                ),
              ),
              Expanded(
                child: _sensorMiniStat(
                  field: 'pH',
                  label: 'pH · Latest sensor',
                  color: _teal,
                  format: (v) => v.toStringAsFixed(2),
                ),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('batches')
                      .doc(batch.id)
                      .collection('brix_readings')
                      .orderBy('timestamp', descending: true)
                      .limit(1)
                      .snapshots(),
                  builder: (context, snapshot) {
                    final docs = snapshot.data?.docs ?? [];
                    final latestBrix = docs.isNotEmpty
                        ? _readNumber(docs.first.data()['brix'])
                        : null;
                    final brix = latestBrix ?? batch.sugarBrix;

                    return _miniStat(
                      '${brix.toStringAsFixed(1)}°Bx',
                      'Brix · Manual',
                      _yellow,
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Started: ${DateFormat('MMM d, h:mm a').format(batch.startDate)}',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Duration: ${batch.fermentationTimeDays} day(s)',
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sensorMiniStat({
    required String field,
    required String label,
    required Color color,
    required String Function(double) format,
  }) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('batches')
          .doc(batch.id)
          .collection('sensor_readings')
          .orderBy('timestamp', descending: true)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final value =
            docs.isNotEmpty ? _readNumber(docs.first.data()[field]) : null;

        return _miniStat(value == null ? '—' : format(value), label, color);
      },
    );
  }

  Widget _miniStat(String value, String label, Color color) {
    return Container(
      margin: const EdgeInsets.only(right: 6),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            value,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9.5,
              color: Colors.grey.shade600,
            ),
          ),
        ],
      ),
    );
  }
}

Stream<QuerySnapshot<Map<String, dynamic>>> _brixStream() {
  final firestore = FirebaseFirestore.instance;

  return firestore
      .collection('devices')
      .doc('smarttuba-esp32-01')
      .snapshots()
      .asyncExpand((deviceSnapshot) {
    final activeBatchId = deviceSnapshot.data()?['activeBatchId'];

    if (activeBatchId is! String || activeBatchId.isEmpty) {
      return Stream<QuerySnapshot<Map<String, dynamic>>>.empty();
    }

    return firestore
        .collection('batches')
        .doc(activeBatchId)
        .collection('brix_readings')
        .orderBy('timestamp', descending: true)
        .limit(50)
        .snapshots();
  });
}

class _LatestBrixCard extends StatelessWidget {
  final DataSourceBadge badge;

  const _LatestBrixCard({required this.badge});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _brixStream(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs ?? [];
        final latest =
            docs.isNotEmpty ? docs.first.data() : <String, dynamic>{};
        final brix = _readNumber(latest['brix']);
        final time = _readTimestamp(latest);

        String sub;
        if (snapshot.hasError) {
          sub = 'Could not load Brix readings';
        } else if (brix == null) {
          sub = 'No Brix recorded for the active batch';
        } else if (time == null) {
          sub = 'Manual reading';
        } else {
          sub = 'Manual · ${DateFormat('MMM d, h:mm a').format(time)}';
        }

        return _StatCard(
          icon: Icons.star_border,
          iconColor: _yellow,
          value: brix == null ? '—' : '${brix.toStringAsFixed(1)}°Bx',
          label: 'Latest Brix',
          sub: sub,
          badge: badge,
        );
      },
    );
  }
}

class _BrixChartCard extends StatelessWidget {
  final DataSourceBadge badge;

  const _BrixChartCard({required this.badge});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _brixStream(),
      builder: (context, snapshot) {
        final docs = snapshot.data?.docs.toList() ?? [];
        final data = _chartData(docs, 'brix');

        return _ChartCard(
          title: 'Brix Progression · Manual',
          badge: badge,
          child: data.isEmpty
              ? const _EmptyChart(
                  message: 'No Brix readings for the active batch yet',
                )
              : TrendChart(
                  data: data,
                  lineColor: _yellow,
                  curved: false,
                  showDots: true,
                ),
        );
      },
    );
  }
}
