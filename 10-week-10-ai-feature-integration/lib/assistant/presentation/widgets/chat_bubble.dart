import 'package:flutter/material.dart';

import '../../domain/entities/chat_message.dart';

class ChatBubble extends StatelessWidget {
  const ChatBubble({super.key, required this.message, this.typing = false});

  final ChatMessage message;

  /// Jawaban model yang sedang di-stream dan belum ada teksnya.
  final bool typing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.role == ChatRole.user;
    final tags = [
      if (message.redacted > 0)
        '${message.redacted} data pribadi disamarkan sebelum dikirim',
      if (message.source == ReplySource.cache)
        'dari cache (tanpa panggilan API)',
      if (message.source == ReplySource.offline) 'jawaban lokal (tanpa AI)',
    ];
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Card(
          color: isUser ? scheme.primaryContainer : scheme.surfaceContainerHigh,
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (typing)
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox.square(
                        dimension: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Asisten mengetik…'),
                    ],
                  )
                else
                  SelectableText(message.text),
                for (final tag in tags)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      tag,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
