import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/note_detail_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';

import 'fakes/fake_note_repository.dart';

const _titleRequired = 'Judul catatan harus diisi.';

Future<void> _pump(WidgetTester tester, FakeNoteRepository repo, Widget home) =>
    tester.pumpWidget(
      ProviderScope(
        overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(home: home),
      ),
    );

void main() {
  group('dialog catatan baru', () {
    Future<void> openDialog(
      WidgetTester tester,
      FakeNoteRepository repo,
    ) async {
      await _pump(tester, repo, const NotesPage());
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
    }

    testWidgets('judul kosong menampilkan error dan dialog tetap terbuka', (
      tester,
    ) async {
      final repo = FakeNoteRepository();
      await openDialog(tester, repo);
      await tester.enterText(find.widgetWithText(TextField, 'Isi'), 'tanpa');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      expect(find.text(_titleRequired), findsOneWidget);
      expect(find.text('Catatan baru'), findsOneWidget);
      expect(repo.writeCalls, 0);
    });

    testWidgets('error hilang saat judul diketik lalu catatan tersimpan', (
      tester,
    ) async {
      final repo = FakeNoteRepository();
      await openDialog(tester, repo);
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Tugas');
      await tester.pump();
      expect(find.text(_titleRequired), findsNothing);

      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Catatan baru'), findsNothing);
      expect(repo.items.single.title, 'Tugas');
      expect(find.text('1 dirty'), findsOneWidget);
    });

    testWidgets('pesan gagal simpan hilang saat pengguna mengetik lagi', (
      tester,
    ) async {
      final repo = FakeNoteRepository(failWrites: true);
      await openDialog(tester, repo);
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'A');
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal menyimpan catatan.'), findsOneWidget);

      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'AB');
      await tester.pump();
      expect(find.text('Gagal menyimpan catatan.'), findsNothing);
    });

    testWidgets('dialog ditutup saat menyimpan: badge dirty tetap diperbarui', (
      tester,
    ) async {
      final gate = Completer<void>();
      final repo = FakeNoteRepository(writeGate: gate);
      await openDialog(tester, repo);
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), 'Lambat');
      await tester.tap(find.text('Simpan'));
      await tester.pump();
      await tester.tapAt(const Offset(4, 4)); // tap barrier di luar dialog
      await tester.pumpAndSettle();
      expect(find.text('Catatan baru'), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();
      expect(repo.items.single.title, 'Lambat');
      expect(find.text('1 dirty'), findsOneWidget);
    });
  });

  group('halaman detail', () {
    FakeNoteRepository repoWith({
      bool failWrites = false,
      Completer<void>? gate,
    }) => FakeNoteRepository(
      items: [Note(id: 1, title: 'Lama', updatedAt: DateTime(2026, 9))],
      failWrites: failWrites,
      writeGate: gate,
    );

    testWidgets('judul dikosongkan menampilkan error tanpa menyimpan', (
      tester,
    ) async {
      final repo = repoWith();
      await _pump(tester, repo, const NoteDetailPage(id: 1));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Judul'), '  ');
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();

      expect(find.text(_titleRequired), findsOneWidget);
      expect(repo.writeCalls, 0);
      expect(repo.items.single.title, 'Lama');
    });

    testWidgets('update gagal menampilkan snackbar', (tester) async {
      await _pump(
        tester,
        repoWith(failWrites: true),
        const NoteDetailPage(id: 1),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pumpAndSettle();
      expect(find.text('Gagal memperbarui catatan.'), findsOneWidget);
    });

    testWidgets('ketukan ganda hanya menyimpan sekali', (tester) async {
      final gate = Completer<void>();
      final repo = repoWith(gate: gate);
      await _pump(tester, repo, const NoteDetailPage(id: 1));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pump();
      await tester.tap(find.text('Simpan perubahan'));
      await tester.pump();

      gate.complete();
      await tester.pumpAndSettle();
      expect(repo.writeCalls, 1);
    });
  });
}
