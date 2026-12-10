enum ChatRole { user, model }

/// Asal jawaban asisten, ditampilkan agar pengguna tahu sumbernya.
enum ReplySource { ai, cache, offline }

class ChatMessage {
  const ChatMessage({
    required this.role,
    required this.text,
    this.source = ReplySource.ai,
    this.redacted = 0,
  });

  final ChatRole role;
  final String text;
  final ReplySource source;

  /// Jumlah data pribadi yang disamarkan sebelum pesan dikirim ke AI.
  final int redacted;

  ChatMessage copyWith({String? text, ReplySource? source}) => ChatMessage(
    role: role,
    text: text ?? this.text,
    source: source ?? this.source,
    redacted: redacted,
  );
}
