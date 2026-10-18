import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../models/batch.dart';
import '../services/batch_service.dart';

/// Shows the confirmation dialog. Returns true only if the batch was
/// actually deleted; false if the user cancelled or deletion failed.
Future<bool> showDeleteBatchDialog({
  required BuildContext context,
  required Batch batch,
  required BatchService service,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => _DeleteBatchDialog(batch: batch, service: service),
  );
  return result ?? false;
}

class _DeleteBatchDialog extends StatefulWidget {
  final Batch batch;
  final BatchService service;

  const _DeleteBatchDialog({required this.batch, required this.service});

  @override
  State<_DeleteBatchDialog> createState() => _DeleteBatchDialogState();
}

class _DeleteBatchDialogState extends State<_DeleteBatchDialog> {
  static const _red = Color(0xFFDC2626);

  bool _deleting = false;
  String? _error;

  Future<void> _confirm() async {
    if (_deleting) return; // ignore rapid double clicks
    setState(() {
      _deleting = true;
      _error = null;
    });

    try {
      await widget.service.deleteBatch(widget.batch.id);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e, st) {
      debugPrint('deleteBatch failed for ${widget.batch.id}: $e\n$st');
      if (!mounted) return;
      setState(() {
        _deleting = false;
        _error = 'Unable to delete the fermentation batch. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // While deleting, block Escape / outside-tap dismissal.
    return PopScope(
      canPop: !_deleting,
      child: AlertDialog(
        title: const Text('Delete Fermentation Batch?'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '"${widget.batch.batchName}"',
                style:
                    const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                'Are you sure you want to delete this batch? All recorded '
                'sensor and Brix readings associated with this batch will '
                'also be deleted. This action cannot be undone.',
                style: TextStyle(
                    fontSize: 13, height: 1.4, color: Colors.grey.shade700),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!,
                    style: const TextStyle(color: _red, fontSize: 12.5)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed:
                _deleting ? null : () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _red),
            onPressed: _deleting ? null : _confirm,
            child: _deleting
                ? const Row(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    ),
                    SizedBox(width: 8),
                    Text('Deleting...'),
                  ])
                : const Text('Delete Batch'),
          ),
        ],
      ),
    );
  }
}
