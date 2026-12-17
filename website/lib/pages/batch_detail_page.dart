import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/batch.dart';
import '../models/brix_reading.dart';
import '../models/sensor_reading.dart';
import '../services/batch_service.dart';
import '../widgets/app_shell.dart';
import '../widgets/charts/trend_chart.dart';
import '../widgets/delete_batch_dialog.dart';
import '../widgets/reading_history_card.dart';

class BatchDetailPage extends StatefulWidget {
  final String batchId;

  const BatchDetailPage({super.key, required this.batchId});

  @override
  State<BatchDetailPage> createState() => _BatchDetailPageState();
}

class _BatchDetailPageState extends State<BatchDetailPage> {
  final _batchService = BatchService();

  static const int _chartReadingLimit = 200;
  static const int _maxImageBytes = 5 * 1024 * 1024;

  static const List<String> _containerOptions = [
    'Clay Jar',
    'Plastic Drum',
    'Glass Bottle',
    'Bamboo Container',
    'Other',
  ];

  static const List<String> _varietyOptions = [
    'Tall Green',
    'Makapuno',
    'Laguna Tall',
    'Red Dwarf',
    'Other',
  ];

  late Future<Batch?> _batchFuture;
  bool _isUploadingPhoto = false;

  @override
  void initState() {
    super.initState();
    _batchFuture = _batchService.getBatch(widget.batchId);
  }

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
    return (value) {
      final number = double.tryParse(value ?? '');

      if (number == null) return 'Enter a valid number';
      if (!number.isFinite || number < min || number > max) {
        return 'Must be between $min and $max';
      }

      return null;
    };
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _changePhoto() async {
    if (_isUploadingPhoto) return;

    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );

      if (picked == null) return;

      final Uint8List bytes = await picked.readAsBytes();

      if (bytes.length > _maxImageBytes) {
        _showMessage(
          'That image is larger than 5MB. Please choose a smaller one.',
        );
        return;
      }

      final name = picked.name.toLowerCase();
      String type = picked.mimeType ?? '';

      if (!type.startsWith('image/')) {
        type = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
      }

      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) throw const NotSignedInException();

      if (!mounted) return;
      setState(() => _isUploadingPhoto = true);

      final extension = type == 'image/png' ? 'png' : 'jpg';
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';

      final ref = FirebaseStorage.instance.ref('bottle_images/$uid/$fileName');

      await ref.putData(
        bytes,
        SettableMetadata(contentType: type),
      );

      final url = await ref.getDownloadURL();

      await _batchService.updateBottleImage(widget.batchId, url);

      if (!mounted) return;

      setState(() {
        _batchFuture = _batchService.getBatch(widget.batchId);
      });

      _showMessage('Photo saved');
    } on NotSignedInException catch (e) {
      _showMessage(e.message);
    } on BatchAccessException catch (e) {
      _showMessage(e.message);
    } on FirebaseException catch (e) {
      _showMessage(
        'Could not save photo (${e.code}): ${e.message ?? 'unknown error'}',
      );
    } catch (e) {
      _showMessage('Could not save photo: $e');
    } finally {
      if (mounted) {
        setState(() => _isUploadingPhoto = false);
      }
    }
  }

  Widget _photoCard(Batch batch) {
    final hasPhoto = batch.bottleImageUrl.isNotEmpty;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _SectionHeading(
            title: 'Bottle photo',
            subtitle: 'Optional batch documentation',
            icon: Icons.photo_camera_outlined,
          ),
          const SizedBox(height: 16),
          if (hasPhoto)
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.network(
                batch.bottleImageUrl,
                width: double.infinity,
                height: 180,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) => Container(
                  height: 100,
                  alignment: Alignment.center,
                  color: const Color(0xFFF3F4F6),
                  child: const Text('Could not load the photo'),
                ),
              ),
            )
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24),
              decoration: BoxDecoration(
                color: const Color(0xFFF8FAFC),
                border: Border.all(color: const Color(0xFFE5E7EB)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Column(
                children: [
                  Icon(
                    Icons.add_photo_alternate_outlined,
                    size: 32,
                    color: Color(0xFF9CA3AF),
                  ),
                  SizedBox(height: 8),
                  Text(
                    'No photo added yet',
                    style: TextStyle(color: Color(0xFF6B7280)),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _isUploadingPhoto ? null : _changePhoto,
            icon: _isUploadingPhoto
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(
                    hasPhoto ? Icons.swap_horiz : Icons.add_a_photo_outlined,
                    size: 17,
                  ),
            label: Text(
              _isUploadingPhoto
                  ? 'Uploading...'
                  : hasPhoto
                      ? 'Change photo'
                      : 'Add photo',
            ),
          ),
          const Text(
            'PNG or JPG · Maximum 5MB',
            style: TextStyle(fontSize: 11, color: Color(0xFF9CA3AF)),
          ),
        ],
      ),
    );
  }

  // ---------- Edit details (name, days, container, variety) ----------

  List<String> _optionsWithCurrent(List<String> options, String current) {
    if (current.isEmpty || options.contains(current)) return options;
    return [...options, current];
  }

  Widget _dialogLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Future<void> _editDetails(Batch batch) async {
    final nameController = TextEditingController(text: batch.batchName);
    final daysController = TextEditingController(
      text: batch.fermentationTimeDays.toString(),
    );
    final formKey = GlobalKey<FormState>();

    final containerOptions =
        _optionsWithCurrent(_containerOptions, batch.containerType);
    final varietyOptions =
        _optionsWithCurrent(_varietyOptions, batch.coconutVariety);

    var container = batch.containerType.isEmpty ? 'Other' : batch.containerType;
    var variety = batch.coconutVariety.isEmpty ? 'Other' : batch.coconutVariety;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var saving = false;
        String? error;

        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Edit batch details'),
            content: SizedBox(
              width: 420,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _dialogLabel('Batch Name *'),
                      TextFormField(
                        controller: nameController,
                        enabled: !saving,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Required';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _dialogLabel('Fermentation Time (days) *'),
                      TextFormField(
                        controller: daysController,
                        enabled: !saving,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) {
                          final number = int.tryParse((value ?? '').trim());
                          if (number == null) {
                            return 'Enter a whole number of days';
                          }
                          if (number < 0) return 'Must be 0 or more';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      _dialogLabel('Container Type *'),
                      DropdownButtonFormField<String>(
                        value: container,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: containerOptions.map((option) {
                          return DropdownMenuItem<String>(
                            value: option,
                            child: Text(
                              option,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: saving
                            ? null
                            : (value) {
                                if (value == null) return;
                                setDialogState(() => container = value);
                              },
                      ),
                      const SizedBox(height: 14),
                      _dialogLabel('Coconut Variety *'),
                      DropdownButtonFormField<String>(
                        value: variety,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        items: varietyOptions.map((option) {
                          return DropdownMenuItem<String>(
                            value: option,
                            child: Text(
                              option,
                              overflow: TextOverflow.ellipsis,
                            ),
                          );
                        }).toList(),
                        onChanged: saving
                            ? null
                            : (value) {
                                if (value == null) return;
                                setDialogState(() => variety = value);
                              },
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'The tuba category, start date and ESP32 device '
                        'cannot be changed here. Use the Description and '
                        'Bottle photo cards to edit notes and the photo.',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          error!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                ),
                onPressed: saving
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;

                        setDialogState(() {
                          saving = true;
                          error = null;
                        });

                        try {
                          // Re-read so a description edited a moment ago
                          // is not overwritten with an older copy.
                          final fresh =
                              await _batchService.getBatch(widget.batchId);

                          await _batchService.updateBatchDetails(
                            widget.batchId,
                            batchName: nameController.text,
                            fermentationTimeDays:
                                int.parse(daysController.text.trim()),
                            containerType: container,
                            coconutVariety: variety,
                            notes: fresh?.notes ?? batch.notes,
                          );

                          if (ctx.mounted) Navigator.pop(ctx, true);
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() {
                              saving = false;
                              error = 'Could not save: $e';
                            });
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        );
      },
    );

    nameController.dispose();
    daysController.dispose();

    if (saved == true && mounted) {
      setState(() {
        _batchFuture = _batchService.getBatch(widget.batchId);
      });
      _showMessage('Batch details saved');
    }
  }

  // ---------- Description (the batch's existing 'notes' field) ----------

  Future<void> _editDescription(String current) async {
    final controller = TextEditingController(text: current);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        var saving = false;
        String? error;

        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Edit description'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    enabled: !saving,
                    maxLines: 6,
                    maxLength: 1000,
                    decoration: const InputDecoration(
                      hintText:
                          'Describe this batch (smell, taste, fizz, harvest time...)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: const TextStyle(
                        color: Color(0xFFDC2626),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF16A34A),
                ),
                onPressed: saving
                    ? null
                    : () async {
                        setDialogState(() {
                          saving = true;
                          error = null;
                        });

                        try {
                          await _batchService.updateBatchNotes(
                            widget.batchId,
                            controller.text,
                          );

                          if (ctx.mounted) Navigator.pop(ctx);
                          _showMessage('Description saved');
                        } catch (e) {
                          if (ctx.mounted) {
                            setDialogState(() {
                              saving = false;
                              error = 'Could not save: $e';
                            });
                          }
                        }
                      },
                child: saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save'),
              ),
            ],
          ),
        );
      },
    );

    controller.dispose();
  }

  Widget _descriptionCard() {
    return StreamBuilder<String>(
      stream: _batchService.watchBatchNotes(widget.batchId),
      builder: (context, snapshot) {
        final text = snapshot.data ?? '';
        final hasText = text.trim().isNotEmpty;

        return _Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Expanded(
                    child: _SectionHeading(
                      title: 'Description',
                      subtitle: 'Notes about this batch',
                      icon: Icons.notes_outlined,
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed:
                        snapshot.hasData ? () => _editDescription(text) : null,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Edit description'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (snapshot.hasError)
                const Text(
                  'Could not load the description.',
                  style: TextStyle(fontSize: 13, color: Color(0xFFDC2626)),
                )
              else if (!snapshot.hasData)
                const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Text(
                  hasText ? text : 'No description added yet.',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: hasText
                        ? const Color(0xFF374151)
                        : const Color(0xFF9CA3AF),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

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
      const SnackBar(
        content: Text('Fermentation batch deleted successfully.'),
      ),
    );
  }

  Future<void> _showAddReadingDialog() async {
    final brixController = TextEditingController();
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        var saving = false;
        String? error;

        return StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('Log a Brix reading'),
            content: SizedBox(
              width: 360,
              child: Form(
                key: formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enter the value measured with your handheld '
                        'refractometer. Brix is recorded manually.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF6B7280),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: brixController,
                        decoration: const InputDecoration(
                          labelText: 'Brix reading (°Bx)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.science_outlined),
                        ),
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        validator: _rangeValidator(0, 32),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: notesController,
                        decoration: const InputDecoration(
                          labelText: 'Notes (optional)',
                          border: OutlineInputBorder(),
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                        maxLines: 2,
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          error!,
                          style: const TextStyle(
                            color: Color(0xFFDC2626),
                            fontSize: 12,
                          ),
                        ),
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
                          await _batchService.addBrixReading(
                            batchId: widget.batchId,
                            brix: double.parse(brixController.text),
                            notes: notesController.text,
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
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Save reading'),
              ),
            ],
          ),
        );
      },
    );

    brixController.dispose();
    notesController.dispose();
  }

  Widget _buildSensorCharts() {
    return StreamBuilder<List<SensorReading>>(
      stream: _batchService.watchSensorReadings(
        widget.batchId,
        limit: _chartReadingLimit,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _EmptyPanel(
            icon: Icons.error_outline,
            title: 'Could not load sensor readings',
            message: 'Check the connection and try again.',
          );
        }

        if (!snapshot.hasData) {
          return const _LoadingPanel();
        }

        final readings = snapshot.data!;

        if (readings.isEmpty) {
          return const _EmptyPanel(
            icon: Icons.sensors_outlined,
            title: 'No sensor readings yet',
            message: 'Temperature and pH will appear here when the ESP32 '
                'sends data to this batch.',
          );
        }

        final temperatureSpots = <FlSpot>[];
        final pHSpots = <FlSpot>[];

        // Real timestamp (epoch milliseconds) as the X value.
        for (var i = 0; i < readings.length; i++) {
          final x = readings[i].timestamp.millisecondsSinceEpoch.toDouble();

          temperatureSpots.add(
            FlSpot(x, readings[i].temperature),
          );
          pHSpots.add(
            FlSpot(x, readings[i].pH),
          );
        }

        final timeFormat = DateFormat('MMM d, h:mm a');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Last ${readings.length} readings · '
              '${timeFormat.format(readings.first.timestamp)} – '
              '${timeFormat.format(readings.last.timestamp)}',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 680;

                final temperatureCard = _TrendCard(
                  title: 'Temperature',
                  subtitle: 'Degrees Celsius (°C)',
                  icon: Icons.thermostat_outlined,
                  child: TrendChart(
                    data: temperatureSpots,
                    lineColor: const Color(0xFFF97316),
                  ),
                );

                final pHCard = _TrendCard(
                  title: 'pH level',
                  subtitle: 'Acidity / alkalinity',
                  icon: Icons.water_drop_outlined,
                  child: TrendChart(
                    data: pHSpots,
                    lineColor: const Color(0xFF0D9488),
                    decimalPlaces: 2,
                  ),
                );

                if (compact) {
                  return Column(
                    children: [
                      SizedBox(height: 250, child: temperatureCard),
                      const SizedBox(height: 14),
                      SizedBox(height: 250, child: pHCard),
                    ],
                  );
                }

                return SizedBox(
                  height: 270,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: temperatureCard),
                      const SizedBox(width: 16),
                      Expanded(child: pHCard),
                    ],
                  ),
                );
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildBrixChart() {
    return StreamBuilder<List<BrixReading>>(
      stream: _batchService.watchBrixReadings(
        widget.batchId,
        limit: _chartReadingLimit,
      ),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _EmptyPanel(
            icon: Icons.error_outline,
            title: 'Could not load Brix readings',
            message: 'Check the connection and try again.',
          );
        }

        if (!snapshot.hasData) {
          return const _LoadingPanel();
        }

        final readings = snapshot.data!;

        if (readings.isEmpty) {
          return const _EmptyPanel(
            icon: Icons.science_outlined,
            title: 'No Brix readings recorded',
            message: 'Use Log Brix to enter a measurement from your '
                'handheld refractometer. Saved readings will appear here.',
          );
        }

        final spots = <FlSpot>[];

        for (var i = 0; i < readings.length; i++) {
          spots.add(
            FlSpot(
              readings[i].timestamp.millisecondsSinceEpoch.toDouble(),
              readings[i].brix,
            ),
          );
        }

        final timeFormat = DateFormat('MMM d, h:mm a');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${readings.length} manual readings · '
              '${timeFormat.format(readings.first.timestamp)} – '
              '${timeFormat.format(readings.last.timestamp)}',
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF6B7280),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 270,
              child: _TrendCard(
                title: 'Brix',
                subtitle: 'Manual refractometer readings (°Bx)',
                icon: Icons.science_outlined,
                child: TrendChart(
                  data: spots,
                  lineColor: const Color(0xFF7C3AED),
                  decimalPlaces: 2,
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Brix is measured manually and is not transmitted by the ESP32.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF6B7280),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/batches',
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddReadingDialog,
        backgroundColor: const Color(0xFF0D9488),
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Log Brix'),
      ),
      child: FutureBuilder<Batch?>(
        future: _batchFuture,
        builder: (context, batchSnapshot) {
          if (batchSnapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          if (batchSnapshot.hasError) {
            return const Center(
              child: Text('Could not load this batch. Please try again.'),
            );
          }

          final batch = batchSnapshot.data;

          if (batch == null) {
            return const Center(child: Text('Batch not found'));
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding =
                  constraints.maxWidth < 600 ? 16.0 : 28.0;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  24,
                  horizontalPadding,
                  100,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1180),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 16,
                          runSpacing: 12,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 700),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 12,
                                    runSpacing: 8,
                                    children: [
                                      Text(
                                        batch.batchName,
                                        style: const TextStyle(
                                          fontSize: 27,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF111827),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _stageColor(batch.stage)
                                              .withOpacity(0.12),
                                          borderRadius:
                                              BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          batch.stage.label,
                                          style: TextStyle(
                                            color: _stageColor(batch.stage),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    '${batch.containerType.isEmpty ? 'Container not specified' : batch.containerType}'
                                    ' · '
                                    '${batch.location.isEmpty ? 'Location not specified' : batch.location}',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF6B7280),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Wrap(
                              spacing: 10,
                              runSpacing: 8,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _editDetails(batch),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('Edit details'),
                                ),
                                OutlinedButton.icon(
                                  onPressed: () => _confirmDelete(batch),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: const Color(0xFFDC2626),
                                    side: const BorderSide(
                                      color: Color(0xFFFECACA),
                                    ),
                                  ),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  label: const Text('Delete batch'),
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        _descriptionCard(),
                        const SizedBox(height: 24),
                        LayoutBuilder(
                          builder: (context, photoConstraints) {
                            if (photoConstraints.maxWidth < 760) {
                              return _photoCard(batch);
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: _Panel(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const _SectionHeading(
                                          title: 'Fermentation trends',
                                          subtitle:
                                              'Live sensor history for this batch',
                                          icon: Icons.show_chart,
                                        ),
                                        const SizedBox(height: 16),
                                        _buildSensorCharts(),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 20),
                                Expanded(
                                  flex: 2,
                                  child: _photoCard(batch),
                                ),
                              ],
                            );
                          },
                        ),
                        if (constraints.maxWidth < 760) ...[
                          const SizedBox(height: 24),
                          _Panel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const _SectionHeading(
                                  title: 'Fermentation trends',
                                  subtitle:
                                      'Live sensor history for this batch',
                                  icon: Icons.show_chart,
                                ),
                                const SizedBox(height: 16),
                                _buildSensorCharts(),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        _Panel(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const _SectionHeading(
                                title: 'Brix history',
                                subtitle:
                                    'Sugar-content readings recorded manually',
                                icon: Icons.science_outlined,
                              ),
                              const SizedBox(height: 16),
                              _buildBrixChart(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        ReadingHistoryCard(batchId: widget.batchId),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;

  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF0F1F3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.025),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;

  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: const Color(0xFF0D9488),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF111827),
                ),
              ),
              const SizedBox(height: 3),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFF6B7280),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TrendCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  const _TrendCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      height: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFCFCFD),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0F1F3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: const Color(0xFF6B7280)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF111827),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              fontSize: 11,
              color: Color(0xFF6B7280),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _EmptyPanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;

  const _EmptyPanel({
    required this.icon,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 150),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0F1F3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 32, color: const Color(0xFF9CA3AF)),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: Color(0xFF374151),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              color: Color(0xFF6B7280),
            ),
          ),
        ],
      ),
    );
  }
}

class _LoadingPanel extends StatelessWidget {
  const _LoadingPanel();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      height: 150,
      child: Center(child: CircularProgressIndicator()),
    );
  }
}
