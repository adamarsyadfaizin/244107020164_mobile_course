// Test unit NoteRepositoryImpl terhadap SQLite sungguhan (in-memory lewat
// sqflite_common_ffi) dengan skema produksi (createNotesSchema). Tidak ada
// file database di perangkat yang disentuh, dan setiap test mendapat DB baru.
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/data/local/db.dart';
import 'package:week5_offline_notes/features/notes/data/repositories/note_repository_impl.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';

void main() {
  sqfliteFfiInit();

  late Database db;
  late NoteRepositoryImpl repository;

  setUp(() async {
    // singleInstance: false → setiap test benar-benar mendapat DB kosong.
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: createNotesSchema,
        singleInstance: false,
      ),
    );
    repository = NoteRepositoryImpl(() async => db);
  });

  tearDown(() => db.close());

  group('NoteRepositoryImpl menulis dan membaca', () {
    test(
      'addNote menyimpan catatan baru sebagai dirty dengan id dari DB',
      () async {
        // Act
        final result = await repository.addNote(
          title: 'Belanja',
          body: 'Telur',
        );

        // Assert
        expect(result.failure, isNull);
        expect(result.note!.id, isNotNull);
        expect(result.note!.dirty, isTrue);
        final all = await repository.fetchNotes();
        expect(all.notes.single.title, 'Belanja');
        expect(all.notes.single.body, 'Telur');
      },
    );

    test(
      'fetchNotes mengurutkan catatan yang terakhir diubah di atas',
      () async {
        final first = await repository.addNote(title: 'Pertama');
        await repository.addNote(title: 'Kedua');

        // Mengubah catatan pertama membuatnya menjadi yang terbaru.
        await repository.updateNote(first.note!.copyWithTitle('Pertama v2'));

        final titles = (await repository.fetchNotes()).notes.map(
          (n) => n.title,
        );
        expect(titles, ['Pertama v2', 'Kedua']);
      },
    );

    test('fetchNotes pada DB kosong: daftar kosong tanpa failure', () async {
      final result = await repository.fetchNotes();
      expect(result.notes, isEmpty);
      expect(result.failure, isNull);
    });

    test('fetchNote id yang tidak ada: null tanpa failure', () async {
      final result = await repository.fetchNote(999);
      expect(result.note, isNull);
      expect(result.failure, isNull);
    });

    test('updateNote mengganti isi dan menandai dirty', () async {
      final added = await repository.addNote(title: 'Lama');
      await repository.markAllSyncedForTest();

      final failure = await repository.updateNote(
        added.note!.copyWithTitle('Baru'),
      );

      expect(failure, isNull);
      final note = (await repository.fetchNote(added.note!.id!)).note!;
      expect(note.title, 'Baru');
      expect(note.dirty, isTrue);
    });

    test('deleteNote menghapus catatan dan jumlah dirty ikut turun', () async {
      final added = await repository.addNote(title: 'Hapus saya');
      await repository.addNote(title: 'Tetap');

      expect(await repository.deleteNote(added.note!.id!), isNull);

      expect((await repository.fetchNotes()).notes.single.title, 'Tetap');
      expect((await repository.countDirty()).count, 1);
    });
  });

  group('NoteRepositoryImpl kasus tepi', () {
    test('updateNote tanpa id ditolak tanpa menyentuh DB', () async {
      final failure = await repository.updateNote(
        Note(title: 'Tanpa id', updatedAt: DateTime(2026)),
      );
      expect(failure, isA<LocalFailure>());
      expect(failure!.message, 'Catatan tidak ditemukan.');
    });

    test(
      'updateNote catatan yang sudah dihapus tidak dilaporkan sukses',
      () async {
        final added = await repository.addNote(title: 'Akan dihapus');
        await repository.deleteNote(added.note!.id!);

        final failure = await repository.updateNote(added.note!);

        expect(failure?.message, 'Catatan tidak ditemukan.');
        expect((await repository.fetchNotes()).notes, isEmpty);
      },
    );

    test(
      'judul dengan tanda kutip dan karakter SQL disimpan apa adanya',
      () async {
        const title = "Rapat 'final'; DROP TABLE notes; --";
        await repository.addNote(title: title);
        expect((await repository.fetchNotes()).notes.single.title, title);
      },
    );

    test(
      'baris dengan updated_at rusak tetap terbaca (fallback epoch)',
      () async {
        await db.insert('notes', {
          'title': 'Data lama',
          'body': '',
          'updated_at': 'bukan-tanggal',
          'dirty': 0,
        });
        final note = (await repository.fetchNotes()).notes.single;
        expect(note.updatedAt, DateTime.fromMillisecondsSinceEpoch(0));
      },
    );
  });

  group('NoteRepositoryImpl sinkronisasi', () {
    test('countDirty hanya menghitung catatan yang belum tersinkron', () async {
      await repository.addNote(title: 'A');
      await repository.addNote(title: 'B');
      expect((await repository.countDirty()).count, 2);

      await repository.markAllSyncedForTest();

      expect((await repository.countDirty()).count, 0);
    });

    test(
      'markSyncedUpTo tidak menyentuh catatan yang diubah setelah cutoff',
      () async {
        final a = await repository.addNote(title: 'A');
        await repository.addNote(title: 'B');
        final cutoff = DateTime.now();
        await Future<void>.delayed(const Duration(milliseconds: 2));
        await repository.updateNote(a.note!.copyWithTitle('A v2'));

        expect(await repository.markSyncedUpTo(cutoff), isNull);

        final dirty = (await repository.fetchNotes()).notes.where(
          (n) => n.dirty,
        );
        expect(dirty.map((n) => n.title), ['A v2']);
      },
    );
  });

  group('NoteRepositoryImpl saat database gagal dibuka', () {
    // Error tidak boleh bocor sebagai exception, dan tidak boleh diam-diam
    // berubah menjadi "daftar kosong" tanpa failure.
    late NoteRepositoryImpl broken;
    setUp(() {
      broken = NoteRepositoryImpl(() async => throw Exception('disk penuh'));
    });

    test('fetchNotes: daftar kosong DENGAN LocalFailure', () async {
      final result = await broken.fetchNotes();
      expect(result.notes, isEmpty);
      expect(result.failure?.message, 'Gagal membaca catatan lokal.');
    });

    test('setiap operasi mengembalikan pesan yang sesuai', () async {
      expect(
        (await broken.fetchNote(1)).failure?.message,
        'Gagal membaca catatan lokal.',
      );
      expect(
        (await broken.addNote(title: 'x')).failure?.message,
        'Gagal menyimpan catatan.',
      );
      expect(
        (await broken.updateNote(
          Note(id: 1, title: 'x', updatedAt: DateTime(2026)),
        ))?.message,
        'Gagal memperbarui catatan.',
      );
      expect((await broken.deleteNote(1))?.message, 'Gagal menghapus catatan.');
      expect(
        (await broken.countDirty()).failure?.message,
        'Gagal menghitung catatan tertunda.',
      );
    });
  });
}

extension on Note {
  Note copyWithTitle(String title) => Note(
    id: id,
    title: title,
    body: body,
    updatedAt: updatedAt,
    dirty: dirty,
  );
}

extension on NoteRepositoryImpl {
  Future<void> markAllSyncedForTest() => markSyncedUpTo(DateTime.now());
}
