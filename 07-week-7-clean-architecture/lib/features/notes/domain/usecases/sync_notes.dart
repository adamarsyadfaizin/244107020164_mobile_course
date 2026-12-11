import '../../../../core/failures.dart';
import '../repositories/note_repository.dart';

/// Belum ada backend tulis (sejak Week 5): upload disimulasikan dengan jeda.
Future<void> simulatedUpload() =>
    Future<void>.delayed(const Duration(seconds: 1));

class SyncNotes {
  const SyncNotes(this._repository, {this.upload = simulatedUpload});
  final NoteRepository _repository;

  /// Pengiriman ke server. Bisa diganti di test (tanpa menunggu 1 detik, atau
  /// untuk mensimulasikan pengguna mengedit catatan selama upload).
  final Future<void> Function() upload;

  Future<({int count, Failure? failure})> call({
    required bool forceOffline,
  }) async {
    if (forceOffline) {
      return (
        count: 0,
        failure: const LocalFailure(
          'Mode offline aktif. Sinkronisasi ditunda.',
        ),
      );
    }
    // Diambil sebelum upload: hanya versi catatan sampai saat ini yang
    // dikirim. Editan selama upload harus tetap dirty (lihat test regresi).
    final cutoff = DateTime.now();
    final pending = await _repository.countDirty();
    if (pending.failure != null || pending.count == 0) return pending;

    await upload();
    final failure = await _repository.markSyncedUpTo(cutoff);
    return (count: failure == null ? pending.count : 0, failure: failure);
  }
}
