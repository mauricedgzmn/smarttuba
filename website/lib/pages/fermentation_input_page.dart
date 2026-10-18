import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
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
  final _formKey = GlobalKey<FormState>();
  final _batchService = BatchService();

  final _batchNameController = TextEditingController();
  final _sensorIdController = TextEditingController(text: 'ESP32-004');
  final _temperatureController = TextEditingController();
  final _pHController = TextEditingController();
  final _sugarController = TextEditingController();
  final _fermentationTimeController = TextEditingController();
  final _locationController = TextEditingController();
  final _notesController = TextEditingController();

  DateTime _startDate = DateTime.now();
  String _containerType = 'Clay Jar';
  String _coconutVariety = 'Tall Green';
  bool _isSaving = false;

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

  Future<void> _saveBatch() async {
    if (_isSaving) return; // prevent duplicate submissions
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    // The id is a placeholder; BatchService replaces it with the
    // Firestore-generated document ID.
    final draft = Batch(
      id: '',
      batchName: _batchNameController.text.trim(),
      startDate: _startDate,
      sensorId: _sensorIdController.text.trim(),
      containerType: _containerType,
      coconutVariety: _coconutVariety,
      location: _locationController.text.trim(),
      notes: _notesController.text.trim(),
      stage: FermentationStage.fresh,
      temperature: double.tryParse(_temperatureController.text) ?? 0,
      pH: double.tryParse(_pHController.text) ?? 0,
      sugarBrix: double.tryParse(_sugarController.text) ?? 0,
      fermentationTimeDays: int.tryParse(_fermentationTimeController.text) ?? 0,
    );

    try {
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
          'Could not save batch (${e.code}): ${e.message ?? 'unknown error'}');
    } catch (e) {
      _showError('Could not save batch: $e');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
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
                horizontalPadding, 24, horizontalPadding, 40),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('New Fermentation Batch',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF111827))),
                  const SizedBox(height: 4),
                  Text(
                    'Fill in the batch details to start monitoring fermentation with IoT sensors and AI.',
                    style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  _SectionCard(
                    title: 'Batch Information',
                    icon: Icons.science_outlined,
                    children: [
                      _field(_batchNameController, 'Batch Name',
                          hint: 'e.g. Laguna Sweet Tuba #8',
                          requiredField: true),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Start Date *',
                                    style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 6),
                                InkWell(
                                  onTap: _pickStartDate,
                                  child: InputDecorator(
                                    decoration: const InputDecoration(
                                      border: OutlineInputBorder(),
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                          horizontal: 12, vertical: 12),
                                      suffixIcon: Icon(
                                          Icons.calendar_today_outlined,
                                          size: 16),
                                    ),
                                    child: Text(DateFormat('MM/dd/yyyy')
                                        .format(_startDate)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _field(_sensorIdController, 'Sensor ID',
                                sub: 'ESP32 device identifier'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _SectionCard(
                    title: 'Initial Sensor Readings',
                    icon: Icons.sensors,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                                _temperatureController, 'Temperature (°C) *',
                                isNumber: true,
                                requiredField: true,
                                sub: 'Optimal: 24–30°C'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(_pHController, 'pH Level *',
                                isNumber: true,
                                requiredField: true,
                                sub: 'Optimal: 4.0–4.5'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _field(
                                _sugarController, 'Sugar Content (°Bx) *',
                                isNumber: true,
                                requiredField: true,
                                sub: 'Initial Brix reading'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _field(_fermentationTimeController,
                                'Fermentation Time (days) *',
                                isNumber: true, requiredField: true),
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
                        children: [
                          Expanded(
                            child: _dropdown(
                                'Container Type *',
                                _containerType,
                                _containerOptions,
                                (v) => setState(() => _containerType = v!)),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _dropdown(
                                'Coconut Variety *',
                                _coconutVariety,
                                _varietyOptions,
                                (v) => setState(() => _coconutVariety = v!)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _field(_locationController, 'Location',
                          hint: 'San Pablo, Laguna'),
                      const SizedBox(height: 14),
                      const Text('Notes',
                          style: TextStyle(
                              fontSize: 12.5, fontWeight: FontWeight.w600)),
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
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            const Icon(Icons.upload_outlined,
                                color: Color(0xFF16A34A), size: 28),
                            const SizedBox(height: 8),
                            Text('Click to upload bottle image',
                                style: TextStyle(
                                    color: Colors.grey.shade700, fontSize: 13)),
                            const SizedBox(height: 2),
                            Text('PNG, JPG up to 5MB',
                                style: TextStyle(
                                    color: Colors.grey.shade500, fontSize: 11)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF16A34A).withOpacity(0.06),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.qr_code_2,
                            color: Color(0xFF16A34A), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'A unique QR code will be generated for this batch after saving, enabling quick mobile scanning and barcode tracking.',
                            style: TextStyle(
                                color: Colors.grey.shade700, fontSize: 12.5),
                          ),
                        ),
                      ],
                    ),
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
                                      strokeWidth: 2, color: Colors.white),
                                )
                              : const Text('Save Batch & Start Monitoring'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () => context.go('/dashboard'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              vertical: 15, horizontal: 22),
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

  Widget _field(TextEditingController controller, String label,
      {String? hint,
      String? sub,
      bool isNumber = false,
      bool requiredField = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: isNumber
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(
            hintText: hint,
            border: const OutlineInputBorder(),
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          validator: requiredField
              ? (value) {
                  if (value == null || value.isEmpty) return 'Required';
                  if (isNumber && double.tryParse(value) == null) {
                    return 'Enter a number';
                  }
                  return null;
                }
              : null,
        ),
        if (sub != null) ...[
          const SizedBox(height: 4),
          Text(sub,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
        ],
      ],
    );
  }

  Widget _dropdown(String label, String value, List<String> options,
      ValueChanged<String?> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        DropdownButtonFormField<String>(
          initialValue: value,
          decoration: const InputDecoration(
            border: OutlineInputBorder(),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          ),
          items: options
              .map((o) => DropdownMenuItem(value: o, child: Text(o)))
              .toList(),
          onChanged: onChanged,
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
                child: Icon(icon, size: 16, color: const Color(0xFF16A34A)),
              ),
              const SizedBox(width: 10),
              Text(title,
                  style: const TextStyle(
                      fontSize: 14.5, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}
