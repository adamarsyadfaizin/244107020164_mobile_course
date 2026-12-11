"""Uji mutasi kecil: setiap mutasi = bug yang sengaja disisipkan ke lib/.
Test yang ditunjuk HARUS gagal; bila lulus, test itu placebo."""
import subprocess, sys
R='lib/features/notes/data/repositories/note_repository_impl.dart'
M=[
 ('urutan daftar terbalik', R, "orderBy: 'updated_at DESC'", "orderBy: 'updated_at ASC'", 'test/note_repository_impl_test.dart'),
 ('countDirty menghitung yang salah', R, "WHERE dirty = 1'", "WHERE dirty = 0'", 'test/note_repository_impl_test.dart'),
 ('error DB ditelan jadi daftar kosong', R, "notes: const <Note>[],\n        failure: const LocalFailure('Gagal membaca catatan lokal.'),", "notes: const <Note>[],\n        failure: null,", 'test/note_repository_impl_test.dart'),
 ('sync menandai semua (bug lost update)', R, "where: 'dirty = 1 AND updated_at <= ?',\n        whereArgs: [cutoff.toIso8601String()],", "where: 'dirty = 1',", 'test/sync_notes_test.dart'),
 ('mode offline diabaikan', 'lib/features/notes/domain/usecases/sync_notes.dart', 'if (forceOffline) {', 'if (false) {', 'test/sync_notes_test.dart'),
 ('validasi tanpa trim', 'lib/features/notes/domain/validators/note_title.dart', 'title.trim().isEmpty', 'title.isEmpty', 'test/validate_note_test.dart'),
 ('chip jadi 0 saat sync gagal', 'lib/features/notes/presentation/pages/notes_page.dart', 'final dirtyCount = ref.watch(notesSyncProvider).value ?? 0;', 'final s = ref.watch(notesSyncProvider);\n    final dirtyCount = s.hasError ? 0 : (s.value ?? 0);', 'test/notes_page_widget_test.dart'),
 ('hapus gagal tanpa pesan', 'lib/features/notes/presentation/pages/notes_page.dart', 'messenger.showSnackBar(SnackBar(content: Text(failure.message)));', '', 'test/notes_page_widget_test.dart'),
 ('sinkron ganda tidak ditolak notifier', 'lib/features/notes/presentation/providers/notes_providers.dart', "if (ref.read(notesSyncingProvider)) {", 'if (false) {', 'test/notes_page_widget_test.dart'),
 ('tombol sinkron tidak dinonaktifkan', 'lib/features/notes/presentation/pages/notes_page.dart', 'onPressed: syncing\n          ? null\n          :', 'onPressed:', 'test/notes_page_widget_test.dart'),
 ('status sinkron tidak di-reset saat gagal', 'lib/features/notes/presentation/providers/notes_providers.dart', '    } finally {\n      syncing.set(false);\n    }', '    } finally {}', 'test/notes_page_widget_test.dart'),
 ('sync tidak me-refresh chip', 'lib/features/notes/presentation/providers/notes_providers.dart', 'state = AsyncData(pending.count);', '', 'test/notes_page_widget_test.dart'),
]
ok=True
for name,f,a,b,t in M:
    src=open(f,encoding='utf-8').read()
    assert src.count(a)==1,(name,src.count(a))
    open(f,'w',encoding='utf-8').write(src.replace(a,b))
    try:
        r=subprocess.run(['flutter','test',t],capture_output=True,text=True,shell=True,encoding='utf-8',errors='replace')
    finally:
        open(f,'w',encoding='utf-8').write(src)
    failed=[l.split(': ',1)[-1].replace(' [E]','') for l in r.stdout.splitlines() if l.endswith('[E]')]
    status='TERTANGKAP' if r.returncode!=0 else 'LOLOS (placebo!)'
    ok&=r.returncode!=0
    print(f'- {name}: {status} oleh {t}')
    for x in sorted(set(failed))[:3]: print(f'    gagal: {x}')
print('SEMUA MUTASI TERTANGKAP' if ok else 'ADA MUTASI YANG LOLOS')
