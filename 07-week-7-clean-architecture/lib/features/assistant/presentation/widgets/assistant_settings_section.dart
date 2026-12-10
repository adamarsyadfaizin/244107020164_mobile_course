import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/gemini/gemini_api.dart';
import '../../domain/usecases/ask_assistant.dart';
import '../providers/assistant_providers.dart';

/// Bagian "Asisten AI" di Pengaturan: atur/hapus API key dan lihat kuota.
class AssistantSettingsSection extends ConsumerWidget {
  const AssistantSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasKey = ref.watch(apiKeyStatusProvider);
    final used = ref.watch(usageTodayProvider).value ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            'Asisten AI',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: const Text('API key Gemini'),
          subtitle: Text(
            hasKey.when(
              loading: () => 'Memeriksa…',
              error: (_, _) => 'Tidak dapat membaca penyimpanan aman',
              data: (ok) => ok
                  ? 'Tersimpan terenkripsi di perangkat'
                  : 'Belum diatur, ketuk untuk mengisi',
            ),
          ),
          onTap: () => _editKey(context, ref),
          trailing: (hasKey.value ?? false)
              ? IconButton(
                  tooltip: 'Hapus API key',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () =>
                      ref.read(apiKeyStatusProvider.notifier).delete(),
                )
              : null,
        ),
        ListTile(
          leading: const Icon(Icons.speed_outlined),
          title: const Text('Pemakaian hari ini'),
          subtitle: Text(
            '$used dari $dailyRequestLimit pertanyaan · model $geminiModel',
          ),
        ),
      ],
    );
  }

  Future<void> _editKey(BuildContext context, WidgetRef ref) async {
    final key = await showDialog<String>(
      context: context,
      builder: (_) => const _ApiKeyDialog(),
    );
    if (key == null || key.isEmpty) return;
    await ref.read(apiKeyStatusProvider.notifier).save(key);
  }
}

/// Dialog memiliki controller-nya sendiri dan membuangnya di [State.dispose],
/// yaitu setelah animasi tutup selesai. Membuang controller tepat setelah
/// `showDialog` kembali membuat aplikasi crash (`_dependents.isEmpty`).
class _ApiKeyDialog extends StatefulWidget {
  const _ApiKeyDialog();

  @override
  State<_ApiKeyDialog> createState() => _ApiKeyDialogState();
}

class _ApiKeyDialogState extends State<_ApiKeyDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('API key Gemini'),
    content: TextField(
      controller: _controller,
      obscureText: true,
      autocorrect: false,
      enableSuggestions: false,
      decoration: const InputDecoration(
        labelText: 'Tempel key dari Google AI Studio',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('Simpan'),
      ),
    ],
  );
}
