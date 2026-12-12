import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:sqflite/sqflite.dart';
import '../domain/entry.dart';

class LocalStore {
  LocalStore({DatabaseFactory? factory, this.location})
    : factory = factory ?? databaseFactory;
  final DatabaseFactory factory;
  final String? location;
  Future<Database>? _pending;
  Future<Database> get db async {
    try {
      return await (_pending ??= _open());
    } catch (_) {
      _pending = null;
      rethrow;
    }
  }

  Future<Database> _open() async => factory.openDatabase(
    location ?? path.join(await factory.getDatabasesPath(), 'studymate.db'),
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) async {
        await db.execute(
          'CREATE TABLE entries(id TEXT PRIMARY KEY,kind TEXT NOT NULL,data TEXT NOT NULL,version INTEGER NOT NULL,deleted INTEGER NOT NULL,dirty INTEGER NOT NULL,mutation_id TEXT NOT NULL,revision INTEGER NOT NULL,conflict TEXT)',
        );
        await db.execute(
          'CREATE TABLE settings(key TEXT PRIMARY KEY,value TEXT NOT NULL)',
        );
      },
    ),
  );
  Future<List<StudyEntry>> all() async =>
      (await (await db).query('entries')).map(StudyEntry.row).toList();
  Future<String?> setting(String key) async {
    final rows = await (await db).query(
      'settings',
      where: 'key=?',
      whereArgs: [key],
    );
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setSetting(String key, String value) async => (await db).insert(
    'settings',
    {'key': key, 'value': value},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<void> save(
    String kind,
    Map<String, dynamic> data, {
    StudyEntry? original,
    bool deleted = false,
  }) async {
    final database = await db;
    await database.transaction((tx) async {
      StudyEntry? current;
      if (original != null) {
        final rows = await tx.query(
          'entries',
          where: 'id=?',
          whereArgs: [original.id],
        );
        if (rows.isNotEmpty) current = StudyEntry.row(rows.single);
        if (current == null || current.revision != original.revision) {
          throw StateError(
            'This record changed while you were editing. Keep your draft and reopen the latest record.',
          );
        }
        if (current.conflict != null) {
          throw StateError(
            'Resolve this record’s sync conflict before editing it.',
          );
        }
      }
      final next = StudyEntry(
        id: current?.id ?? newId(),
        kind: kind,
        data: data,
        version: current?.version ?? 0,
        deleted: deleted,
        dirty: true,
        mutationId: newId(),
        revision: (current?.revision ?? 0) + 1,
      );
      await tx.insert(
        'entries',
        next.row(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> acknowledge(StudyEntry sent, StudyEntry remote) async {
    final database = await db;
    await database.transaction((tx) async {
      final rows = await tx.query(
        'entries',
        where: 'id=?',
        whereArgs: [sent.id],
      );
      if (rows.isEmpty) return;
      final current = StudyEntry.row(rows.single);
      // A late response must never discard a newer local mutation.
      final unchanged = current.mutationId == sent.mutationId;
      final next = StudyEntry(
        id: current.id,
        kind: current.kind,
        data: unchanged ? remote.data : current.data,
        version: remote.version,
        deleted: unchanged ? remote.deleted : current.deleted,
        dirty: !unchanged,
        mutationId: unchanged ? '' : current.mutationId,
        revision: current.revision,
        conflict: unchanged ? null : current.conflict,
      );
      await tx.insert(
        'entries',
        next.row(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  Future<void> conflict(StudyEntry local, StudyEntry remote) async =>
      (await db).update(
        'entries',
        {'conflict': jsonEncode(remote.wire())},
        where: 'id=?',
        whereArgs: [local.id],
      );
  Future<void> merge(List<StudyEntry> remote, int cursor) async {
    await (await db).transaction((tx) async {
      for (final r in remote) {
        final rows = await tx.query(
          'entries',
          where: 'id=?',
          whereArgs: [r.id],
        );
        final local = rows.isEmpty ? null : StudyEntry.row(rows.single);
        if (local != null && local.dirty) {
          if (r.version != local.version) {
            await tx.update(
              'entries',
              {'conflict': jsonEncode(r.wire())},
              where: 'id=?',
              whereArgs: [r.id],
            );
          }
        } else if (local == null ||
            r.version != local.version ||
            r.deleted != local.deleted) {
          final next = StudyEntry(
            id: r.id,
            kind: r.kind,
            data: r.data,
            version: r.version,
            deleted: r.deleted,
            revision: (local?.revision ?? 0) + 1,
          );
          await tx.insert(
            'entries',
            next.row(),
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
      await tx.insert('settings', {
        'key': 'cursor',
        'value': '$cursor',
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  Future<void> resolve(StudyEntry local, {required bool keepLocal}) async {
    if (local.conflict == null) return;
    final remote = StudyEntry.remote(local.conflict!);
    final next = StudyEntry(
      id: local.id,
      kind: local.kind,
      data: keepLocal ? local.data : remote.data,
      version: remote.version,
      deleted: keepLocal ? local.deleted : remote.deleted,
      dirty: keepLocal,
      mutationId: keepLocal ? newId() : '',
      revision: local.revision + 1,
    );
    await (await db).update(
      'entries',
      next.row(),
      where: 'id=?',
      whereArgs: [local.id],
    );
  }

  Future<void> close() async {
    if (_pending != null) {
      await (await _pending!).close();
      _pending = null;
    }
  }
}
