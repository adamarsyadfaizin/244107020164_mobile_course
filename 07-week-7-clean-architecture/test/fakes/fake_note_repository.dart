import 'dart:async';

import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/repositories/note_repository.dart';

class FakeNoteRepository implements NoteRepository {
  FakeNoteRepository({
    List<Note> items = const [],
    this.fail = false,
    this.failWrites = false,
    this.failDelete = false,
    this.failCount = false,
    this.failMarkSynced = false,
    this.writeGate,
  }) : items = [...items];

  /// `deleteNote` mengembalikan [LocalFailure].
  final bool failDelete;

  /// `countDirty` mengembalikan [LocalFailure].
  final bool failCount;

  /// `markSyncedUpTo` mengembalikan [LocalFailure] (upload gagal di akhir).
  final bool failMarkSynced;

  /// Jumlah pemanggilan `markSyncedUpTo`.
  int markSyncedCalls = 0;

  final List<Note> items;

  /// `fetchNotes` gagal. Bisa diubah di tengah test (simulasi "Coba lagi").
  bool fail;

  /// `addNote`/`updateNote` mengembalikan [LocalFailure] (simulasi DB error).
  final bool failWrites;

  /// Bila diisi, operasi tulis menunggu completer ini (simulasi DB lambat).
  final Completer<void>? writeGate;

  /// Jumlah pemanggilan `addNote` + `updateNote`.
  int writeCalls = 0;

  Future<Failure?> _beginWrite(String message) async {
    writeCalls++;
    if (writeGate != null) await writeGate!.future;
    return failWrites ? LocalFailure(message) : null;
  }

  @override
  Future<({List<Note> notes, Failure? failure})> fetchNotes() async {
    if (fail) {
      return (
        notes: const <Note>[],
        failure: const LocalFailure('db locked (simulasi)'),
      );
    }
    return (notes: [...items], failure: null);
  }

  @override
  Future<({Note? note, Failure? failure})> fetchNote(int id) async {
    for (final note in items) {
      if (note.id == id) return (note: note, failure: null);
    }
    return (note: null, failure: null);
  }

  @override
  Future<({Note? note, Failure? failure})> addNote({
    required String title,
    String body = '',
  }) async {
    final failure = await _beginWrite('Gagal menyimpan catatan.');
    if (failure != null) return (note: null, failure: failure);
    final note = Note(
      id: items.length + 1,
      title: title,
      body: body,
      // Seperti repository asli: waktu tulis = sekarang (penting untuk
      // cutoff sinkronisasi).
      updatedAt: DateTime.now(),
      dirty: true,
    );
    items.add(note);
    return (note: note, failure: null);
  }

  @override
  Future<Failure?> updateNote(Note note) async {
    final failure = await _beginWrite('Gagal memperbarui catatan.');
    if (failure != null) return failure;
    final index = items.indexWhere((item) => item.id == note.id);
    if (index >= 0) items[index] = note;
    return null;
  }

  @override
  Future<Failure?> deleteNote(int id) async {
    if (failDelete) return const LocalFailure('Gagal menghapus catatan.');
    items.removeWhere((note) => note.id == id);
    return null;
  }

  @override
  Future<({int count, Failure? failure})> countDirty() async => failCount
      ? (count: 0, failure: const LocalFailure('Gagal menghitung (simulasi).'))
      : (count: items.where((note) => note.dirty).length, failure: null);

  /// Seperti repository asli: catatan dirty yang diubah paling lambat
  /// [cutoff] menjadi tersinkron.
  @override
  Future<Failure?> markSyncedUpTo(DateTime cutoff) async {
    markSyncedCalls++;
    if (failMarkSynced) {
      return const LocalFailure('Gagal menyelesaikan sinkronisasi.');
    }
    for (var i = 0; i < items.length; i++) {
      final n = items[i];
      if (n.updatedAt.isAfter(cutoff)) continue;
      items[i] = Note(
        id: n.id,
        title: n.title,
        body: n.body,
        updatedAt: n.updatedAt,
      );
    }
    return null;
  }
}
