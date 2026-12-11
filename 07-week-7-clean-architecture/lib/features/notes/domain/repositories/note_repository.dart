import '../../../../core/failures.dart';
import '../entities/note.dart';

abstract class NoteRepository {
  Future<({List<Note> notes, Failure? failure})> fetchNotes();
  Future<({Note? note, Failure? failure})> fetchNote(int id);
  Future<({Note? note, Failure? failure})> addNote({
    required String title,
    String body = '',
  });
  Future<Failure?> updateNote(Note note);
  Future<Failure?> deleteNote(int id);
  Future<({int count, Failure? failure})> countDirty();

  /// Menandai tersinkron catatan dirty yang terakhir diubah paling lambat
  /// [cutoff]. Catatan yang diedit setelah [cutoff] (misalnya selama upload)
  /// tetap dirty agar ikut sinkronisasi berikutnya.
  Future<Failure?> markSyncedUpTo(DateTime cutoff);
}
