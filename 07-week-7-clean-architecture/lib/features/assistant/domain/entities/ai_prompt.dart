import 'chat_message.dart';

/// Prompt yang sudah aman dikirim: system instruction (persona, batas, dan
/// konteks catatan) serta percakapan, semuanya sudah melewati redaksi PII.
class AiPrompt {
  const AiPrompt({required this.system, required this.messages});

  final String system;
  final List<ChatMessage> messages;
}
