import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/data/local/db.dart';
import 'package:week5_offline_notes/features/notes/data/repositories/note_repository_impl.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/sync_notes.dart';

import 'fakes/fake_note_repository.dart';

Note _note(int id, {bool dirty = true}) => Note(
  id: id,
  title: 'Catatan $id',
  updatedAt: DateTime(2026, 12, 1),
  dirty: dirty,
);

/// Upload instan: test tidak perlu menunggu jeda simulasi 1 detik.
Future<void> _instant() async {}

void main() {
  group('SyncNotes dengan fake repository', () {
    test('mengirim semua catatan dirty dan melaporkan jumlahnya', () async {
      // Arrange
      final repo = FakeNoteRepository(
        items: [_note(1), _note(2), _note(3, dirty: false)],
      );
      final sync = SyncNotes(repo, upload: _instant);

      // Act
      final result = await sync(forceOffline: false);

      // Assert
      expect(result.failure, isNull);
      expect(result.count, 2);
      expect((await repo.countDirty()).count, 0);
    });

    test('mode offline: ditunda, repository tidak disentuh', () async {
      final repo = FakeNoteRepository(items: [_note(1)]);
      var uploaded = false;
      final sync = SyncNotes(repo, upload: () async => uploaded = true);

      final result = await sync(forceOffline: true);

      expect(result.failure, isA<LocalFailure>());
      expect(result.failure!.message, contains('Mode offline'));
      expect(uploaded, isFalse);
      expect(repo.markSyncedCalls, 0);
      expect((await repo.countDirty()).count, 1);
    });

    test(
      'kasus tepi: tidak ada yang dirty → tidak upload sama sekali',
      () async {
        final repo = FakeNoteRepository(items: [_note(1, dirty: false)]);
        var uploaded = false;
        final sync = SyncNotes(repo, upload: () async => uploaded = true);

        final result = await sync(forceOffline: false);

        expect(result, (count: 0, failure: null));
        expect(uploaded, isFalse);
      },
    );

    test('gagal menghitung dirty: failure diteruskan, tidak upload', () async {
      final repo = FakeNoteRepository(items: [_note(1)], failCount: true);
      var uploaded = false;
      final sync = SyncNotes(repo, upload: () async => uploaded = true);

      final result = await sync(forceOffline: false);

      expect(result.failure, isA<LocalFailure>());
      expect(uploaded, isFalse);
    });

    test(
      'gagal di akhir: jumlah 0 dan failure, BUKAN sukses diam-diam',
      () async {
        final repo = FakeNoteRepository(
          items: [_note(1)],
          failMarkSynced: true,
        );
        final sync = SyncNotes(repo, upload: _instant);

        final result = await sync(forceOffline: false);

        expect(result.count, 0);
        expect(result.failure?.message, 'Gagal menyelesaikan sinkronisasi.');
      },
    );

    test(
      'upload melempar exception: tidak ada catatan yang ditandai terkirim',
      () async {
        final repo = FakeNoteRepository(items: [_note(1)]);
        final sync = SyncNotes(
          repo,
          upload: () async => throw Exception('koneksi terputus'),
        );

        await expectLater(sync(forceOffline: false), throwsException);

        expect(repo.markSyncedCalls, 0);
        expect((await repo.countDirty()).count, 1);
      },
    );
  });

  group('SyncNotes dengan SQLite (regresi)', () {
    late Database db;
    late NoteRepositoryImpl repo;

    setUpAll(sqfliteFfiInit);
    setUp(() async {
      db = await databaseFactoryFfi.openDatabase(
        inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: createNotesSchema,
          singleInstance: false,
        ),
      );
      repo = NoteRepositoryImpl(() async => db);
    });
    tearDown(() => db.close());

    test(
      'catatan yang diedit SELAMA upload tetap dirty untuk sync berikutnya',
      () async {
        // Arrange: satu catatan menunggu dikirim.
        final added = await repo.addNote(title: 'Draf');
        final note = added.note!;
        final sync = SyncNotes(
          repo,
          // Act (di tengah upload): pengguna mengedit catatan. Versi baru ini
          // belum ikut terkirim karena upload memakai data sebelum diedit.
          upload: () async {
            await Future<void>.delayed(const Duration(milliseconds: 5));
            await repo.updateNote(
              Note(id: note.id, title: 'Draf v2', updatedAt: DateTime.now()),
            );
          },
        );

        final result = await sync(forceOffline: false);

        // Assert: upload pertama sukses, tetapi editan "Draf v2" belum
        // terkirim sehingga harus tetap dirty. Kalau ditandai tersinkron,
        // editan itu hilang dari server selamanya.
        expect(result.failure, isNull);
        expect(result.count, 1);
        expect((await repo.countDirty()).count, 1);
        expect((await repo.fetchNote(note.id!)).note!.dirty, isTrue);
      },
    );
  });
}
