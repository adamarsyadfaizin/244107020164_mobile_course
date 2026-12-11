import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

Future<Database> openNotesDb({String fileName = 'offline_notes.db'}) async {
  final dir = await getDatabasesPath();
  return openDatabase(
    p.join(dir, fileName),
    version: 1,
    onCreate: createNotesSchema,
  );
}

/// Skema database. Dipisah agar test repository memakai skema yang sama
/// persis di SQLite in-memory (sqflite_common_ffi), bukan salinan.
Future<void> createNotesSchema(Database db, int version) async {
  await db.execute('''
        CREATE TABLE notes(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          body TEXT NOT NULL DEFAULT '',
          updated_at TEXT NOT NULL,
          dirty INTEGER NOT NULL DEFAULT 0
        )
      ''');
  await db.execute('''
        CREATE TABLE cached_posts(
          id INTEGER PRIMARY KEY,
          payload TEXT NOT NULL,
          cached_at TEXT NOT NULL
        )
      ''');
}
