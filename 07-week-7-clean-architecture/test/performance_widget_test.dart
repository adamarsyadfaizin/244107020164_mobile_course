// Test regresi Week 11: mengunci perilaku hasil optimasi performa supaya
// tidak kembali tanpa ketahuan. Angka frame time diukur di perangkat
// (integration_test/perf_test.dart); di sini yang dicek adalah jumlah
// rebuild dan pekerjaan yang dihindari, yang deterministik di mode debug.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/widgets.dart' as widgets show debugOnRebuildDirtyWidget;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/presentation/pages/assistant_page.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/notes/domain/entities/note.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/features/posts/domain/entities/cached_post.dart';
import 'package:week5_offline_notes/features/posts/domain/repositories/post_repository.dart';
import 'package:week5_offline_notes/features/posts/presentation/providers/posts_providers.dart';
import 'package:week5_offline_notes/features/settings/domain/repositories/prefs_repository.dart';
import 'package:week5_offline_notes/features/settings/presentation/providers/settings_providers.dart';
import 'package:week5_offline_notes/pages/home_page.dart';

import 'fakes/fake_assistant.dart';
import 'fakes/fake_note_repository.dart';

List<Note> _notes(int count) => [
  for (var i = 1; i <= count; i++)
    Note(
      id: i,
      title: 'Catatan $i',
      body: 'Isi $i',
      updatedAt: DateTime(2026, 12, 1).subtract(Duration(minutes: i)),
      dirty: i.isOdd,
    ),
];

/// Menghitung rebuild per tipe widget selama [body] berjalan.
Future<Map<String, int>> _countRebuilds(Future<void> Function() body) async {
  final counts = <String, int>{};
  final previous = widgets.debugOnRebuildDirtyWidget;
  widgets.debugOnRebuildDirtyWidget = (element, builtOnce) {
    final name = element.widget.runtimeType.toString();
    counts[name] = (counts[name] ?? 0) + 1;
  };
  try {
    await body();
  } finally {
    widgets.debugOnRebuildDirtyWidget = previous;
  }
  return counts;
}

/// Baca SQLite di perangkat butuh puluhan ms (73 ms untuk 2000 catatan di
/// BlueStacks). Tanpa jeda ini, refresh selesai sebelum frame berikutnya dan
/// masalah spinner/unmount tidak pernah terlihat di test.
class _SlowReadNoteRepository extends FakeNoteRepository {
  _SlowReadNoteRepository({super.items});

  @override
  Future<({List<Note> notes, Failure? failure})> fetchNotes() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    return super.fetchNotes();
  }
}

class _SlowAi implements AiRepository {
  @override
  Stream<String> streamReply(AiPrompt prompt) async* {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      yield 'kata$i ';
    }
  }
}

class _CountingPosts implements PostRepository {
  var loads = 0;

  @override
  Future<({List<CachedPost> posts, Failure? failure})> loadCacheFirst({
    required bool forceOffline,
    void Function(List<CachedPost>)? onRefreshed,
  }) async {
    loads++;
    return (
      posts: const [CachedPost(id: 1, title: 'Bacaan', body: 'Isi')],
      failure: null,
    );
  }
}

class _Prefs implements PrefsRepository {
  @override
  Future<({bool value, Failure? failure})> getDarkMode() async =>
      (value: false, failure: null);
  @override
  Future<({String? value, Failure? failure})> getLastOpened() async =>
      (value: null, failure: null);
  @override
  Future<Failure?> markOpenedNow() async => null;
  @override
  Future<Failure?> setDarkMode(bool value) async => null;
}

void main() {
  testWidgets('hapus catatan: daftar tetap tampil, scroll bertahan, '
      'chip dirty ikut berubah', (tester) async {
    final repo = _SlowReadNoteRepository(items: _notes(60));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [noteRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: NotesPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('30 dirty'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    final position = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position;
    final before = position.pixels;
    final tile = tester.widget<ListTile>(find.byType(ListTile).first);
    final title = (tile.title! as Text).data!;
    final deletedDirty = repo.items.firstWhere((n) => n.title == title).dirty;

    await tester.tap(find.byIcon(Icons.delete_outline).first);
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(
        find.byType(CircularProgressIndicator),
        findsNothing,
        reason: 'daftar tidak boleh diganti spinner saat refresh',
      );
    }
    await tester.pumpAndSettle();

    expect(find.text(title), findsNothing);
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position
          .pixels,
      closeTo(before, 1),
    );
    expect(find.text('${deletedDirty ? 29 : 30} dirty'), findsOneWidget);
  });

  testWidgets('streaming asisten hanya me-rebuild gelembung yang berubah', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noteRepositoryProvider.overrideWithValue(
            FakeNoteRepository(items: _notes(3)),
          ),
          apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository('k')),
          aiRepositoryProvider.overrideWithValue(_SlowAi()),
          assistantUsageRepositoryProvider.overrideWithValue(
            FakeUsageRepository(),
          ),
        ],
        child: const MaterialApp(home: AssistantPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ringkas catatan saya'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.textContaining('kata0'), findsOneWidget);

    final counts = await _countRebuilds(() async {
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
    });
    expect(find.textContaining('kata19'), findsOneWidget);

    // 19 potongan tersisa tiba selama penghitungan.
    expect(counts['ChatBubble'] ?? 0, inInclusiveRange(15, 22));
    expect(counts['AssistantPage'] ?? 0, lessThanOrEqualTo(1));
    expect(counts['_Composer'] ?? 0, lessThanOrEqualTo(1));
  });

  testWidgets('tab Bacaan baru memuat data saat pertama dibuka, '
      'lalu state-nya dipertahankan', (tester) async {
    final posts = _CountingPosts();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          noteRepositoryProvider.overrideWithValue(
            FakeNoteRepository(items: _notes(3)),
          ),
          postRepositoryProvider.overrideWithValue(posts),
          prefsRepositoryProvider.overrideWithValue(_Prefs()),
          apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository()),
          assistantUsageRepositoryProvider.overrideWithValue(
            FakeUsageRepository(),
          ),
        ],
        child: const MaterialApp(home: HomePage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(posts.loads, 0, reason: 'tab Bacaan belum dibuka');

    await tester.tap(find.text('Bacaan'));
    await tester.pumpAndSettle();
    expect(posts.loads, 1);
    expect(find.text('Bacaan Cache-first'), findsOneWidget);

    await tester.tap(find.text('Catatan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bacaan'));
    await tester.pumpAndSettle();
    expect(posts.loads, 1, reason: 'kembali ke tab tidak memuat ulang');
  });
}
