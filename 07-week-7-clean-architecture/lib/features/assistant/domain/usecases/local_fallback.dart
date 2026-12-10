import '../../../notes/domain/entities/note.dart';

/// Kata umum yang tidak membantu mencari catatan.
const _stopwords = {
  'yang',
  'saja',
  'saya',
  'untuk',
  'dengan',
  'dari',
  'pada',
  'ini',
  'itu',
  'ada',
  'apa',
  'apakah',
  'bisa',
  'perlu',
  'harus',
  'akan',
  'sudah',
  'tolong',
  'berapa',
  'kapan',
  'mana',
  'siapa',
  'bagaimana',
  'catatan',
  'ringkas',
};

final _wordPattern = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

Set<String> _words(String text) => text
    .toLowerCase()
    .split(_wordPattern)
    .where((w) => w.length >= 4 && !_stopwords.contains(w))
    .toSet();

/// Kecocokan longgar: kata sama, atau berbagi 3 huruf awal (mis. "beli" dan
/// "belanja"). Cukup untuk jawaban cadangan, bukan pengganti AI.
bool _similar(String a, String b) =>
    a == b || a.substring(0, 3) == b.substring(0, 3);

/// Jawaban cadangan tanpa AI: cari catatan yang memuat kata dari pertanyaan.
String localFallbackAnswer(String question, List<Note> notes) {
  final asked = _words(question);
  final hits = notes
      .where((n) {
        final words = _words('${n.title} ${n.body}');
        return asked.any((q) => words.any((w) => _similar(q, w)));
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
