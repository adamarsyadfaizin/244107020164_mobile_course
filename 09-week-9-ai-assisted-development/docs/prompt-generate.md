Peran: senior Flutter dev.

Konteks: aplikasi Offline Notes, feature-first Clean Architecture (presentation -> domain <- data), Riverpod 3, GoRouter, SQLite (sqflite) + Dio. Domain tidak boleh mengimpor Flutter/sqflite/dio. Struktur:
```
lib/
├── core/failures.dart            # Failure, LocalFailure, NetworkFailure, ValidationFailure
├── features/notes/
│   ├── domain/   entities/note.dart, repositories/note_repository.dart,
│   │             usecases/{get_notes,add_note,update_note,sync_notes}.dart,
│   │             validators/note_title.dart
│   ├── data/     models/note_model.dart, repositories/note_repository_impl.dart (sqflite)
│   └── presentation/ providers/notes_providers.dart, pages/{notes_page,note_detail_page}.dart,
│                     widgets/{note_tile,add_note_dialog}.dart
test/fakes/fake_note_repository.dart  # FakeNoteRepository({items, fail, failWrites, writeGate})
```
Versi package (pubspec.yaml):
```yaml
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  flutter_riverpod: ^3.4.3
  shared_preferences: ^2.5.6
  sqflite: ^2.4.4+1
  path: ^1.9.1
  dio: ^5.11.1
  go_router: ^18.0.2
```
`lib/features/notes/domain/entities/note.dart`:
```dart
class Note {
  const Note({
    this.id,
    required this.title,
    this.body = '',
    required this.updatedAt,
    this.dirty = false,
  });

  final int? id;
  final String title;
  final String body;
  final DateTime updatedAt;
  final bool dirty;
}
```
`lib/features/notes/domain/repositories/note_repository.dart`:
```dart
import '../../../../core/failures.dart';
import '../entities/note.dart';

abstract class NoteRepository {
  Future<({List<Note> notes, Failure? failure})> fetchNotes();
  Future<({Note? note, Failure? failure})> fetchNote(int id);
  Future<({Note? note, Failure? failure})> addNote({
    required String title,
    String body = '',
  });
  Future<Failure?> updateNote(Note note);
  Future<Failure?> deleteNote(int id);
  Future<({int count, Failure? failure})> countDirty();
  Future<Failure?> markAllSynced();
}
```
`lib/features/notes/domain/usecases/get_notes.dart`:
```dart
import '../../../../core/failures.dart';
import '../entities/note.dart';
import '../repositories/note_repository.dart';

class GetNotes {
  const GetNotes(this._repository);
  final NoteRepository _repository;

  Future<({List<Note> notes, Failure? failure})> call() =>
      _repository.fetchNotes();
}
```
`lib/features/notes/presentation/providers/notes_providers.dart` (bagian atas):
```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../../../data/local/db.dart';
import '../../data/repositories/note_repository_impl.dart';
import '../../domain/entities/note.dart';
import '../../domain/repositories/note_repository.dart';
import '../../domain/usecases/add_note.dart';
import '../../domain/usecases/get_notes.dart';
import '../../domain/usecases/sync_notes.dart';
import '../../domain/usecases/update_note.dart';

final noteRepositoryProvider = Provider<NoteRepository>(
  (ref) => NoteRepositoryImpl(openNotesDb),
);

final getNotesProvider = Provider<GetNotes>(
  (ref) => GetNotes(ref.watch(noteRepositoryProvider)),
);

final addNoteProvider = Provider<AddNote>(
  (ref) => AddNote(ref.watch(noteRepositoryProvider)),
);

final updateNoteProvider = Provider<UpdateNote>(
  (ref) => UpdateNote(ref.watch(noteRepositoryProvider)),
);

final syncNotesProvider = Provider<SyncNotes>(
  (ref) => SyncNotes(ref.watch(noteRepositoryProvider)),
);

class NotesNotifier extends AsyncNotifier<List<Note>> {
  @override
  Future<List<Note>> build() async {
    final result = await ref.watch(getNotesProvider).call();
    if (result.failure != null) throw result.failure!;
    return result.notes;
  }

  /// Kegagalan tulis dikembalikan ke pemanggil agar UI bisa menampilkannya
  /// di form. Daftar catatan yang sudah tampil tidak diganti menjadi error.
  /// Invalidasi provider terkait dilakukan di sini, bukan di widget, agar
  /// tetap terjadi walau dialog/halaman sudah ditutup sebelum simpan selesai.
  Future<Failure?> add({required String title, String body = ''}) async {
    final result = await ref.read(addNoteProvider)(title: title, body: body);
    if (result.failure != null) return result.failure;
    ref.invalidate(notesSyncProvider);
    await refresh();
    return null;
  }

  Future<Failure?> updateNote(Note note) async {
    final failure = await ref.read(updateNoteProvider)(note);
    if (failure != null) return failure;
    ref.invalidate(notesSyncProvider);
    if (note.id != null) ref.invalidate(noteDetailProvider(note.id!));
    await refresh();
    return null;
  }

  Future<void> delete(int id) async {
    final failure = await ref.read(noteRepositoryProvider).deleteNote(id);
    if (failure != null) {
      state = AsyncError(failure, StackTrace.current);
      return;
    }
    await refresh();
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    final result = await ref.read(getNotesProvider)();
    state = result.failure == null
        ? AsyncData(result.notes)
        : AsyncError(result.failure!, StackTrace.current);
  }
}

final notesProvider = AsyncNotifierProvider<NotesNotifier, List<Note>>(
  NotesNotifier.new,
  retry: (retryCount, error) => null,
);
```
`lib/features/notes/presentation/pages/notes_page.dart`:
```dart
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../providers/notes_providers.dart';
import '../widgets/add_note_dialog.dart';
import '../widgets/note_tile.dart';

class NotesPage extends ConsumerWidget {
  const NotesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesAsync = ref.watch(notesProvider);
    final dirtyCount = ref.watch(notesSyncProvider).value ?? 0;
    final forceOffline = ref.watch(forceOfflineProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Offline Notes'),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Chip(label: Text('$dirtyCount dirty')),
          ),
          IconButton(
            tooltip: 'Sinkronkan',
            icon: const Icon(Icons.sync),
            onPressed: () => _synchronize(context, ref, forceOffline),
          ),
        ],
      ),
      body: notesAsync.when(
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
        data: (notes) {
          if (notes.isEmpty) {
            return const Center(child: Text('Belum ada catatan.'));
          }
          return RefreshIndicator(
            onRefresh: () => ref.read(notesProvider.notifier).refresh(),
            child: ListView.builder(
              itemCount: notes.length,
              itemBuilder: (context, index) {
                final note = notes[index];
                return NoteTile(
                  note: note,
                  onDelete: note.id == null
                      ? () {}
                      : () async {
                          await ref
                              .read(notesProvider.notifier)
                              .delete(note.id!);
                          ref.invalidate(notesSyncProvider);
                        },
                );
              },
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _showAddDialog(context),
        child: const Icon(Icons.add),
      ),
    );
  }

  Future<void> _showAddDialog(BuildContext context) =>
      showDialog<void>(context: context, builder: (_) => const AddNoteDialog());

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
```

Tugas: tambah pencarian catatan berdasarkan judul di NotesPage (kolom cari di atas daftar), tidak peka huruf besar/kecil, query kosong = tampilkan semua, plus empty state "tidak ada hasil" yang berbeda dari "Belum ada catatan.".

Batas: jangan ubah arsitektur, entity, kontrak repository, atau file di data/. Jangan panggil SQLite dari widget. Maksimal 80 baris kode produksi (di luar test).

Output: kode lengkap per file (path + isi), 3 test case (unit dan/atau widget, memakai FakeNoteRepository), dan cara uji manual.