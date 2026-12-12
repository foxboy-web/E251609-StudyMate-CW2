import '../domain/entry.dart';
import '../domain/validation.dart';
import 'api.dart';
import 'local_store.dart';

class StudyRepository {
  StudyRepository(this.store);
  final LocalStore store;
  Future<List<StudyEntry>> all() => store.all();
  Future<void> save(
    String kind,
    Map<String, dynamic> data, {
    StudyEntry? original,
    bool deleted = false,
  }) async {
    final error = validateEntry(kind, data);
    if (error != null) throw StateError(error);
    await store.save(kind, data, original: original, deleted: deleted);
  }

  Future<int> sync(StudyApi api) async {
    var cursor = int.tryParse(await store.setting('cursor') ?? '0') ?? 0;
    final first = await api.changes(cursor);
    final bound = await store.setting('dataset');
    if (bound != null && bound != first.datasetId) {
      throw const ApiFailure(
        'This is a different backend database. Reconnect the original server; local data has been kept.',
      );
    }
    if (bound == null) await store.setSetting('dataset', first.datasetId);
    // Handshake first; retry pending mutations before pulling remote changes.
    // This recovers an accepted write whose network response was lost.
    var count = 0;
    final pending = (await all())
        .where((e) => e.dirty && e.conflict == null)
        .toList();
    pending.sort((a, b) {
      final p = (a.kind == 'subject' ? 0 : 1).compareTo(
        b.kind == 'subject' ? 0 : 1,
      );
      return p == 0 ? a.id.compareTo(b.id) : p;
    });
    for (final e in pending) {
      try {
        await store.acknowledge(e, await api.push(e));
        count++;
      } on RemoteConflict catch (conflict) {
        await store.conflict(e, conflict.current);
      }
    }
    final last = await api.changes(cursor);
    if (last.datasetId != first.datasetId) {
      throw const ApiFailure(
        'Server database changed during sync. Local data has been kept.',
      );
    }
    await store.merge(last.entries, last.cursor);
    return count;
  }
}
