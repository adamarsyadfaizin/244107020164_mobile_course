import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failures.dart';
import '../providers/notes_providers.dart';

/// Dialog tambah catatan. Validasi tetap di use case [AddNote]; dialog hanya
/// menampilkan [ValidationFailure] di bawah field judul dan tetap terbuka.
class AddNoteDialog extends ConsumerStatefulWidget {
  const AddNoteDialog({super.key});

  @override
  ConsumerState<AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends ConsumerState<AddNoteDialog> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  String? _titleError;
  String? _saveError;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Catatan baru'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('note-title-field'),
          controller: _titleController,
          autofocus: true,
          decoration: InputDecoration(
            labelText: 'Judul',
            errorText: _titleError,
          ),
          onChanged: (_) => _clearErrors(),
        ),
        TextField(
          key: const Key('note-body-field'),
          controller: _bodyController,
          decoration: const InputDecoration(labelText: 'Isi'),
        ),
        if (_saveError != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _saveError!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        key: const Key('save-note-button'),
        onPressed: _saving ? null : _save,
        child: const Text('Simpan'),
      ),
    ],
  );

  void _clearErrors() {
    if (_titleError == null && _saveError == null) return;
    setState(() {
      _titleError = null;
      _saveError = null;
    });
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _titleError = null;
      _saveError = null;
    });
    final failure = await ref
        .read(notesProvider.notifier)
        .add(title: _titleController.text, body: _bodyController.text);
    if (!mounted) return;
    if (failure == null) {
      Navigator.pop(context);
      return;
    }
    setState(() {
      _saving = false;
      if (failure is ValidationFailure) {
        _titleError = failure.message;
      } else {
        _saveError = failure.message;
      }
    });
  }
}
