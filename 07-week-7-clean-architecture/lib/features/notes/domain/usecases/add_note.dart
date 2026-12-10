import '../../../../core/failures.dart';
import '../entities/note.dart';
import '../repositories/note_repository.dart';
import '../validators/note_title.dart';

class AddNote {
  const AddNote(this._repository);
  final NoteRepository _repository;

  Future<({Note? note, Failure? failure})> call({
    required String title,
    String body = '',
  }) async {
    final invalid = validateNoteTitle(title);
    if (invalid != null) return (note: null, failure: invalid);
    return _repository.addNote(title: title.trim(), body: body.trim());
  }
}
