import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/notes_providers.dart';

/// Kolom cari judul. Teks awalnya diambil dari [notesQueryProvider] agar
/// kolom dan daftar tidak pernah berbeda saat halaman dibangun ulang.
class NoteSearchField extends ConsumerStatefulWidget {
  const NoteSearchField({super.key});

  @override
  ConsumerState<NoteSearchField> createState() => _NoteSearchFieldState();
}

class _NoteSearchFieldState extends ConsumerState<NoteSearchField> {
  late final _controller = TextEditingController(
    text: ref.read(notesQueryProvider),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: TextField(
      controller: _controller,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.search),
        hintText: 'Cari judul catatan',
        border: OutlineInputBorder(),
      ),
      onChanged: ref.read(notesQueryProvider.notifier).set,
    ),
  );
}
