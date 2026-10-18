import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import '../models/batch.dart';
import '../models/sensor_reading.dart';
import '../services/batch_service.dart';
import '../widgets/app_shell.dart';
import '../widgets/delete_batch_dialog.dart';

class BatchDetailPage extends StatefulWidget {
  final String batchId;

  const BatchDetailPage({super.key, required this.batchId});

  @override
  State<BatchDetailPage> createState() => _BatchDetailPageState();
}

class _BatchDetailPageState extends State<BatchDetailPage> {
  final _batchService = BatchService();

  Color _stageColor(FermentationStage stage) {
    switch (stage) {
      case FermentationStage.fresh:
        return const Color(0xFF16A34A);
      case FermentationStage.bahal:
        return const Color(0xFFEA580C);
      case FermentationStage.bahalina:
        return const Color(0xFF0F766E);
    }
  }

  String? Function(String?) _rangeValidator(double min, double max) {
    return (v) {
      final n = double.tryParse(v ?? '');
      if (n == null) return 'Required';
      if (n < min || n > max) return 'Must be $min to $max';
      return null;
    };
  }

  /// Opens the confirmation dialog. Nothing is deleted unless the user
  /// confirms; on success we leave this page (the batch no longer exists).
  Future<void> _confirmDelete(Batch batch) async {
    final deleted = await showDeleteBatchDialog(
      context: context,
      batch: batch,
      service: _batchService,
    );
    if (!deleted || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    context.go('/dashboard');
    messenger.showSnackBar(
      const SnackBar(content: Text('Fermentation batch deleted successfully.')),
    );
  }

  /// Manual entry. Temperature + pH are saved as a sensor reading with
  /// sensorId 'manual-entry' (until the ESP32 is connected); Brix is saved
  /// as a manual Brix reading.
  Future<void> _showAddReadingDialog() async {
    final tempController = TextEditingController();
    final pHController = TextEditingController();
    final sugarController = TextEditingController();
    final brixNotesController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (dialogContext) {
        var saving = false;
        String? error;

        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Log a new reading'),
            content: SizedBox(
              width: 360,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Manual entry. Once the ESP32 is connected, '
                        'temperature and pH will be recorded automatically.',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: tempController,
                        decoration: const InputDecoration(
                            labelText: 'Temperature (°C)'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: _rangeValidator(-55, 125),
                      ),
                      TextFormField(
                        controller: pHController,
                        decoration:
                            const InputDecoration(labelText: 'pH Level'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: _rangeValidator(0, 14),
                      ),
                      TextFormField(
                        controller: sugarController,
                        decoration: const InputDecoration(
                            labelText: 'Brix (°Bx, refractometer)'),
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        validator: _rangeValidator(0, 32),
                      ),
                      TextFormField(
                        controller: brixNotesController,
                        decoration: const InputDecoration(
                            labelText: 'Brix notes (optional)'),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        Text(error!,
                            style: const TextStyle(
                                color: Color(0xFFDC2626), fontSize: 12.5)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await _batchService.addSensorReading(
                            batchId: widget.batchId,
                            temperature: double.parse(tempController.text),
                            pH: double.parse(pHController.text),
                            sensorId: 'manual-entry',
                          );
                          await _batchService.addBrixReading(
                            batchId: widget.batchId,
                            brix: double.parse(sugarController.text),
                            notes: brixNotesController.text,
                          );
                          if (ctx.mounted) Navigator.pop(ctx);
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() {
                              saving = false;
                              error = e.toString();
                            });
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Save reading'),
              ),
            ],
          ),
        );
      },
    );

    tempController.dispose();
    pHController.dispose();
    sugarController.dispose();
    brixNotesController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/batches',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddReadingDialog,
        backgroundColor: Colors.teal,
        icon: const Icon(Icons.add),
        label: const Text('Log reading'),
      ),
      child: FutureBuilder<Batch?>(
        future: _batchService.getBatch(widget.batchId),
        builder: (context, batchSnapshot) {
          if (batchSnapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          final batch = batchSnapshot.data;
          if (batch == null) {
            return Center(
              child: Text('Batch not found',
                  style: TextStyle(color: Colors.grey.shade600)),
            );
          }

          return Align(
            alignment: Alignment.topLeft,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(28, 24, 28, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(batch.batchName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 24, fontWeight: FontWeight.w700)),
                        ),
                        const SizedBox(width: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: _stageColor(batch.stage).withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            batch.stage.label,
                            style: TextStyle(
                              color: _stageColor(batch.stage),
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const Spacer(),
                        // Subtle destructive action; opens a confirmation
                        // dialog, never deletes directly.
                        OutlinedButton.icon(
                          onPressed: () => _confirmDelete(batch),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFDC2626),
                            side: BorderSide(
                                color:
                                    const Color(0xFFDC2626).withOpacity(0.4)),
                          ),
                          icon: const Icon(Icons.delete_outline, size: 17),
                          label: const Text('Delete Batch'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${batch.containerType.isEmpty ? "—" : batch.containerType} · ${batch.location.isEmpty ? "—" : batch.location}',
                      style: TextStyle(color: Colors.grey.shade600),
                    ),
                    const SizedBox(height: 24),
                    const Text('Fermentation Trend',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text('pH and temperature over logged readings',
                        style: TextStyle(
                            fontSize: 13, color: Colors.grey.shade600)),
                    const SizedBox(height: 16),
                    StreamBuilder<List<SensorReading>>(
                      stream: _batchService.watchSensorReadings(widget.batchId),
                      builder: (context, snapshot) {
                        final readings = snapshot.data ?? [];

                        if (readings.isEmpty) {
                          return Container(
                            height: 260,
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.show_chart,
                                      size: 36, color: Colors.grey.shade400),
                                  const SizedBox(height: 10),
                                  Text('No readings logged yet',
                                      style: TextStyle(
                                          color: Colors.grey.shade600,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text('Tap "Log reading" to add the first one',
                                      style: TextStyle(
                                          color: Colors.grey.shade500,
                                          fontSize: 13)),
                                ],
                              ),
                            ),
                          );
                        }

                        final pHSpots = <FlSpot>[];
                        final tempSpots = <FlSpot>[];
                        for (var i = 0; i < readings.length; i++) {
                          pHSpots.add(FlSpot(i.toDouble(), readings[i].pH));
                          tempSpots.add(
                              FlSpot(i.toDouble(), readings[i].temperature));
                        }

                        return Container(
                          height: 300,
                          padding: const EdgeInsets.fromLTRB(16, 20, 24, 12),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: LineChart(
                            LineChartData(
                              gridData: const FlGridData(show: true),
                              titlesData: FlTitlesData(
                                leftTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                      showTitles: true, reservedSize: 34),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (value, meta) {
                                      final idx = value.toInt();
                                      if (idx < 0 || idx >= readings.length) {
                                        return const SizedBox.shrink();
                                      }
                                      final day = readings[idx]
                                          .timestamp
                                          .difference(batch.startDate)
                                          .inDays;
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          'Day ${day < 0 ? 0 : day}',
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                topTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                                rightTitles: const AxisTitles(
                                    sideTitles: SideTitles(showTitles: false)),
                              ),
                              borderData: FlBorderData(show: false),
                              lineBarsData: [
                                LineChartBarData(
                                  spots: pHSpots,
                                  isCurved: true,
                                  color: const Color(0xFF0EA5E9),
                                  barWidth: 3,
                                  dotData: const FlDotData(show: true),
                                ),
                                LineChartBarData(
                                  spots: tempSpots,
                                  isCurved: true,
                                  color: const Color(0xFFF97316),
                                  barWidth: 3,
                                  dotData: const FlDotData(show: true),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        _LegendDot(color: const Color(0xFF0EA5E9), label: 'pH'),
                        const SizedBox(width: 16),
                        _LegendDot(
                            color: const Color(0xFFF97316),
                            label: 'Temperature (°C)'),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade700)),
      ],
    );
  }
}
