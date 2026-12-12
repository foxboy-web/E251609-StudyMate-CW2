import 'dart:convert';
import 'package:http/http.dart' as http;
import '../domain/entry.dart';

class ApiFailure implements Exception {
  const ApiFailure(this.message);
  final String message;
  @override
  String toString() => message;
}

class RemoteConflict implements Exception {
  RemoteConflict(this.current);
  final StudyEntry current;
}

class ChangeBatch {
  ChangeBatch(this.datasetId, this.cursor, this.entries);
  final String datasetId;
  final int cursor;
  final List<StudyEntry> entries;
}

abstract class StudyApi {
  Future<ChangeBatch> changes(int cursor);
  Future<StudyEntry> push(StudyEntry entry);
}

class RestApi implements StudyApi {
  RestApi(String base, this.token, {http.Client? client})
    : base = base.replaceAll(RegExp(r'/+$'), ''),
      client = client ?? http.Client();
  final String base, token;
  final http.Client client;
  Uri uri(String path) => Uri.parse('$base$path');
  Map<String, String> get headers => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };
  Map<String, dynamic> decode(http.Response r) {
    Map<String, dynamic> body;
    try {
      final raw = jsonDecode(r.body);
      if (raw is! Map) throw const FormatException();
      body = Map<String, dynamic>.from(raw);
    } catch (_) {
      throw const ApiFailure('The server returned an invalid response.');
    }
    if (r.statusCode == 409 && body['current'] is Map) {
      throw RemoteConflict(
        StudyEntry.remote(Map<String, dynamic>.from(body['current'])),
      );
    }
    if (r.statusCode == 401) {
      throw const ApiFailure(
        'The server rejected the API token. Check Connection settings.',
      );
    }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      throw ApiFailure(
        'Server error ${r.statusCode}: ${body['detail'] ?? body['error'] ?? 'request failed'}',
      );
    }
    return body;
  }

  @override
  Future<ChangeBatch> changes(int cursor) async {
    final r = await client
        .get(uri('/v1/changes?since=$cursor'), headers: headers)
        .timeout(const Duration(seconds: 8));
    final b = decode(r);
    if (b['datasetId'] is! String ||
        b['cursor'] is! int ||
        b['entries'] is! List) {
      throw const ApiFailure('Invalid synchronisation response.');
    }
    return ChangeBatch(
      b['datasetId'],
      b['cursor'],
      (b['entries'] as List)
          .map((e) => StudyEntry.remote(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }

  @override
  Future<StudyEntry> push(StudyEntry e) async {
    final h = {
      ...headers,
      'Idempotency-Key': e.mutationId,
      'If-Match': '${e.version}',
    };
    http.Response r;
    if (e.deleted) {
      r = await client
          .delete(uri('/v1/entries/${e.id}'), headers: h)
          .timeout(const Duration(seconds: 8));
      if (r.statusCode == 404) {
        return StudyEntry(
          id: e.id,
          kind: e.kind,
          data: e.data,
          version: e.version,
          deleted: true,
        );
      }
    } else if (e.version == 0) {
      r = await client
          .post(
            uri('/v1/entries'),
            headers: h,
            body: jsonEncode({'id': e.id, 'kind': e.kind, 'data': e.data}),
          )
          .timeout(const Duration(seconds: 8));
    } else {
      r = await client
          .put(
            uri('/v1/entries/${e.id}'),
            headers: h,
            body: jsonEncode({'kind': e.kind, 'data': e.data}),
          )
          .timeout(const Duration(seconds: 8));
    }
    return StudyEntry.remote(decode(r));
  }

  void close() => client.close();
}
