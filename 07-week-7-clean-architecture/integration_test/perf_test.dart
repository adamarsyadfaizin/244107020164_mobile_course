// Harness profiling Week 11. Jalankan dalam mode profile di perangkat:
//
//   flutter drive --profile -d <device> \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/perf_test.dart
//
// Skenario identik untuk "before" dan "after": 2000 catatan di database
// terpisah (perf_notes.db), sehingga catatan asli pengguna tidak tersentuh.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:sqflite/sqflite.dart';
import 'package:week5_offline_notes/data/local/db.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/core/failures.dart';
import 'package:week5_offline_notes/features/notes/data/repositories/note_repository_impl.dart';
import 'package:week5_offline_notes/features/posts/data/repositories/post_repository_impl.dart';
import 'package:week5_offline_notes/features/posts/domain/entities/cached_post.dart';
import 'package:week5_offline_notes/features/posts/domain/repositories/post_repository.dart';
import 'package:week5_offline_notes/features/posts/presentation/providers/posts_providers.dart';
import 'package:week5_offline_notes/features/notes/presentation/pages/notes_page.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/features/notes/presentation/widgets/note_tile.dart';
import 'package:week5_offline_notes/main.dart';

import '../test/fakes/fake_assistant.dart';

const perfDbName = 'perf_notes.db';
const noteCount = 2000;
const _topics = [
  'belanja mingguan',
  'tugas kuliah',
  'rapat organisasi',
  'ide aplikasi',
  'resep masakan',
  'jadwal olahraga',
  'daftar bacaan',
  'catatan kajian',
];

/// AI palsu yang meniru streaming: 60 potongan, satu tiap 30 ms.
class _StreamingAi implements AiRepository {
  @override
  Stream<String> streamReply(AiPrompt prompt) async* {
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      yield 'kata$i ';
    }
  }
}

/// Membungkus repository Bacaan asli untuk menghitung berapa kali datanya
/// dimuat (baca DB + request jaringan di latar belakang).
class _CountingPostRepository implements PostRepository {
  _CountingPostRepository(this._inner);

  final PostRepository _inner;
  var loads = 0;

  @override
  Future<({List<CachedPost> posts, Failure? failure})> loadCacheFirst({
    required bool forceOffline,
    void Function(List<CachedPost>)? onRefreshed,
  }) {
    loads++;
    return _inner.loadCacheFirst(
      forceOffline: forceOffline,
      onRefreshed: onRefreshed,
    );
  }
}

Future<void> _seed() async {
  final dir = await getDatabasesPath();
  await deleteDatabase('$dir/$perfDbName');
  final db = await openNotesDb(fileName: perfDbName);
  final now = DateTime(2026, 12, 11, 9);
  final batch = db.batch();
  for (var i = 0; i < noteCount; i++) {
    final n = i.toString().padLeft(4, '0');
    batch.insert('notes', {
      'title': 'Catatan $n ${_topics[i % _topics.length]}',
      'body':
          'Isi catatan nomor $n tentang ${_topics[(i * 3) % _topics.length]}. '
          'Teks cukup panjang agar baris subjudul terpotong seperti data asli.',
      'updated_at': now.subtract(Duration(minutes: i)).toIso8601String(),
      'dirty': i % 7 == 0 ? 1 : 0,
    });
  }
  await batch.commit(noResult: true);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 20),
}) async {
  final sw = Stopwatch()..start();
  while (!done()) {
    if (sw.elapsed > timeout) fail('Timeout menunggu kondisi');
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Future<void> _settleFrames(WidgetTester tester, [int frames = 60]) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder get _notesScrollable => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

double _offset(WidgetTester tester) =>
    tester.state<ScrollableState>(_notesScrollable.first).position.pixels;

/// Mengetik [text] huruf demi huruf (~100 ms per huruf) lewat jalur yang
/// sama dengan `onChanged` kolom cari. `enterText` tidak sampai ke
/// TextField di binding integration live (terbukti: hasil tidak terfilter).
Future<void> _typeQuery(WidgetTester tester, String text) async {
  final container = ProviderScope.containerOf(
    tester.element(find.byType(NotesPage)),
  );
  final query = container.read(notesQueryProvider.notifier);
  if (text.isEmpty) {
    query.set('');
    await _settleFrames(tester, 30);
    return;
  }
  for (var i = 1; i <= text.length; i++) {
    query.set(text.substring(0, i));
    await _settleFrames(tester, 6);
  }
}

/// Menekan tombol hapus pertama yang terlihat lewat callback yang sama
/// dengan ketukan pengguna. Error async dari callback dicatat ke [errors].
void _tapDelete(WidgetTester tester, List<String> errors) {
  final button = tester.widget<IconButton>(
    find.widgetWithIcon(IconButton, Icons.delete_outline).first,
  );
  runZonedGuarded(
    () => button.onPressed!(),
    (error, _) => errors.add(error.toString().split('\n').first),
  );
}

int _rssMb() => ProcessInfo.currentRss ~/ (1024 * 1024);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  final posts = _CountingPostRepository(PostRepositoryImpl(openNotesDb));

  Widget app() => ProviderScope(
    overrides: [
      postRepositoryProvider.overrideWithValue(posts),
      noteRepositoryProvider.overrideWithValue(
        NoteRepositoryImpl(() => openNotesDb(fileName: perfDbName)),
      ),
      apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository('k')),
      aiRepositoryProvider.overrideWithValue(_StreamingAi()),
      assistantUsageRepositoryProvider.overrideWithValue(FakeUsageRepository()),
    ],
    child: const MyApp(),
  );

  // Exception yang tidak tertangkap dicatat ke laporan (bukan menggagalkan
  // run), agar baseline kode lama tetap terukur dan bug-nya terdokumentasi.
  final uncaught = <String>[];
  reportTestException = (details, description) =>
      uncaught.add(details.exceptionAsString().split('\n').first);

  testWidgets('skenario performa', (tester) async {
    await _seed();
    final report = <String, Object?>{'note_count': noteCount};
    binding.reportData = {'metrics': report};
    // Dipasang sejak awal: run yang terhenti di tengah tetap terlihat errornya.
    report['uncaught_errors'] = uncaught;
    report['completed'] = false;
    report['rss_mb_start'] = _rssMb();

    // 0. Diagnosis lapisan data (kode produksi, tanpa UI).
    final repo = NoteRepositoryImpl(() => openNotesDb(fileName: perfDbName));
    await openNotesDb(fileName: perfDbName);
    final open = Stopwatch()..start();
    for (var i = 0; i < 10; i++) {
      await openNotesDb(fileName: perfDbName);
    }
    report['db_open_call_ms_avg'] = open.elapsedMicroseconds / 10 / 1000;
    final fetch = Stopwatch()..start();
    for (var i = 0; i < 3; i++) {
      await repo.fetchNotes();
    }
    report['repo_fetch_all_ms_avg'] = fetch.elapsedMilliseconds / 3;

    // 1. Startup: dari pumpWidget sampai NoteTile pertama tampil.
    final startup = Stopwatch()..start();
    await tester.pumpWidget(app());
    await _pumpUntil(tester, () => find.byType(NoteTile).evaluate().isNotEmpty);
    report['startup_to_list_ms'] = startup.elapsedMilliseconds;
    await _settleFrames(tester);
    report['posts_loads_at_startup'] = posts.loads;

    // 2. Scroll cepat ke bawah lalu kembali ke atas.
    await binding.watchPerformance(() async {
      for (var i = 0; i < 4; i++) {
        await tester.fling(
          _notesScrollable.first,
          const Offset(0, -2500),
          6000,
        );
        await _settleFrames(tester, 45);
      }
      for (var i = 0; i < 4; i++) {
        await tester.fling(_notesScrollable.first, const Offset(0, 2500), 6000);
        await _settleFrames(tester, 45);
      }
    }, reportKey: 'scroll');
    report['rss_mb_after_scroll'] = _rssMb();

    // 3. Mengetik di kolom cari, satu huruf tiap ~100 ms.
    const query = 'catatan 19';
    await binding.watchPerformance(() async {
      await _typeQuery(tester, query);
      report['search_tiles_after_query'] = find
          .byType(NoteTile)
          .evaluate()
          .length;
      report['search_first_title'] = tester
          .widget<NoteTile>(find.byType(NoteTile).first)
          .note
          .title;
      await _typeQuery(tester, '');
    }, reportKey: 'search');

    // 4. Hapus catatan di tengah daftar: waktu sampai daftar diperbarui dan
    //    apakah posisi scroll bertahan.
    await tester.drag(_notesScrollable.first, const Offset(0, -1500));
    await _settleFrames(tester, 40);
    final before = _offset(tester);
    final firstTitle = (tester.widget<NoteTile>(find.byType(NoteTile).first))
        .note
        .title;
    var sawSpinner = false;
    await binding.watchPerformance(() async {
      final del = Stopwatch()..start();
      _tapDelete(tester, uncaught);
      await _pumpUntil(tester, () {
        if (find.byType(CircularProgressIndicator).evaluate().isNotEmpty) {
          sawSpinner = true;
        }
        return find.text(firstTitle).evaluate().isEmpty &&
            find.byType(NoteTile).evaluate().isNotEmpty;
      });
      report['delete_to_updated_ms'] = del.elapsedMilliseconds;
      await _settleFrames(tester, 30);
    }, reportKey: 'delete');
    report['delete_offset_before'] = before.round();
    report['delete_offset_after'] = _offset(tester).round();
    report['delete_showed_spinner'] = sawSpinner;

    // 5. Buka detail lalu kembali, 5 kali (cek memori dan frame).
    await binding.watchPerformance(() async {
      for (var i = 0; i < 5; i++) {
        // Tile pertama yang benar-benar terlihat (bukan di cache extent).
        await tester.tap(find.byType(NoteTile).hitTestable().first);
        await _pumpUntil(
          tester,
          () => find.text('Simpan perubahan').evaluate().isNotEmpty,
        );
        await _settleFrames(tester, 20);
        await tester.pageBack();
        await _settleFrames(tester, 30);
      }
    }, reportKey: 'detail_nav');
    report['rss_mb_after_nav'] = _rssMb();

    // 6. Hitung build widget per skenario (timeline, mode profile).
    debugProfileBuildsEnabled = true;
    await binding.traceAction(() async {
      await _typeQuery(tester, query);
      await _typeQuery(tester, '');
    }, reportKey: 'timeline_search');
    await binding.traceAction(() async {
      _tapDelete(tester, uncaught);
      await _settleFrames(tester, 60);
    }, reportKey: 'timeline_delete');
    await binding.traceAction(() async {
      await tester.tap(find.text('Asisten'));
      await _settleFrames(tester, 20);
      await tester.tap(find.text('Ringkas catatan saya'));
      await _pumpUntil(
        tester,
        () => find.textContaining('kata59').evaluate().isNotEmpty,
      );
      await _settleFrames(tester, 20);
    }, reportKey: 'timeline_assistant');
    debugProfileBuildsEnabled = false;

    report['rss_mb_end'] = _rssMb();
    report['completed'] = true;
  });
}
