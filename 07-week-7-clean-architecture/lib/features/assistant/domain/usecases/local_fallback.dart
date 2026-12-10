import '../../../notes/domain/entities/note.dart';

/// Jawaban cadangan tanpa AI: cari catatan yang memuat kata dari pertanyaan.
String localFallbackAnswer(String question, List<Note> notes) {
  final words = question
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{N}]+', unicode: true))
      .where((w) => w.length >= 4)
      .toSet();
  final hits = notes
      .where((n) {
        final hay = '${n.title} ${n.body}'.toLowerCase();
        return words.any(hay.contains);
      })
      .take(3);
  if (hits.isEmpty) {
    return 'Asisten AI belum bisa dipakai, dan tidak ada catatan yang cocok '
        'dengan pertanyaan Anda.';
  }
  final titles = hits.map((n) => '"${n.title}"').join(', ');
  return 'Asisten AI belum bisa dipakai. Catatan yang mungkin terkait: '
      '$titles.';
}
