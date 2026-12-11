import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../domain/entities/note.dart';
import '../providers/notes_providers.dart';
import '../widgets/add_note_dialog.dart';
import '../widgets/note_search_field.dart';
import '../widgets/note_tile.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  @override
  // Halaman ini tidak me-watch provider apa pun: perubahan jumlah dirty
  // hanya me-rebuild _DirtyChip, bukan seluruh Scaffold.
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Notes'),
        actions: [const _DirtyChip(), const _SyncButton()],
      ),
      body: const Column(
        children: [
          NoteSearchField(),
          Expanded(child: _NotesBody()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        key: const Key('add-note-button'),
        tooltip: 'Tambah catatan',
        onPressed: () => _showAddDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showAddDialog(BuildContext context) =>
      showDialog<void>(context: context, builder: (_) => const AddNoteDialog());
}

class _SyncButton extends ConsumerWidget {
  const _SyncButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncing = ref.watch(notesSyncingProvider);
    return IconButton(
      key: const Key('sync-button'),
      tooltip: syncing ? 'Menyinkronkan…' : 'Sinkronkan',
      // Nonaktif selama berjalan: mencegah ketukan ganda memicu dua upload.
      onPressed: syncing
          ? null
          : () => _synchronize(context, ref, ref.read(forceOfflineProvider)),
      icon: syncing
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.sync),
    );
  }

  Future<void> _synchronize(
    BuildContext context,
    WidgetRef ref,
    bool forceOffline,
  ) async {
    if (forceOffline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Mode offline aktif. Sinkronisasi ditunda.'),
        ),
      );
      return;
    }
    int count;
    try {
      count = await ref.read(notesSyncProvider.notifier).synchronize();
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failureMessage(error))));
      return;
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$count catatan berhasil disinkronkan.')),
    );
  }
}

class _DirtyChip extends ConsumerWidget {
  const _DirtyChip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dirtyCount = ref.watch(notesSyncProvider).value ?? 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Chip(label: Text('$dirtyCount dirty')),
    );
  }
}

class _NotesBody extends ConsumerWidget {
  const _NotesBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(visibleNotesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stack) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(failureMessage(error)),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => ref.invalidate(notesProvider),
                  child: const Text('Coba lagi'),
                ),
              ],
            ),
          ),
          data: (view) {
            if (view.total == 0) {
              return const Center(child: Text('Belum ada catatan.'));
            }
            if (view.notes.isEmpty) {
              return Center(
                child: Text('Tidak ada hasil untuk "${view.query}".'),
              );
            }
            return _NotesList(notes: view.notes);
          },
        );
  }
}

class _NotesList extends ConsumerWidget {
  const _NotesList({required this.notes});

  final List<Note> notes;

  Future<void> _delete(BuildContext context, WidgetRef ref, int id) async {
    // Messenger diambil sebelum await: milik Scaffold, tetap hidup walau
    // tile/daftar ini sudah di-unmount saat hapus selesai.
    final messenger = ScaffoldMessenger.of(context);
    final failure = await ref.read(notesProvider.notifier).delete(id);
    if (failure != null) {
      messenger.showSnackBar(SnackBar(content: Text(failure.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () => ref.read(notesProvider.notifier).refresh(),
    child: ListView.builder(
      itemCount: notes.length,
      itemBuilder: (context, index) {
        final note = notes[index];
        return NoteTile(
          note: note,
          // Tidak memakai `ref` setelah await: widget bisa sudah di-unmount.
          // Invalidasi jumlah dirty dilakukan di NotesNotifier.delete.
          onDelete: note.id == null
              ? () {}
              : () => _delete(context, ref, note.id!),
        );
      },
    ),
  );
}
