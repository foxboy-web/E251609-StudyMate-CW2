// Run against a temporary backend on port 8765; see docs/TESTING.md.
import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studymate/data/api.dart';
import 'package:studymate/data/local_store.dart';
import 'package:studymate/data/repository.dart';

void main() {
  sqfliteFfiInit();
  if (Platform.isLinux) {
    open.overrideFor(
      OperatingSystem.linux,
      () => DynamicLibrary.open('libsqlite3.so.0'),
    );
  }
  test(
    'Two SQLite clients perform CRUD, offline queueing and conflict resolution over real HTTP',
    () async {
      final temp = await Directory.systemTemp.createTemp(
        'studymate_real_http_',
      );
      final a = LocalStore(
        factory: databaseFactoryFfiNoIsolate,
        location: '${temp.path}/a.db',
      );
      final b = LocalStore(
        factory: databaseFactoryFfiNoIsolate,
        location: '${temp.path}/b.db',
      );
      final ra = StudyRepository(a), rb = StudyRepository(b);
      final api = RestApi('http://127.0.0.1:8765', 'studymate-test');
      try {
        await ra.save('subject', {
          'title': 'Original',
          'color': 'blue',
          'goal': 90,
        });
        expect((await ra.all()).single.dirty, isTrue);
        await a.close(); // Offline work survives a local database restart.
        await ra.sync(api);
        await rb.sync(api);
        expect((await rb.all()).single.title, 'Original');
        var ea = (await ra.all()).single, eb = (await rb.all()).single;
        await ra.save('subject', {
          ...ea.data,
          'title': 'Device A',
        }, original: ea);
        await rb.save('subject', {
          ...eb.data,
          'title': 'Device B',
        }, original: eb);
        await ra.sync(api);
        await rb.sync(api);
        eb = (await rb.all()).single;
        expect(eb.conflict, isNotNull);
        expect(eb.title, 'Device B');
        await b.resolve(eb, keepLocal: true);
        await rb.sync(api);
        await ra.sync(api);
        ea = (await ra.all()).single;
        expect(ea.title, 'Device B');
        expect(ea.version, 3);
        await ra.save('subject', ea.data, original: ea, deleted: true);
        await ra.sync(api);
        await rb.sync(api);
        expect((await rb.all()).single.deleted, isTrue);
      } finally {
        api.close();
        await a.close();
        await b.close();
        await temp.delete(recursive: true);
      }
    },
  );
}
