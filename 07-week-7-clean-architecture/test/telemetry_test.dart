// Telemetri Week 14: event `notes_sync` dikirim dengan parameter yang
// diizinkan saja, error tak terduga menjadi non-fatal Crashlytics, dan menu
// uji hanya tampil di kandidat beta.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/app_providers.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/core/telemetry/telemetry.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/domain/usecases/sync_notes.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/features/settings/presentation/pages/settings_page.dart';

import 'fakes/fake_note_repository.dart';

class FakeTelemetry implements Telemetry {
  final events = <NotesSyncEvent>[];
  final errors = <({Object error, String reason})>[];
  var crashes = 0;

  @override
  Future<void> logNotesSync(NotesSyncEvent event) async => events.add(event);

  @override
  Future<void> recordError(
    Object error,
    StackTrace stack, {
    required String reason,
  }) async => errors.add((error: error, reason: reason));

  @override
  void crashForTest() => crashes++;

  final collection = <bool>[];

  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      collection.add(enabled);
}

const _secretTitle = 'Gaji bulan ini rahasia';

Note _dirty(int id) => Note(
  id: id,
  title: _secretTitle,
  body: 'isi pribadi',
  updatedAt: DateTime(2026, 12, 1),
  dirty: true,
);

Future<void> _instant() async {}

ProviderContainer _container(
  FakeTelemetry telemetry,
  FakeNoteRepository repo, {
  Future<void> Function() upload = _instant,
  bool forceOffline = false,
}) {
  final container = ProviderContainer(
    overrides: [
      telemetryProvider.overrideWithValue(telemetry),
      noteRepositoryProvider.overrideWithValue(repo),
      syncNotesProvider.overrideWithValue(SyncNotes(repo, upload: upload)),
    ],
  );
  if (forceOffline) {
    container.read(forceOfflineProvider.notifier).setValue(true);
  }
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('event notes_sync', () {
    test('sukses: result=success dan jumlah yang dikirim', () async {
      final telemetry = FakeTelemetry();
      final c = _container(
        telemetry,
        FakeNoteRepository(items: [_dirty(1), _dirty(2)]),
      );
      await c.read(notesSyncProvider.future);

      expect(await c.read(notesSyncProvider.notifier).synchronize(), 2);

      expect(telemetry.events, hasLength(1));
      expect(NotesSyncEvent.name, 'notes_sync');
      expect(telemetry.events.single.parameters, {
        'result': 'success',
        'synced_count': 2,
      });
    });

    test('mode offline: result=offline, tanpa error Crashlytics', () async {
      final telemetry = FakeTelemetry();
      final c = _container(
        telemetry,
        FakeNoteRepository(items: [_dirty(1)]),
        forceOffline: true,
      );
      await c.read(notesSyncProvider.future);

      await expectLater(
        c.read(notesSyncProvider.notifier).synchronize(),
        throwsA(isA<LocalFailure>()),
      );

      expect(telemetry.events.single.parameters['result'], 'offline');
      expect(telemetry.errors, isEmpty);
    });

    test('gagal menandai terkirim: result=error, bukan crash', () async {
      final telemetry = FakeTelemetry();
      final c = _container(
        telemetry,
        FakeNoteRepository(items: [_dirty(1)], failMarkSynced: true),
      );
      await c.read(notesSyncProvider.future);

      await expectLater(
        c.read(notesSyncProvider.notifier).synchronize(),
        throwsA(isA<LocalFailure>()),
      );

      expect(telemetry.events.single.parameters, {
        'result': 'error',
        'synced_count': 0,
      });
      expect(telemetry.errors, isEmpty);
    });

    test('ketukan ganda: sinkron kedua dicatat busy', () async {
      final gate = Completer<void>();
      final telemetry = FakeTelemetry();
      final c = _container(
        telemetry,
        FakeNoteRepository(items: [_dirty(1)]),
        upload: () => gate.future,
      );
      await c.read(notesSyncProvider.future);
      final notifier = c.read(notesSyncProvider.notifier);

      final first = notifier.synchronize();
      await expectLater(notifier.synchronize(), throwsA(isA<LocalFailure>()));
      gate.complete();
      await first;

      expect(telemetry.events.map((e) => e.parameters['result']), [
        'busy',
        'success',
      ]);
    });

    test(
      'error tak terduga: non-fatal ke Crashlytics, status tidak macet',
      () async {
        final telemetry = FakeTelemetry();
        final c = _container(
          telemetry,
          FakeNoteRepository(items: [_dirty(1)]),
          upload: () async => throw StateError('server mengembalikan 500'),
        );
        await c.read(notesSyncProvider.future);

        await expectLater(
          c.read(notesSyncProvider.notifier).synchronize(),
          throwsA(isA<StateError>()),
        );

        expect(telemetry.events.single.parameters['result'], 'error');
        expect(telemetry.errors.single.reason, 'notes_sync');
        expect(c.read(notesSyncingProvider), isFalse);
        expect(
          c.read(notesSyncProvider).isLoading,
          isFalse,
          reason: 'chip dirty tidak boleh berputar selamanya',
        );
      },
    );

    test('parameter hanya result + synced_count, tanpa isi catatan', () async {
      final telemetry = FakeTelemetry();
      final c = _container(telemetry, FakeNoteRepository(items: [_dirty(1)]));
      await c.read(notesSyncProvider.future);
      await c.read(notesSyncProvider.notifier).synchronize();

      for (final event in telemetry.events) {
        expect(
          event.parameters.keys,
          unorderedEquals(['result', 'synced_count']),
        );
        for (final value in event.parameters.values) {
          expect(value is String || value is int, isTrue);
          expect('$value', isNot(contains(_secretTitle)));
          expect('$value', isNot(contains('isi pribadi')));
        }
      }
    });
  });

  group('jalur UI (tombol sinkron), seperti di perangkat', () {
    Future<FakeTelemetry> pumpNotes(
      WidgetTester tester, {
      required bool forceOffline,
    }) async {
      final telemetry = FakeTelemetry();
      final repo = FakeNoteRepository(items: [_dirty(1)]);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            telemetryProvider.overrideWithValue(telemetry),
            noteRepositoryProvider.overrideWithValue(repo),
            syncNotesProvider.overrideWithValue(
              SyncNotes(repo, upload: _instant),
            ),
          ],
          child: const MaterialApp(home: NotesPage()),
        ),
      );
      if (forceOffline) {
        ProviderScope.containerOf(tester.element(find.byType(NotesPage)))
            .read(forceOfflineProvider.notifier)
            .setValue(true);
      }
      await tester.pumpAndSettle();
      return telemetry;
    }

    // Regresi beta 1.2.0-beta.1: di BlueStacks event offline tidak pernah
    // terkirim karena tombol berhenti sebelum memanggil notifier. Test
    // notifier di atas tetap hijau karena tidak melewati tombol.
    testWidgets('mode offline: tap sinkron mengirim result=offline', (
      tester,
    ) async {
      final telemetry = await pumpNotes(tester, forceOffline: true);

      await tester.tap(find.byKey(const Key('sync-button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Mode offline aktif. Sinkronisasi ditunda.'),
        findsOneWidget,
      );
      expect(telemetry.events.map((e) => e.parameters['result']), ['offline']);
      expect(find.text('1 dirty'), findsOneWidget, reason: 'chip tidak error');
    });

    testWidgets('online: tap sinkron mengirim result=success', (tester) async {
      final telemetry = await pumpNotes(tester, forceOffline: false);

      await tester.tap(find.byKey(const Key('sync-button')));
      await tester.pumpAndSettle();

      expect(telemetry.events.single.parameters, {
        'result': 'success',
        'synced_count': 1,
      });
    });
  });

  group('menu uji beta di Pengaturan', () {
    Future<FakeTelemetry> pumpSettings(WidgetTester tester, bool beta) async {
      final telemetry = FakeTelemetry();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            telemetryProvider.overrideWithValue(telemetry),
            betaToolsEnabledProvider.overrideWithValue(beta),
          ],
          child: const MaterialApp(home: SettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      return telemetry;
    }

    testWidgets('build biasa: menu uji tidak ada', (tester) async {
      await pumpSettings(tester, false);
      expect(find.text('Uji beta'), findsNothing);
      expect(find.byKey(const Key('beta-crash')), findsNothing);
    });

    testWidgets('beta: non-fatal uji dikirim dengan label tetap', (
      tester,
    ) async {
      final telemetry = await pumpSettings(tester, true);
      await tester.ensureVisible(find.byKey(const Key('beta-nonfatal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('beta-nonfatal')));
      await tester.pumpAndSettle();

      expect(telemetry.errors.single.reason, 'beta_test_nonfatal');
      expect(find.text('Error uji dikirim ke Crashlytics'), findsOneWidget);
    });

    testWidgets('beta: crash uji butuh konfirmasi; Batal tidak crash', (
      tester,
    ) async {
      final telemetry = await pumpSettings(tester, true);
      await tester.ensureVisible(find.byKey(const Key('beta-crash')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('beta-crash')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(telemetry.crashes, 0);

      await tester.tap(find.byKey(const Key('beta-crash')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('beta-crash-confirm')));
      await tester.pumpAndSettle();
      expect(telemetry.crashes, 1);
    });
  });
}
