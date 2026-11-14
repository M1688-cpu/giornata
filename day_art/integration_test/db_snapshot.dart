// The tour runs against the owner's real database (shared sandbox). Take a
// snapshot of the user tables after launch and put them back afterwards,
// so favourites, notes, reading history and any slot rows a test writes
// (for example after switching to hourly rotation) leave no trace.

import 'package:sqflite/sqflite.dart';

class DbSnapshot {
  DbSnapshot._(this._db, this._rows);

  static const tables = ['favorites', 'notes', 'reading_history', 'daily_assignments'];

  final Database _db;
  final Map<String, List<Map<String, Object?>>> _rows;

  static Future<DbSnapshot> take(Database db) async =>
      DbSnapshot._(db, {for (final t in tables) t: await db.query(t)});

  Future<void> restore() => _db.transaction((tx) async {
        for (final t in tables) {
          await tx.delete(t);
          for (final r in _rows[t]!) {
            await tx.insert(t, r);
          }
        }
      });
}
