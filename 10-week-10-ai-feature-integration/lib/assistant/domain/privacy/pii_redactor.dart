/// Menyamarkan data pribadi sebelum teks dikirim ke layanan AI.
///
/// Urutan penting: email dulu (bisa memuat angka), lalu NIK 16 digit, lalu
/// nomor ponsel Indonesia (08…, 628…, +628…, boleh dengan spasi/strip).
final _rules = <(RegExp, String)>[
  (RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+'), '[EMAIL]'),
  (RegExp(r'(?<!\d)\d{16}(?!\d)'), '[NIK]'),
  (RegExp(r'(?<![\d+])(?:\+62|62|0)8\d(?:[ -]?\d){7,10}(?!\d)'), '[TELEPON]'),
];

typedef Redaction = ({String text, int count});

Redaction redactPii(String input) {
  var text = input;
  var count = 0;
  for (final (pattern, label) in _rules) {
    text = text.replaceAllMapped(pattern, (_) {
      count++;
      return label;
    });
  }
  return (text: text, count: count);
}
