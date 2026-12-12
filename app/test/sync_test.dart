import 'dart:ffi';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/open.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:studymate/data/api.dart';
import 'package:studymate/data/local_store.dart';
import 'package:studymate/data/repository.dart';
import 'package:studymate/domain/entry.dart';
import 'package:studymate/domain/validation.dart';

class FakeApi implements StudyApi {
  final rows = <String, StudyEntry>{},
      ledger = <String, StudyEntry>{},
      sequence = <String, int>{};
  int seq = 0;
  bool offline = false, loseReply = false;
  String dataset = 'server-a';
  @override
  Future<ChangeBatch> changes(int cursor) async {
    if (offline) throw const ApiFailure('Offline');
    return ChangeBatch(
      dataset,
      seq,
      rows.values.where((e) => (sequence[e.id] ?? 0) > cursor).toList(),
    );
  }

  @override
  Future<StudyEntry> push(StudyEntry e) async {
    if (offline) throw const ApiFailure('Offline');
    if (ledger.containsKey(e.mutationId)) return ledger[e.mutationId]!;
    final current = rows[e.id];
    if (current != null && current.version != e.version) {
      throw RemoteConflict(current);
    }
    final next = StudyEntry(
      id: e.id,
      kind: e.kind,
      data: e.data,
      version: (current?.version ?? 0) + 1,
      deleted: e.deleted,
    );
    rows[e.id] = next;
    ledger[e.mutationId] = next;
    sequence[e.id] = ++seq;
    if (loseReply) {
      loseReply = false;
      throw const ApiFailure('Reply lost after server committed');
    }
    return next;
  }

  Future<void> otherEdit(StudyEntry e, {bool deleted = false}) async {
    rows[e.id] = StudyEntry(
      id: e.id,
      kind: e.kind,
      data: {...e.data, 'title': 'Server update'},
      version: e.version + 1,
      deleted: deleted,
    );
    sequence[e.id] = ++seq;
  }
}

Map<String, dynamic> subject([String title = 'Mobile Development']) => {
  'title': title,
  'color': 'blue',
  'goal': 180,
};

void main() {
  sqfliteFfiInit();
  if (Platform.isLinux) {
    open.overrideFor(
      OperatingSystem.linux,
      () => DynamicLibrary.open('libsqlite3.so.0'),
    );
  }
  late Directory temp;
  late LocalStore store;
  late StudyRepository repo;
  late FakeApi api;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('studymate_');
    store = LocalStore(
      factory: databaseFactoryFfiNoIsolate,
      location: '${temp.path}/cache.db',
    );
    repo = StudyRepository(store);
    api = FakeApi();
  });
  tearDown(() async {
    await store.close();
    await temp.delete(recursive: true);
  });
  test('Offline save and queued mutation survive reopening SQLite', () async {
    await repo.save('subject', subject());
    final before = (await repo.all()).single;
    await store.close();
    final after = (await repo.all()).single;
    expect(after.dirty, isTrue);
    expect(after.mutationId, before.mutationId);
    expect(after.title, before.title);
  });
  test('Unavailable API preserves pending work', () async {
    await repo.save('subject', subject());
    api.offline = true;
    await expectLater(repo.sync(api), throwsA(isA<ApiFailure>()));
    expect((await repo.all()).single.dirty, isTrue);
  });
  test('Sync creates once and acknowledges pending changes', () async {
    await repo.save('subject', subject());
    await repo.sync(api);
    await repo.sync(api);
    expect(api.rows.length, 1);
    expect(api.seq, 1);
    final saved = (await repo.all()).single;
    expect(saved.version, 1);
    expect(saved.dirty, isFalse);
  });
  test(
    'Lost successful response retries idempotently without a conflict',
    () async {
      await repo.save('subject', subject());
      api.loseReply = true;
      await expectLater(repo.sync(api), throwsA(isA<ApiFailure>()));
      await repo.sync(api);
      final saved = (await repo.all()).single;
      expect(api.seq, 1);
      expect(saved.dirty, isFalse);
      expect(saved.conflict, isNull);
    },
  );
  test(
    'Concurrent server edit retains local payload and creates a conflict',
    () async {
      await repo.save('subject', subject());
      await repo.sync(api);
      final e = (await repo.all()).single;
      await repo.save('subject', subject('Device update'), original: e);
      await api.otherEdit(e);
      await repo.sync(api);
      final local = (await repo.all()).single;
      expect(local.title, 'Device update');
      expect(local.dirty, isTrue);
      expect(local.conflict!['data']['title'], 'Server update');
    },
  );
  test('Choosing the server copy clears the conflict', () async {
    await repo.save('subject', subject());
    await repo.sync(api);
    final e = (await repo.all()).single;
    await repo.save('subject', subject('Device update'), original: e);
    await api.otherEdit(e);
    await repo.sync(api);
    await store.resolve((await repo.all()).single, keepLocal: false);
    final resolved = (await repo.all()).single;
    expect(resolved.title, 'Server update');
    expect(resolved.dirty, isFalse);
    expect(resolved.conflict, isNull);
  });
  test(
    'Choosing the device copy rebases and updates the current server version',
    () async {
      await repo.save('subject', subject());
      await repo.sync(api);
      final e = (await repo.all()).single;
      await repo.save('subject', subject('Device update'), original: e);
      await api.otherEdit(e);
      await repo.sync(api);
      await store.resolve((await repo.all()).single, keepLocal: true);
      await repo.sync(api);
      expect(api.rows[e.id]!.title, 'Device update');
      expect(api.rows[e.id]!.version, 3);
      expect((await repo.all()).single.dirty, isFalse);
    },
  );
  test('Remote deletion is pulled as a tombstone', () async {
    await repo.save('subject', subject());
    await repo.sync(api);
    final e = (await repo.all()).single;
    await api.otherEdit(e, deleted: true);
    await repo.sync(api);
    expect((await repo.all()).single.deleted, isTrue);
  });
  test(
    'An offline deletion stays queued through restart and then reaches the server',
    () async {
      await repo.save('subject', subject());
      await repo.sync(api);
      final e = (await repo.all()).single;
      await repo.save('subject', e.data, original: e, deleted: true);
      await store.close();
      expect((await repo.all()).single.dirty, isTrue);
      await repo.sync(api);
      expect(api.rows[e.id]!.deleted, isTrue);
    },
  );
  test('Stale editor cannot overwrite a newer local revision', () async {
    await repo.save('subject', subject());
    final original = (await repo.all()).single;
    await repo.save('subject', subject('Newer change'), original: original);
    await expectLater(
      repo.save('subject', subject('Stale change'), original: original),
      throwsStateError,
    );
    expect((await repo.all()).single.title, 'Newer change');
  });
  test(
    'A different backend is blocked before any local write is pushed',
    () async {
      await repo.save('subject', subject());
      await repo.sync(api);
      final e = (await repo.all()).single;
      await repo.save('subject', subject('Device update'), original: e);
      final other = FakeApi()..dataset = 'server-b';
      await expectLater(repo.sync(other), throwsA(isA<ApiFailure>()));
      expect(other.rows, isEmpty);
      expect((await repo.all()).single.dirty, isTrue);
    },
  );
  test(
    'Priority ranking puts overdue high-priority tasks before future tasks',
    () {
      final day = DateTime(2026, 11, 29);
      final a = StudyEntry(
        id: 'a',
        kind: 'task',
        data: {
          'title': 'Soon',
          'due': '2026-12-02',
          'priority': 'low',
          'done': false,
        },
      );
      final b = StudyEntry(
        id: 'b',
        kind: 'task',
        data: {
          'title': 'Overdue',
          'due': '2026-11-28',
          'priority': 'high',
          'done': false,
        },
      );
      expect(priorityItems([a, b], day).first.entry.id, 'b');
    },
  );
  test('Validation rejects bad fields, dates, types and negative goals', () {
    expect(validateEntry('subject', subject()), isNull);
    expect(validateEntry('subject', {...subject(), 'goal': -1}), isNotNull);
    expect(validateEntry('subject', {...subject(), 'title': 12}), isNotNull);
    expect(
      validateEntry('plan', {
        'title': 'Plan',
        'subjectId': '',
        'date': '2026-02-31',
        'time': '17:00',
        'minutes': 20,
      }),
      isNotNull,
    );
  });
  test('Malformed API record data is rejected before rendering', () {
    expect(
      () => StudyEntry.remote({
        'id': 'x',
        'kind': 'subject',
        'data': {'title': 5},
        'version': 1,
        'deleted': false,
      }),
      throwsFormatException,
    );
  });
}
