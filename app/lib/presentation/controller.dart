import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/api.dart';
import '../data/repository.dart';
import '../domain/entry.dart';

class StudyController extends ChangeNotifier {
  StudyController(this.repository, {DateTime Function()? clock})
    : clock = clock ?? DateTime.now;
  final StudyRepository repository;
  final DateTime Function() clock;
  List<StudyEntry> entries = [];
  bool loading = true,
      writing = false,
      syncing = false,
      offline = false,
      configured = false;
  bool _disposed = false;
  String baseUrl = 'http://10.0.2.2:8000', token = 'studymate-local-demo';
  String? error, syncError;
  DateTime? lastSync;
  bool get busy => loading || writing || syncing;
  List<StudyEntry> of(String kind) =>
      entries.where((e) => e.kind == kind && !e.deleted).toList();
  List<StudyEntry> get conflicts =>
      entries.where((e) => e.conflict != null).toList();
  int get pending => entries.where((e) => e.dirty).length;
  String subjectName(StudyEntry e) {
    for (final s in of('subject')) {
      if (s.id == e.text('subjectId')) return s.title;
    }
    return e.text('subjectId').isEmpty ? 'Unassigned' : 'Subject removed';
  }

  Future<void> load() async {
    loading = true;
    error = null;
    _notify();
    try {
      entries = await repository.all();
      baseUrl = await repository.store.setting('baseUrl') ?? baseUrl;
      token = await repository.store.setting('token') ?? token;
      offline = await repository.store.setting('offline') == 'true';
      configured = await repository.store.setting('configured') == 'true';
      lastSync = DateTime.tryParse(
        await repository.store.setting('lastSync') ?? '',
      );
    } catch (_) {
      error = 'Could not load local data. Try again.';
    } finally {
      loading = false;
      _notify();
    }
  }

  Future<bool> mutate(Future<void> Function() action) async {
    if (busy) {
      error = 'Please wait for the current save or sync to finish.';
      return false;
    }
    writing = true;
    error = null;
    _notify();
    try {
      await action();
      entries = await repository.all();
      return true;
    } catch (e) {
      error = e is StateError
          ? e.message
          : 'Could not save this change. Your draft has been kept.';
      return false;
    } finally {
      writing = false;
      _notify();
    }
  }

  Future<bool> save(
    String kind,
    Map<String, dynamic> data, {
    StudyEntry? original,
  }) async {
    final ok = await mutate(
      () => repository.save(kind, data, original: original),
    );
    if (ok) unawaited(sync());
    return ok;
  }

  Future<bool> delete(StudyEntry entry) async {
    final ok = await mutate(
      () => repository.save(
        entry.kind,
        entry.data,
        original: entry,
        deleted: true,
      ),
    );
    if (ok) unawaited(sync());
    return ok;
  }

  Future<bool> resolve(StudyEntry entry, bool keepLocal) async {
    final ok = await mutate(
      () => repository.store.resolve(entry, keepLocal: keepLocal),
    );
    if (ok) unawaited(sync());
    return ok;
  }

  Future<void> configure(String url, String value) async {
    if (busy) throw StateError('Wait for the current operation to finish.');
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null ||
        !['http', 'https'].contains(parsed.scheme) ||
        parsed.host.isEmpty ||
        parsed.hasQuery ||
        parsed.hasFragment ||
        parsed.userInfo.isNotEmpty) {
      throw StateError(
        'Enter a complete HTTP or HTTPS server URL, without a query, credentials or fragment.',
      );
    }
    if (value.trim().isEmpty) throw StateError('Enter the backend token.');
    baseUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    token = value.trim();
    configured = true;
    await repository.store.setSetting('baseUrl', baseUrl);
    await repository.store.setSetting('token', token);
    await repository.store.setSetting('configured', 'true');
    _notify();
  }

  Future<void> setOffline(bool value) async {
    if (busy) return;
    offline = value;
    await repository.store.setSetting('offline', '$value');
    _notify();
    if (!offline) unawaited(sync());
  }

  Future<void> sync() async {
    if (busy || offline || !configured || _disposed) return;
    syncing = true;
    syncError = null;
    _notify();
    final api = RestApi(baseUrl, token);
    try {
      await repository.sync(api);
      lastSync = clock();
      await repository.store.setSetting(
        'lastSync',
        lastSync!.toIso8601String(),
      );
    } on ApiFailure catch (e) {
      syncError = e.message;
    } catch (_) {
      syncError =
          'Server unreachable. Changes are saved on this device and will retry while the app is open.';
    } finally {
      api.close();
      try {
        entries = await repository.all();
      } catch (_) {
        syncError = 'Could not refresh the local records.';
      }
      syncing = false;
      _notify();
    }
  }

  Future<bool> addSamples() async {
    if (entries.isNotEmpty) {
      error = 'Sample data is only available before you add records.';
      return false;
    }
    return mutate(() async {
      final today = clock();
      final subjectData = {
        'title': 'Mobile Development',
        'color': 'blue',
        'goal': 180,
      };
      await repository.save('subject', subjectData);
      final subject = (await repository.all()).first.id;
      await repository.save('subject', {
        'title': 'Research Methods',
        'color': 'green',
        'goal': 120,
      });
      await repository.save('task', {
        'title': 'Outline the CW2 architecture',
        'subjectId': subject,
        'due': dayKey(today.add(const Duration(days: 2))),
        'priority': 'high',
        'done': false,
        'notes': 'Explain the local cache and REST API.',
      });
      await repository.save('task', {
        'title': 'Practise the demo walkthrough',
        'subjectId': subject,
        'due': dayKey(today.add(const Duration(days: 5))),
        'priority': 'medium',
        'done': false,
        'notes': '',
      });
      for (final pair in [
        ['What does CRUD stand for?', 'Create, Read, Update and Delete.'],
        [
          'Why use a repository?',
          'It separates data access from UI and state management.',
        ],
      ]) {
        await repository.save('card', {
          'question': pair[0],
          'answer': pair[1],
          'subjectId': subject,
          'due': dayKey(today),
          'reviews': 0,
        });
      }
      await repository.save('session', {
        'title': 'Read architecture notes',
        'subjectId': subject,
        'date': dayKey(today),
        'minutes': 25,
        'notes': 'Sample study session.',
      });
      await repository.save('plan', {
        'title': 'Revise API methods',
        'subjectId': subject,
        'date': dayKey(today),
        'time': '18:00',
        'minutes': 45,
      });
    });
  }

  void refresh() => _notify();
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
