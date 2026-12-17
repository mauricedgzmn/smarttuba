import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../models/batch.dart';
import '../services/batch_service.dart';
import '../widgets/app_shell.dart';

class FermentationInputPage extends StatefulWidget {
  const FermentationInputPage({super.key});

  @override
  State<FermentationInputPage> createState() => _FermentationInputPageState();
}

class _FermentationInputPageState extends State<FermentationInputPage> {
  /// The one ESP32 used by SmartTuba (same ID as the backend and BatchService).
  static const String _deviceId = 'smarttuba-esp32-01';

  final _formKey = GlobalKey<FormState>();
  final _batchService = BatchService();

  final _batchNameController = TextEditingController();
  final _sensorIdController = TextEditingController(text: _deviceId);
  final _sugarController = TextEditingController();
  final _fermentationTimeController = TextEditingController();
  final _notesController = TextEditingController();

  DateTime _startDate = DateTime.now();
  String _containerType = 'Clay Jar';
  String _coconutVariety = 'Tall Green';
  FermentationStage _stage = FermentationStage.fresh;
  bool _isSaving = false;

  Uint8List? _bottleBytes;
  String _bottleContentType = 'image/jpeg';

  static const int _maxImageBytes = 5 * 1024 * 1024;

  final _containerOptions = const [
    'Clay Jar',
    'Plastic Drum',
    'Glass Bottle',
    'Bamboo Container',
    'Other',
  ];

  final _varietyOptions = const [
    'Tall Green',
    'Makapuno',
    'Laguna Tall',
    'Red Dwarf',
    'Other',
  ];

  final _stageOptions = const [
    FermentationStage.fresh,
    FermentationStage.bahal,
    FermentationStage.bahalina,
  ];

  @override
  void dispose() {
    _batchNameController.dispose();
    _sensorIdController.dispose();
    _sugarController.dispose();
    _fermentationTimeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );

    if (picked != null) {
      setState(() => _startDate = picked);
    }
  }

  Future<void> _pickBottleImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        imageQuality: 85,
      );

      if (picked == null) return;

      final bytes = await picked.readAsBytes();

      if (bytes.length > _maxImageBytes) {
        _showError(
          'That image is larger than 5MB. Please choose a smaller one.',
        );
        return;
      }

      final name = picked.name.toLowerCase();
      String type = picked.mimeType ?? '';

      if (!type.startsWith('image/')) {
        type = name.endsWith('.png') ? 'image/png' : 'image/jpeg';
      }

      if (!mounted) return;

      setState(() {
        _bottleBytes = bytes;
        _bottleContentType = type;
      });
    } catch (e) {
      _showError('Could not open the image: $e');
    }
  }

  void _removeBottleImage() {
    setState(() => _bottleBytes = null);
  }

  Future<String> _uploadBottleImage() async {
    final bytes = _bottleBytes;
    if (bytes == null) return '';

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) throw const NotSignedInException();

    final extension = _bottleContentType == 'image/png' ? 'png' : 'jpg';

    final fileName = '${DateTime.now().millisecondsSinceEpoch}.$extension';

    final ref = FirebaseStorage.instance.ref('bottle_images/$uid/$fileName');

    await ref.putData(
      bytes,
      SettableMetadata(contentType: _bottleContentType),
    );

    return ref.getDownloadURL();
  }

  Future<void> _saveBatch() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    try {
      final imageUrl = await _uploadBottleImage();

      final draft = Batch(
        id: '',
        batchName: _batchNameController.text.trim(),
        startDate: _startDate,
        sensorId: _sensorIdController.text.trim(),
        containerType: _containerType,
        coconutVariety: _coconutVariety,
        location: '',
        notes: _notesController.text.trim(),
        bottleImageUrl: imageUrl,
        stage: _stage,
        temperature: 0,
        pH: 0,
        sugarBrix: double.tryParse(_sugarController.text) ?? 0,
        fermentationTimeDays:
            int.tryParse(_fermentationTimeController.text) ?? 0,
      );

      await _batchService.createBatch(draft);

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Batch saved')),
      );

      context.go('/dashboard');
    } on NotSignedInException catch (e) {
      _showError(e.message);
    } on FirebaseException catch (e) {
      _showError(
        'Could not save batch (${e.code}): '
        '${e.message ?? 'unknown error'}',
      );
    } catch (e) {
      _showError('Could not save batch: $e');
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  void _showError(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Widget _bottleImagePicker() {
    final bytes = _bottleBytes;

    if (bytes == null) {
      return InkWell(
        onTap: _isSaving ? null : _pickBottleImage,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 28),
          decoration: BoxDecoration(
            border: Border.all(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            children: [
              const Icon(
                Icons.upload_outlined,
                color: Color(0xFF16A34A),
                size: 28,
              ),
              const SizedBox(height: 8),
              Text(
                'Click to upload bottle image',
                style: TextStyle(
                  color: Colors.grey.shade700,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'PNG, JPG up to 5MB',
                style: TextStyle(
                  color: Colors.grey.shade500,
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.memory(
            bytes,
            width: double.infinity,
            height: 240,
            fit: BoxFit.cover,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: _isSaving ? null : _pickBottleImage,
              icon: const Icon(Icons.swap_horiz, size: 16),
              label: const Text('Change photo'),
            ),
            const SizedBox(width: 10),
            TextButton.icon(
              onPressed: _isSaving ? null : _removeBottleImage,
              icon: const Icon(Icons.delete_outline, size: 16),
              label: const Text('Remove'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      currentRoute: '/fermentation-input',
      child: LayoutBuilder(
        builder: (context, constraints) {
          const maxContentWidth = 700.0;

          final horizontalPadding = constraints.maxWidth > maxContentWidth + 56
              ? (constraints.maxWidth - maxContentWidth) / 2
              : 28.0;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              24,
              horizontalPadding,
              40,
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'New Fermentation Batch',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF111827),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Fill in the batch details to start monitoring '
                    'fermentation with IoT sensors and AI.',
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 24),
                  _SectionCard(
                    title: 'Batch Information',
                    icon: Icons.science_outlined,
                    children: [
                      _field(
                        _batchNameController,
                        'Batch Name',
                        hint: 'e.g. Laguna Sweet Tuba #8',
                        requiredField: true,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Start Date *',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                InkWell(
                                  onTap: _pickStartDate,
                                  child: InputDecorator(
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 12,
                                      ),
                                      suffixIcon: Icon(
                                        Icons.calendar_today_outlined,
                                        size: 16,
                                      ),
                                    ),
                                    child: Text(
                                      DateFormat('MM/dd/yyyy')
                                          .format(_startDate),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(
                              _sensorIdController,
                              'ESP32 Device',
                              sub: 'Fixed device. New readings are saved '
                                  'to this batch automatically.',
                              readOnly: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Manual Readings',
                    icon: Icons.sensors,
                    children: [
                      Text(
                        'Temperature and pH are recorded automatically '
                        'by the ESP32 sensors.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                              _sugarController,
                              'Sugar Content (°Bx) *',
                              isNumber: true,
                              requiredField: true,
                              sub: 'Initial Brix reading',
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(
                              _fermentationTimeController,
                              'Fermentation Time (days) *',
                              isNumber: true,
                              requiredField: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Batch Details',
                    icon: Icons.inventory_2_outlined,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _dropdown(
                              'Container Type *',
                              _containerType,
                              _containerOptions,
                              (v) => setState(() => _containerType = v!),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _dropdown(
                              'Coconut Variety *',
                              _coconutVariety,
                              _varietyOptions,
                              (v) => setState(() => _coconutVariety = v!),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _stageDropdown(),
                      const SizedBox(height: 14),
                      const Text(
                        'Notes',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _notesController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          hintText:
                              'Additional observations about this batch...',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Bottle Image (Optional)',
                    icon: Icons.image_outlined,
                    children: [_bottleImagePicker()],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          onPressed: _isSaving ? null : _saveBatch,
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFF16A34A),
                            padding: const EdgeInsets.symmetric(vertical: 15),
                          ),
                          child: _isSaving
                              ? const SizedBox(
                                  height: 18,
                                  width: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Save Batch & Start Monitoring'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed:
                            _isSaving ? null : () => context.go('/dashboard'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            vertical: 15,
                            horizontal: 22,
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _stageDropdown() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Tuba Category *',
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<FermentationStage>(
          value: _stage,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          items: _stageOptions.map((stage) {
            return DropdownMenuItem<FermentationStage>(
              value: stage,
              child: Text(stage.label),
            );
          }).toList(),
          onChanged: _isSaving
              ? null
              : (value) {
                  if (value == null) return;
                  setState(() => _stage = value);
                },
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    String? sub,
    bool isNumber = false,
    bool requiredField = false,
    bool readOnly = false,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          readOnly: readOnly,
          keyboardType: isNumber
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          style: readOnly ? TextStyle(color: Colors.grey.shade700) : null,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
            isDense: true,
            filled: readOnly,
            fillColor: readOnly ? Colors.grey.shade100 : null,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          validator: requiredField
              ? (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Required';
                  }

                  if (isNumber) {
                    final number = double.tryParse(value);
                    if (number == null) return 'Enter a number';

                    if (label.startsWith('Sugar') &&
                        (number < 0 || number > 32)) {
                      return 'Enter a value from 0 to 32';
                    }

                    if (label.startsWith('Fermentation') &&
                        (number < 0 || number != number.roundToDouble())) {
                      return 'Enter a whole number of days';
                    }
                  }

                  return null;
                }
              : null,
        ),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(
            sub,
            style: TextStyle(
              fontSize: 11,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ],
    );
  }

  Widget _dropdown(
    String label,
    String value,
    List<String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          value: value,
          isExpanded: true,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
          items: options.map((option) {
            return DropdownMenuItem<String>(
              value: option,
              child: Text(
                option,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: _isSaving ? null : onChanged,
        ),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final List<Widget> children;

  const _SectionCard({
    required this.title,
    required this.icon,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  icon,
                  size: 16,
                  color: const Color(0xFF16A34A),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}
