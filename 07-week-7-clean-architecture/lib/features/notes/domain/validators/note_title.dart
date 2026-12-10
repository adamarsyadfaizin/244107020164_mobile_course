import '../../../../core/failures.dart';

/// Satu-satunya sumber aturan judul catatan, dipakai oleh [AddNote] dan
/// [UpdateNote]. Murni Dart agar bisa diuji tanpa widget atau database.
ValidationFailure? validateNoteTitle(String title) {
  if (title.trim().isEmpty) {
    return const ValidationFailure('Judul catatan harus diisi.');
  }
  return null;
}
