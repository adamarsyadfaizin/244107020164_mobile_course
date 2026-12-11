import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failures.dart';
import '../../domain/entities/chat_message.dart';
import '../providers/assistant_providers.dart';
import '../widgets/chat_bubble.dart';

class AssistantPage extends ConsumerWidget {
  const AssistantPage({super.key});

  @override
  // Hanya me-watch bagian state yang dipakai di sini. Potongan streaming
  // mengubah teks pesan terakhir saja, jadi halaman ini tidak ikut rebuild.
  Widget build(BuildContext context, WidgetRef ref) {
    final isEmpty = ref.watch(chatProvider.select((s) => s.messages.isEmpty));
    final failure = ref.watch(chatProvider.select((s) => s.failure));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Asisten Catatan'),
        actions: [
          IconButton(
            tooltip: 'Bersihkan percakapan',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: isEmpty
                ? null
                : () => ref.read(chatProvider.notifier).clear(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (failure != null) _FailureBanner(failure: failure),
          Expanded(child: isEmpty ? const _Intro() : const _MessageList()),
          const _Composer(),
        ],
      ),
    );
  }
}

class _MessageList extends ConsumerWidget {
  const _MessageList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuild hanya saat jumlah pesan berubah, bukan per potongan teks.
    final count = ref.watch(chatProvider.select((s) => s.messages.length));
    return ListView.builder(
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: count,
      itemBuilder: (context, index) => _MessageItem(index: count - 1 - index),
    );
  }
}

/// Satu gelembung yang me-watch pesannya sendiri. Pesan lama tetap instance
/// yang sama saat streaming, sehingga `select` tidak memicu rebuild-nya.
class _MessageItem extends ConsumerWidget {
  const _MessageItem({required this.index});

  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(
      chatProvider.select((s) {
        if (index >= s.messages.length) return null;
        final message = s.messages[index];
        final typing =
            s.streaming &&
            index == s.messages.length - 1 &&
            message.role == ChatRole.model &&
            message.text.isEmpty;
        return (message: message, typing: typing);
      }),
    );
    if (item == null) return const SizedBox.shrink();
    return ChatBubble(message: item.message, typing: item.typing);
  }
}

class _Intro extends ConsumerWidget {
  const _Intro();

  static const _suggestions = [
    'Ringkas catatan saya',
    'Apa saja yang perlu saya beli?',
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasKey = ref.watch(apiKeyStatusProvider).value ?? false;
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Icon(Icons.auto_awesome, size: 40),
        const SizedBox(height: 12),
        Text(
          'Tanya apa saja tentang catatan Anda.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        const Text(
          'Judul dan isi catatan dikirim ke Google Gemini setelah NIK, nomor '
          'telepon, dan email disamarkan. Jangan menulis data sensitif lain.',
          textAlign: TextAlign.center,
        ),
        if (!hasKey) ...[
          const SizedBox(height: 16),
          const Card(
            child: ListTile(
              leading: Icon(Icons.key_outlined),
              title: Text('API key belum diatur'),
              subtitle: Text('Buka tab Pengaturan > Asisten AI.'),
            ),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final s in _suggestions)
              ActionChip(
                label: Text(s),
                onPressed: () => ref.read(chatProvider.notifier).send(s),
              ),
          ],
        ),
      ],
    );
  }
}

class _FailureBanner extends ConsumerWidget {
  const _FailureBanner({required this.failure});

  final Failure failure;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final canRetry = failure is! MissingApiKeyFailure;
    return Card(
      color: Theme.of(context).colorScheme.errorContainer,
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: ListTile(
        leading: Icon(
          failure is MissingApiKeyFailure
              ? Icons.key_off_outlined
              : Icons.cloud_off_outlined,
        ),
        title: Text(failure.message),
        trailing: canRetry
            ? TextButton(
                onPressed: () => ref.read(chatProvider.notifier).retry(),
                child: const Text('Coba lagi'),
              )
            : null,
      ),
    );
  }
}

class _Composer extends ConsumerStatefulWidget {
  const _Composer();

  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text;
    if (text.trim().isEmpty) return;
    _controller.clear();
    ref.read(chatProvider.notifier).send(text);
  }

  @override
  Widget build(BuildContext context) {
    final streaming = ref.watch(chatProvider.select((s) => s.streaming));
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 8, 8),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _controller,
                enabled: !streaming,
                maxLength: 500,
                minLines: 1,
                maxLines: 3,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                decoration: const InputDecoration(
                  hintText: 'Tulis pertanyaan…',
                  counterText: '',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            const SizedBox(width: 4),
            streaming
                ? IconButton.filledTonal(
                    tooltip: 'Hentikan',
                    icon: const Icon(Icons.stop),
                    onPressed: () => ref.read(chatProvider.notifier).stop(),
                  )
                : IconButton.filled(
                    tooltip: 'Kirim',
                    icon: const Icon(Icons.send),
                    onPressed: _send,
                  ),
          ],
        ),
      ),
    );
  }
}
