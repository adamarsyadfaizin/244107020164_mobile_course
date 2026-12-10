import '../entities/note.dart';

/// Menyaring catatan berdasarkan judul, tidak peka huruf besar/kecil.
/// Query kosong (atau hanya spasi) mengembalikan semua catatan.
List<Note> filterNotesByTitle(List<Note> notes, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return notes;
  return notes.where((n) => n.title.toLowerCase().contains(q)).toList();
}
