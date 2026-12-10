import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:week5_offline_notes/features/assistant/presentation/providers/assistant_providers.dart';
import 'package:week5_offline_notes/features/assistant/presentation/widgets/assistant_settings_section.dart';

import 'fakes/fake_assistant.dart';

void main() {
  testWidgets('simpan API key dari dialog: tidak crash, status tersimpan', (
    tester,
  ) async {
    final keys = FakeApiKeyRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiKeyRepositoryProvider.overrideWithValue(keys),
          assistantUsageRepositoryProvider.overrideWithValue(
            FakeUsageRepository(),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AssistantSettingsSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Belum diatur, ketuk untuk mengisi'), findsOneWidget);

    await tester.tap(find.text('API key Gemini'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  kunci-uji  ');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Tersimpan terenkripsi di perangkat'), findsOneWidget);
    expect(keys.value, 'kunci-uji');
  });
}
