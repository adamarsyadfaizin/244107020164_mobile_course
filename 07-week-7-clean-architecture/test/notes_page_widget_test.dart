// Test widget NotesPage: keadaan yang dilihat pengguna (loading, data, error)
// dan aksi di AppBar/daftar. Repository diganti FakeNoteRepository sehingga
// tidak ada SQLite, jaringan, atau jeda upload sungguhan.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/app_providers.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/sync_notes.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_note_repository.dart';

Note _note(int id, {bool dirty = false}) => Note(
  id: id,
  title: 'Catatan $id',
  updatedAt: DateTime(2026, 12, 1),
  dirty: dirty,
);

Future<void> _instant() async {}

Future<ProviderContainer> _pump(
  WidgetTester tester,
  FakeNoteRepository repo, {
  bool forceOffline = false,
  Future<void> Function() upload = _instant,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        noteRepositoryProvider.overrideWithValue(repo),
        syncNotesProvider.overrideWithValue(SyncNotes(repo, upload: upload)),
      ],
      child: const MaterialApp(home: NotesPage()),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(NotesPage)),
  );
  if (forceOffline) {
    container.read(forceOfflineProvider.notifier).setValue(true);
  }
  await tester.pumpAndSettle();
  return container;
}

final _syncButton = find.byKey(const Key('sync-button'));

Finder _syncSpinner() => find.descendant(
  of: _syncButton,
  matching: find.byType(CircularProgressIndicator),
);

bool _syncEnabled(WidgetTester tester) =>
    tester.widget<IconButton>(_syncButton).onPressed != null;

void main() {
  group('NotesPage tampilan awal', () {
    testWidgets('menampilkan spinner saat memuat lalu daftar catatan', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            noteRepositoryProvider.overrideWithValue(
              FakeNoteRepository(items: [_note(1), _note(2, dirty: true)]),
            ),
          ],
          child: const MaterialApp(home: NotesPage()),
        ),
      );

      // Frame pertama: data belum datang.
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Catatan 1'), findsOneWidget);
      expect(find.text('Catatan 2'), findsOneWidget);
      expect(find.text('Belum tersinkron'), findsOneWidget);
      expect(find.text('1 dirty'), findsOneWidget);
    });

    testWidgets('gagal memuat: pesan error, lalu "Coba lagi" memulihkan', (
      tester,
    ) async {
      final repo = FakeNoteRepository(items: [_note(1)], fail: true);
      await _pump(tester, repo);

      expect(find.text('db locked (simulasi)'), findsOneWidget);
      expect(find.text('Catatan 1'), findsNothing);

      repo.fail = false;
      await tester.tap(find.text('Coba lagi'));
      await tester.pumpAndSettle();

      expect(find.text('Catatan 1'), findsOneWidget);
      expect(find.text('db locked (simulasi)'), findsNothing);
    });
  });

  group('NotesPage sinkronisasi', () {
    testWidgets('selama upload: tombol menampilkan indikator dan nonaktif', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repo = FakeNoteRepository(items: [_note(1, dirty: true)]);
      await _pump(tester, repo, upload: () => gate.future);
      expect(_syncSpinner(), findsNothing);
      expect(_syncEnabled(tester), isTrue);

      await tester.tap(_syncButton);
      await tester.pump();

      // Upload masih berjalan: pengguna melihat bahwa sinkron sedang diproses.
      expect(_syncSpinner(), findsOneWidget);
      expect(_syncEnabled(tester), isFalse);
      expect(find.byTooltip('Menyinkronkan…'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();

      expect(_syncSpinner(), findsNothing);
      expect(_syncEnabled(tester), isTrue);
      expect(find.text('1 catatan berhasil disinkronkan.'), findsOneWidget);
    });

    testWidgets('ketukan ganda selama upload hanya menjalankan satu sinkron', (
      tester,
    ) async {
      final gate = Completer<void>();
      var uploads = 0;
      final repo = FakeNoteRepository(
        items: [_note(1, dirty: true), _note(2, dirty: true)],
      );
      await _pump(
        tester,
        repo,
        upload: () {
          uploads++;
          return gate.future;
        },
      );

      await tester.tap(_syncButton);
      await tester.pump();
      await tester.tap(_syncButton, warnIfMissed: false);
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();

      expect(uploads, 1);
      expect(repo.markSyncedCalls, 1);
    });

    testWidgets('menambah catatan selama upload: spinner selesai, catatan baru '
        'tetap dirty', (tester) async {
      final gate = Completer<void>();
      final repo = FakeNoteRepository(items: [_note(1, dirty: true)]);
      final container = await _pump(tester, repo, upload: () => gate.future);

      await tester.tap(_syncButton);
      await tester.pump();
      // Menambah catatan me-invalidate notesSyncProvider di tengah sinkron.
      await container.read(notesProvider.notifier).add(title: 'Baru');
      await tester.pump();
      gate.complete();
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(_syncSpinner(), findsNothing);
      expect(_syncEnabled(tester), isTrue);
      // Catatan baru dibuat setelah sinkron dimulai → tetap menunggu.
      expect(find.text('1 dirty'), findsOneWidget);
    });

    test(
      'notifier menolak sinkron kedua selagi yang pertama berjalan',
      () async {
        final gate = Completer<void>();
        var uploads = 0;
        final repo = FakeNoteRepository(items: [_note(1, dirty: true)]);
        final container = ProviderContainer(
          overrides: [
            noteRepositoryProvider.overrideWithValue(repo),
            syncNotesProvider.overrideWithValue(
              SyncNotes(
                repo,
                upload: () {
                  uploads++;
                  return gate.future;
                },
              ),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container.read(notesSyncProvider.future);
        final notifier = container.read(notesSyncProvider.notifier);

        final first = notifier.synchronize();
        await expectLater(
          notifier.synchronize(),
          throwsA(
            isA<LocalFailure>().having(
              (f) => f.message,
              'message',
              'Sinkronisasi sedang berjalan.',
            ),
          ),
        );
        gate.complete();

        expect(await first, 1);
        expect(uploads, 1);
      },
    );

    testWidgets('sukses: snackbar jumlah terkirim dan chip menjadi 0', (
      tester,
    ) async {
      final repo = FakeNoteRepository(
        items: [_note(1, dirty: true), _note(2, dirty: true), _note(3)],
      );
      await _pump(tester, repo);
      expect(find.text('2 dirty'), findsOneWidget);

      await tester.tap(find.byKey(const Key('sync-button')));
      await tester.pumpAndSettle();

      expect(find.text('2 catatan berhasil disinkronkan.'), findsOneWidget);
      expect(find.text('0 dirty'), findsOneWidget);
      expect(find.text('Belum tersinkron'), findsNothing);
    });

    testWidgets('mode offline: ditunda, tidak ada yang ditandai terkirim', (
      tester,
    ) async {
      final repo = FakeNoteRepository(items: [_note(1, dirty: true)]);
      await _pump(tester, repo, forceOffline: true);

      await tester.tap(find.byKey(const Key('sync-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Mode offline aktif. Sinkronisasi ditunda.'),
        findsOneWidget,
      );
      expect(repo.markSyncedCalls, 0);
      expect(find.text('1 dirty'), findsOneWidget);
    });

    testWidgets('gagal: pesan error dan chip TIDAK menjadi "0 dirty"', (
      tester,
    ) async {
      final repo = FakeNoteRepository(
        items: [_note(1, dirty: true), _note(2, dirty: true)],
        failMarkSynced: true,
      );
      await _pump(tester, repo);

      await tester.tap(find.byKey(const Key('sync-button')));
      await tester.pumpAndSettle();

      expect(find.text('Gagal menyelesaikan sinkronisasi.'), findsOneWidget);
      // Dua catatan masih belum terkirim. "0 dirty" akan membuat pengguna
      // mengira semuanya aman lalu menghapus aplikasi/datanya.
      expect(find.text('2 dirty'), findsOneWidget);
      expect(find.text('0 dirty'), findsNothing);
      // Setelah gagal, pengguna bisa mencoba lagi.
      expect(_syncSpinner(), findsNothing);
      expect(_syncEnabled(tester), isTrue);
    });
  });

  group('NotesPage hapus', () {
    testWidgets('sukses: catatan hilang dari daftar', (tester) async {
      await _pump(tester, FakeNoteRepository(items: [_note(1), _note(2)]));

      await tester.tap(find.byTooltip('Hapus catatan').first);
      await tester.pumpAndSettle();

      expect(find.text('Catatan 1'), findsNothing);
      expect(find.text('Catatan 2'), findsOneWidget);
    });

    testWidgets('gagal: daftar tetap tampil dan pengguna diberi tahu', (
      tester,
    ) async {
      await _pump(
        tester,
        FakeNoteRepository(items: [_note(1), _note(2)], failDelete: true),
      );

      await tester.tap(find.byTooltip('Hapus catatan').first);
      await tester.pumpAndSettle();

      // Satu kegagalan hapus tidak boleh membuat seluruh daftar hilang.
      expect(find.text('Catatan 1'), findsOneWidget);
      expect(find.text('Catatan 2'), findsOneWidget);
      expect(find.text('Gagal menghapus catatan.'), findsOneWidget);
      expect(find.text('Coba lagi'), findsNothing);
    });
  });
}
