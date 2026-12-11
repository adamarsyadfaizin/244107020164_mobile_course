// Entrypoint untuk sesi Flutter DevTools (screenshot flame chart/memori):
//
//   flutter run --profile -d <device> -t integration_test/devtools_app.dart
//
// Aplikasi asli dengan 2000 catatan di perf_notes.db (data pengguna di
// offline_notes.db tidak tersentuh) dan AI palsu yang streaming 60 potongan,
// supaya skenario yang sama dengan harness bisa direkam manual di DevTools.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sqflite/sqflite.dart';
import 'package:week5_offline_notes/data/local/db.dart';
import 'package:week5_offline_notes/features/assistant/domain/entities/ai_prompt.dart';
import 'package:week5_offline_notes/features/assistant/domain/repositories/ai_repository.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/notes/data/repositories/note_repository_impl.dart';
import 'package:week5_offline_notes/features/notes/presentation/providers/notes_providers.dart';
import 'package:week5_offline_notes/main.dart';

import '../test/fakes/fake_assistant.dart';

// Sama dengan harness (perf_test.dart), sengaja tidak di-import agar
// flutter_test/integration_test tidak ikut ke build aplikasi.
const perfDbName = 'perf_notes.db';
const noteCount = 2000;

class _StreamingAi implements AiRepository {
  @override
  Stream<String> streamReply(AiPrompt prompt) async* {
    for (var i = 0; i < 60; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 30));
      yield 'kata$i ';
    }
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getDatabasesPath();
  await deleteDatabase('$dir/$perfDbName');
  final db = await openNotesDb(fileName: perfDbName);
  final now = DateTime(2026, 12, 11, 9);
  final batch = db.batch();
  for (var i = 0; i < noteCount; i++) {
    final n = i.toString().padLeft(4, '0');
    batch.insert('notes', {
      'title': 'Catatan $n',
      'body': 'Isi catatan nomor $n untuk sesi DevTools.',
      'updated_at': now.subtract(Duration(minutes: i)).toIso8601String(),
      'dirty': i % 7 == 0 ? 1 : 0,
    });
  }
  await batch.commit(noResult: true);
  runApp(
    ProviderScope(
      overrides: [
        noteRepositoryProvider.overrideWithValue(
          NoteRepositoryImpl(() => openNotesDb(fileName: perfDbName)),
        ),
        apiKeyRepositoryProvider.overrideWithValue(FakeApiKeyRepository('k')),
        aiRepositoryProvider.overrideWithValue(_StreamingAi()),
        assistantUsageRepositoryProvider.overrideWithValue(
          FakeUsageRepository(),
        ),
      ],
      child: const MyApp(),
    ),
  );
}
