import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app_providers.dart';
import '../../../../core/failures.dart';
import '../../../../core/format.dart';
import '../../../../core/telemetry/telemetry.dart';
import '../../../assistant/presentation/widgets/assistant_settings_section.dart';
import '../providers/settings_providers.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final darkMode = ref.watch(darkModeProvider);
    final lastOpened = ref.watch(lastOpenedProvider);
    final forceOffline = ref.watch(forceOfflineProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: ListView(
        children: [
          SwitchListTile(
            title: const Text('Tema gelap'),
            value: darkMode.value ?? false,
            onChanged: darkMode.isLoading
                ? null
                : (_) => ref.read(darkModeProvider.notifier).toggle(),
          ),
          if (darkMode.hasError)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(failureMessage(darkMode.error!)),
            ),
          SwitchListTile(
            title: const Text('Force offline'),
            subtitle: const Text('Demo offline tanpa mengubah Wi-Fi'),
            value: forceOffline,
            onChanged: (value) {
              ref.read(forceOfflineProvider.notifier).setValue(value);
            },
          ),
          ListTile(
            title: const Text('Terakhir dibuka'),
            subtitle: Text(
              lastOpened.when(
                loading: () => 'Memuat...',
                error: (error, stack) => 'Tidak dapat membaca waktu',
                data: formatLastOpened,
              ),
            ),
          ),
          const _TelemetryConsentTile(),
          const AssistantSettingsSection(),
          if (ref.watch(betaToolsEnabledProvider)) const _BetaToolsSection(),
        ],
      ),
    );
  }
}

/// Week 15 (OWASP M6, SEC-004): persetujuan telemetri, mati secara default.
class _TelemetryConsentTile extends ConsumerWidget {
  const _TelemetryConsentTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consent = ref.watch(telemetryConsentProvider);
    return SwitchListTile(
      key: const Key('telemetry-consent'),
      title: const Text('Kirim laporan crash & statistik'),
      subtitle: const Text(
        'Opsional. Hanya data teknis dan hasil sinkron, tanpa isi catatan.',
      ),
      value: consent.value ?? false,
      onChanged: consent.isLoading
          ? null
          : (value) => ref.read(telemetryConsentProvider.notifier).set(value),
    );
  }
}

/// Menu uji telemetri, hanya di kandidat beta (`--dart-define=BETA=true`).
/// Dipakai untuk memverifikasi Crashlytics sesuai Jobsheet 14.
class _BetaToolsSection extends ConsumerWidget {
  const _BetaToolsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final telemetry = ref.watch(telemetryProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(),
        const ListTile(
          title: Text('Uji beta'),
          subtitle: Text('Build $kGitSha. Tidak mengirim data catatan.'),
        ),
        ListTile(
          key: const Key('beta-nonfatal'),
          leading: const Icon(Icons.bug_report_outlined),
          title: const Text('Kirim error non-fatal uji'),
          onTap: () async {
            final messenger = ScaffoldMessenger.of(context);
            await telemetry.recordError(
              StateError('Error non-fatal uji dari menu beta'),
              StackTrace.current,
              reason: 'beta_test_nonfatal',
            );
            messenger.showSnackBar(
              const SnackBar(content: Text('Error uji dikirim ke Crashlytics')),
            );
          },
        ),
        ListTile(
          key: const Key('beta-crash'),
          leading: const Icon(Icons.warning_amber_outlined),
          title: const Text('Crash uji (fatal)'),
          subtitle: const Text(
            'Aplikasi akan tertutup. Buka lagi agar terkirim.',
          ),
          onTap: () async {
            final confirmed = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Tutup paksa aplikasi?'),
                content: const Text(
                  'Crash uji untuk Crashlytics. Laporan dikirim saat aplikasi '
                  'dibuka kembali.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Batal'),
                  ),
                  FilledButton(
                    key: const Key('beta-crash-confirm'),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Crash'),
                  ),
                ],
              ),
            );
            if (confirmed ?? false) telemetry.crashForTest();
          },
        ),
      ],
    );
  }
}
