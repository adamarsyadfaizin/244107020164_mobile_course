// Driver untuk integration_test/perf_test.dart. Menulis ringkasan ke
// build/perf/<PERF_LABEL>.json: metrik, ringkasan frame per skenario, dan
// jumlah build widget dari timeline.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_driver/flutter_driver.dart';
import 'package:integration_test/integration_test_driver.dart';

/// Widget aplikasi yang build-nya dihitung dari timeline.
const _tracked = {
  'MyApp',
  'HomePage',
  'NotesPage',
  '_NotesBody',
  '_NotesList',
  'NoteTile',
  'NoteSearchField',
  'AssistantPage',
  '_MessageList',
  'ChatBubble',
  '_Composer',
  '_FailureBanner',
  'CachedPostsPage',
  'SettingsPage',
};

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    final label = Platform.environment['PERF_LABEL'] ?? 'run';
    final out = <String, Object?>{'label': label};
    for (final entry in data.entries) {
      final value = entry.value;
      if (entry.key.startsWith('timeline_') && value is Map<String, dynamic>) {
        final timeline = Timeline.fromJson(value);
        final counts = <String, int>{};
        for (final event in timeline.events ?? const <TimelineEvent>[]) {
          final name = event.name;
          if (name == null || !_tracked.contains(name)) continue;
          if (event.phase == 'B' || event.phase == 'X') {
            counts[name] = (counts[name] ?? 0) + 1;
          }
        }
        out['${entry.key}_builds'] = Map.fromEntries(
          counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value)),
        );
        await TimelineSummary.summarize(timeline).writeTimelineToFile(
          '${label}_${entry.key}',
          destinationDirectory: 'build/perf',
          pretty: false,
          includeSummary: false,
        );
      } else if (value is Map<String, dynamic> && entry.key != 'metrics') {
        // Ringkasan watchPerformance: buang daftar mentah per frame.
        out[entry.key] = Map.fromEntries(
          value.entries.where((e) => e.value is! List),
        );
      } else {
        out[entry.key] = value;
      }
    }
    Directory('build/perf').createSync(recursive: true);
    File('build/perf/$label.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(out));
    stdout.writeln('PERF written: build/perf/$label.json');
  },
);
