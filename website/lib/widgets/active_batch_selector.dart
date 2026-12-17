import 'package:flutter/material.dart';

import '../models/batch.dart';
import '../services/batch_service.dart';

const Color _green = Color(0xFF16A34A);
const Color _textDark = Color(0xFF111827);
const Color _borderColor = Color(0xFFE5EEE5);

class ActiveBatchSelector extends StatefulWidget {
  final List<Batch> batches;

  const ActiveBatchSelector({
    super.key,
    required this.batches,
  });

  @override
  State<ActiveBatchSelector> createState() => _ActiveBatchSelectorState();
}

class _ActiveBatchSelectorState extends State<ActiveBatchSelector> {
  final BatchService _batchService = BatchService();

  String? _selectedBatchId;
  bool _isSaving = false;

  Future<void> _switchBatch(
    String? activeBatchId,
    String selectedBatchId,
  ) async {
    if (_isSaving || selectedBatchId == activeBatchId) return;

    final selectedBatch = widget.batches
        .where((batch) => batch.id == selectedBatchId)
        .firstOrNull;

    if (selectedBatch == null) return;

    final currentBatch =
        widget.batches.where((batch) => batch.id == activeBatchId).firstOrNull;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Switch Active Batch?'),
        content: Text(
          currentBatch == null
              ? 'Assign "${selectedBatch.batchName}" to the ESP32? '
                  'New sensor readings will be saved to this batch.'
              : 'Switch the ESP32 from "${currentBatch.batchName}" '
                  'to "${selectedBatch.batchName}"? '
                  'New sensor readings will be saved to the selected batch.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: _green,
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Confirm Switch'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isSaving = true);

    try {
      await _batchService.setActiveBatch(selectedBatchId);

      if (!mounted) return;

      setState(() => _selectedBatchId = selectedBatchId);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'ESP32 assigned to "${selectedBatch.batchName}".',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Could not switch batches. Check your Firebase connection.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _borderColor),
      ),
      child: StreamBuilder<String?>(
        stream: _batchService.watchActiveBatchId(),
        builder: (context, snapshot) {
          final activeBatchId = snapshot.data;

          final selectedBatchId = widget.batches.any(
            (batch) => batch.id == _selectedBatchId,
          )
              ? _selectedBatchId
              : widget.batches.any(
                  (batch) => batch.id == activeBatchId,
                )
                  ? activeBatchId
                  : widget.batches.isNotEmpty
                      ? widget.batches.first.id
                      : null;

          final activeBatch = widget.batches
              .where((batch) => batch.id == activeBatchId)
              .firstOrNull;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.sensors,
                    color: _green,
                    size: 19,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'ESP32 Active Batch',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: _textDark,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      snapshot.hasError
                          ? 'Connection error'
                          : activeBatch != null
                              ? activeBatch.batchName
                              : activeBatchId != null
                                  ? 'Unknown batch'
                                  : 'Not assigned',
                      textAlign: TextAlign.end,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: snapshot.hasError
                            ? Colors.red.shade700
                            : activeBatch != null
                                ? _green
                                : Colors.grey.shade600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (widget.batches.isEmpty)
                Text(
                  'Create a batch before assigning the ESP32.',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) {
                    final isNarrow = constraints.maxWidth < 420;

                    final dropdown = DropdownButtonFormField<String>(
                      key: ValueKey(selectedBatchId),
                      initialValue: selectedBatchId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Select batch',
                        border: OutlineInputBorder(),
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                      ),
                      items: widget.batches.map((batch) {
                        return DropdownMenuItem<String>(
                          value: batch.id,
                          child: Text(
                            '${batch.batchName} · ${batch.stage.label}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        );
                      }).toList(),
                      onChanged: _isSaving ||
                              snapshot.hasError ||
                              snapshot.connectionState ==
                                  ConnectionState.waiting
                          ? null
                          : (value) {
                              setState(() => _selectedBatchId = value);
                            },
                    );

                    final switchButton = FilledButton(
                      onPressed: _isSaving ||
                              snapshot.hasError ||
                              snapshot.connectionState ==
                                  ConnectionState.waiting ||
                              selectedBatchId == null ||
                              selectedBatchId == activeBatchId
                          ? null
                          : () => _switchBatch(
                                activeBatchId,
                                selectedBatchId,
                              ),
                      style: FilledButton.styleFrom(
                        backgroundColor: _green,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              activeBatchId == null ? 'Assign' : 'Switch Batch',
                              maxLines: 1,
                            ),
                    );

                    if (isNarrow) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          dropdown,
                          const SizedBox(height: 8),
                          switchButton,
                        ],
                      );
                    }

                    return Row(
                      children: [
                        Expanded(child: dropdown),
                        const SizedBox(width: 10),
                        switchButton,
                      ],
                    );
                  },
                ),
              const SizedBox(height: 6),
              Text(
                'Only new readings go to the selected batch.',
                style: TextStyle(
                  fontSize: 11,
                  color: Colors.grey.shade600,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
