import '../../../../core/failures.dart';
import '../entities/note.dart';
import '../repositories/note_repository.dart';
import '../validators/note_title.dart';

class UpdateNote {
  const UpdateNote(this._repository);
  final NoteRepository _repository;

  /// Mengembalikan `null` bila berhasil. Judul kosong ditolak sebelum
  /// repository disentuh, sama seperti [AddNote].
  Future<Failure?> call(Note note) async {
    final invalid = validateNoteTitle(note.title);
    if (invalid != null) return invalid;
    return _repository.updateNote(
      Note(
        id: note.id,
        title: note.title.trim(),
        body: note.body.trim(),
        updatedAt: note.updatedAt,
        dirty: true,
      ),
    );
  }
}
