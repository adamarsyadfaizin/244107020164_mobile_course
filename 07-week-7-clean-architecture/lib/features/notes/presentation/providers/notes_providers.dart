import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../../../core/telemetry/telemetry.dart';
import '../../../../data/local/db.dart';
import '../../data/repositories/note_repository_impl.dart';
import '../../domain/entities/note.dart';
import '../../domain/repositories/note_repository.dart';
import '../../domain/usecases/add_note.dart';
import '../../domain/usecases/get_notes.dart';
import '../../domain/usecases/search_notes.dart';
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

  /// Sama seperti [add]/[updateNote]: kegagalan dikembalikan ke pemanggil,
  /// daftar yang sudah tampil tidak diganti layar error (test regresi
  /// "hapus gagal: daftar tetap tampil").
  Future<Failure?> delete(int id) async {
    final failure = await ref.read(noteRepositoryProvider).deleteNote(id);
    if (failure != null) return failure;
    ref.invalidate(notesSyncProvider);
    await refresh();
    return null;
  }

  /// Memuat ulang tanpa memasang [AsyncLoading]: daftar lama tetap tampil
  /// (tanpa spinner, posisi scroll bertahan) sampai data baru siap. Baca
  /// SQLite hanya puluhan ms; pull-to-refresh punya indikatornya sendiri.
  Future<void> refresh() async {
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

/// autoDispose: data detail dilepas saat halaman detail ditutup. Tanpa ini,
/// setiap catatan yang pernah dibuka tertahan di memori sampai aplikasi
/// ditutup (ditemukan lewat diff heap snapshot DevTools).
final noteDetailProvider = FutureProvider.autoDispose.family<Note?, int>((
  ref,
  id,
) async {
  final result = await ref.watch(noteRepositoryProvider).fetchNote(id);
  if (result.failure != null) throw result.failure!;
  return result.note;
}, retry: (retryCount, error) => null);

class NotesSyncNotifier extends AsyncNotifier<int> {
  @override
  Future<int> build() async {
    final result = await ref.watch(noteRepositoryProvider).countDirty();
    if (result.failure != null) throw result.failure!;
    return result.count;
  }

  /// Hanya satu sinkronisasi pada satu waktu. Status "sedang berjalan"
  /// disimpan di [notesSyncingProvider] (bukan di state ini) supaya tombol
  /// tidak ikut berputar saat jumlah dirty sekadar dimuat ulang setelah
  /// tambah/hapus catatan.
  Future<int> synchronize() async {
    final syncing = ref.read(notesSyncingProvider.notifier);
    final telemetry = ref.read(telemetryProvider);
    if (ref.read(notesSyncingProvider)) {
      unawaited(
        telemetry.logNotesSync(const NotesSyncEvent(NotesSyncResult.busy)),
      );
      throw const LocalFailure('Sinkronisasi sedang berjalan.');
    }
    if (ref.read(forceOfflineProvider)) {
      // Ditolak sebelum menyentuh state: chip jumlah dirty tetap tampil.
      // Dulu tombol di UI berhenti sendiri sehingga event offline tidak
      // pernah terkirim (temuan beta 1.2.0-beta.1).
      unawaited(
        telemetry.logNotesSync(const NotesSyncEvent(NotesSyncResult.offline)),
      );
      throw const LocalFailure('Mode offline aktif. Sinkronisasi ditunda.');
    }
    syncing.set(true);
    try {
      final count = await _synchronize();
      unawaited(
        telemetry.logNotesSync(
          NotesSyncEvent(NotesSyncResult.success, syncedCount: count),
        ),
      );
      return count;
    } on Failure catch (failure) {
      // Mode offline sudah ditolak di atas; di sini hanya gagal jaringan.
      final offline = failure is NetworkFailure;
      unawaited(
        telemetry.logNotesSync(
          NotesSyncEvent(
            offline ? NotesSyncResult.offline : NotesSyncResult.error,
          ),
        ),
      );
      rethrow;
    } catch (error, stack) {
      // Bukan Failure yang diharapkan: catat sebagai non-fatal agar terlihat
      // di Crashlytics, lalu tetap lempar agar UI menampilkan error.
      // _synchronize sudah memasang AsyncLoading; tanpa baris ini chip dirty
      // berputar selamanya (ditemukan test telemetri Week 14).
      state = AsyncError(error, stack);
      unawaited(
        telemetry.logNotesSync(const NotesSyncEvent(NotesSyncResult.error)),
      );
      unawaited(telemetry.recordError(error, stack, reason: 'notes_sync'));
      rethrow;
    } finally {
      syncing.set(false);
    }
  }

  Future<int> _synchronize() async {
    state = const AsyncLoading();
    final result = await ref.read(syncNotesProvider)(
      forceOffline: ref.read(forceOfflineProvider),
    );
    if (result.failure != null) {
      state = AsyncError(result.failure!, StackTrace.current);
      throw result.failure!;
    }
    final pending = await ref.read(noteRepositoryProvider).countDirty();
    if (pending.failure != null) {
      state = AsyncError(pending.failure!, StackTrace.current);
      throw pending.failure!;
    }
    state = AsyncData(pending.count);
    ref.invalidate(notesProvider);
    return result.count;
  }
}

class NotesSyncingNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

/// `true` selama [NotesSyncNotifier.synchronize] berjalan.
final notesSyncingProvider = NotifierProvider<NotesSyncingNotifier, bool>(
  NotesSyncingNotifier.new,
);

final notesSyncProvider = AsyncNotifierProvider<NotesSyncNotifier, int>(
  NotesSyncNotifier.new,
  retry: (retryCount, error) => null,
);

class NotesQueryNotifier extends Notifier<String> {
  @override
  String build() => '';

  void set(String value) => state = value;
}

final notesQueryProvider = NotifierProvider<NotesQueryNotifier, String>(
  NotesQueryNotifier.new,
);

/// Catatan yang tampil setelah difilter query, plus jumlah total catatan
/// agar UI bisa membedakan "belum ada catatan" dan "tidak ada hasil".
typedef VisibleNotes = ({List<Note> notes, int total, String query});

final visibleNotesProvider = Provider<AsyncValue<VisibleNotes>>((ref) {
  final query = ref.watch(notesQueryProvider);
  return ref
      .watch(notesProvider)
      .whenData(
        (all) => (
          notes: filterNotesByTitle(all, query),
          total: all.length,
          query: query.trim(),
        ),
      );
});
