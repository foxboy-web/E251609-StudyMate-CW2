import 'dart:convert';
import 'dart:math';
import 'package:intl/intl.dart';
import 'validation.dart';

const kinds = ['subject', 'task', 'card', 'session', 'plan'];
String dayKey(DateTime day) => DateFormat('yyyy-MM-dd').format(day);
DateTime localDay(DateTime day) => DateTime(day.year, day.month, day.day);
String friendlyDay(String value) =>
    DateFormat('EEE, d MMM').format(DateTime.parse(value));
String newId() {
  final random = Random.secure();
  final bytes = List.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 15) | 64;
  bytes[8] = (bytes[8] & 63) | 128;
  final s = bytes.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
  return '${s.substring(0, 8)}-${s.substring(8, 12)}-${s.substring(12, 16)}-${s.substring(16, 20)}-${s.substring(20)}';
}

class StudyEntry {
  StudyEntry({
    required this.id,
    required this.kind,
    required Map<String, dynamic> data,
    this.version = 0,
    this.deleted = false,
    this.dirty = false,
    this.mutationId = '',
    this.revision = 0,
    this.conflict,
  }) : data = Map.unmodifiable(data);
  final String id, kind, mutationId;
  final Map<String, dynamic> data;
  final int version, revision;
  final bool deleted, dirty;
  final Map<String, dynamic>? conflict;
  String text(String key) => data[key] as String? ?? '';
  int number(String key) => data[key] as int? ?? 0;
  bool flag(String key) => data[key] == true;
  String get title => text(kind == 'card' ? 'question' : 'title');

  factory StudyEntry.remote(Map<String, dynamic> m) {
    if (m['id'] is! String ||
        !kinds.contains(m['kind']) ||
        m['data'] is! Map ||
        m['version'] is! int ||
        (m['version'] as int) < 1 ||
        m['deleted'] is! bool) {
      throw const FormatException('Invalid server entry');
    }
    if (validateEntry(m['kind'], Map<String, dynamic>.from(m['data'])) !=
        null) {
      throw const FormatException('Invalid server record data');
    }
    return StudyEntry(
      id: m['id'],
      kind: m['kind'],
      data: Map<String, dynamic>.from(m['data']),
      version: m['version'],
      deleted: m['deleted'],
    );
  }
  factory StudyEntry.row(Map<String, Object?> m) => StudyEntry(
    id: m['id'] as String,
    kind: m['kind'] as String,
    data: jsonDecode(m['data'] as String),
    version: m['version'] as int,
    deleted: m['deleted'] == 1,
    dirty: m['dirty'] == 1,
    mutationId: m['mutation_id'] as String,
    revision: m['revision'] as int,
    conflict: m['conflict'] == null
        ? null
        : jsonDecode(m['conflict'] as String),
  );
  Map<String, Object?> row() => {
    'id': id,
    'kind': kind,
    'data': jsonEncode(data),
    'version': version,
    'deleted': deleted ? 1 : 0,
    'dirty': dirty ? 1 : 0,
    'mutation_id': mutationId,
    'revision': revision,
    'conflict': conflict == null ? null : jsonEncode(conflict),
  };
  Map<String, dynamic> wire() => {
    'id': id,
    'kind': kind,
    'data': data,
    'version': version,
    'deleted': deleted,
  };
}

class PriorityItem {
  const PriorityItem(this.entry, this.score, this.explanation);
  final StudyEntry entry;
  final int score;
  final String explanation;
}

List<PriorityItem> priorityItems(List<StudyEntry> entries, DateTime now) {
  final today = localDay(now);
  final result = <PriorityItem>[];
  for (final e in entries) {
    if (e.deleted ||
        (e.kind != 'task' && e.kind != 'card') ||
        (e.kind == 'task' && e.flag('done'))) {
      continue;
    }
    final due = DateTime.tryParse(e.text('due'));
    if (due == null) continue;
    final days = DateTime.utc(
      due.year,
      due.month,
      due.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    if (e.kind == 'card' && days > 0) continue;
    final urgency = days < 0
        ? 100 + min(30, -days)
        : days == 0
        ? 90
        : days <= 2
        ? 70
        : days <= 7
        ? 40
        : 10;
    final weight = e.kind == 'task'
        ? (e.text('priority') == 'high'
              ? 15
              : e.text('priority') == 'medium'
              ? 7
              : 0)
        : 5;
    result.add(
      PriorityItem(
        e,
        (urgency + weight).toInt(),
        days < 0
            ? '${-days} days overdue'
            : days == 0
            ? 'Due today'
            : 'Due in $days days',
      ),
    );
  }
  result.sort((a, b) {
    final s = b.score.compareTo(a.score);
    return s == 0 ? a.entry.id.compareTo(b.entry.id) : s;
  });
  return result;
}
