import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:studymate/data/api.dart';
import 'package:studymate/domain/entry.dart';

StudyEntry sample({int version = 0, bool deleted = false}) => StudyEntry(
  id: 'a62747c2-8826-4eed-957e-23faf844cad7',
  kind: 'subject',
  data: {'title': 'Maths', 'color': 'blue', 'goal': 120},
  version: version,
  deleted: deleted,
  dirty: true,
  mutationId: 'bf147253-41e0-41ec-955c-ac0e3b96bfd8',
);
void main() {
  test('Create sends bearer token and stable idempotency key', () async {
    final e = sample();
    final api = RestApi(
      'http://localhost:8000/',
      'secret',
      client: MockClient((r) async {
        expect(r.method, 'POST');
        expect(r.url.path, '/v1/entries');
        expect(r.headers['Authorization'], 'Bearer secret');
        expect(r.headers['Idempotency-Key'], e.mutationId);
        expect(jsonDecode(r.body)['data']['title'], 'Maths');
        return http.Response(jsonEncode(sample(version: 1).wire()), 201);
      }),
    );
    expect((await api.push(e)).version, 1);
  });
  test('Update and delete carry optimistic version precondition', () async {
    var calls = 0;
    final api = RestApi(
      'http://localhost:8000',
      'secret',
      client: MockClient((r) async {
        expect(r.method, calls++ == 0 ? 'PUT' : 'DELETE');
        expect(r.headers['If-Match'], '2');
        return http.Response(
          jsonEncode(sample(version: 3, deleted: r.method == 'DELETE').wire()),
          200,
        );
      }),
    );
    await api.push(sample(version: 2));
    expect((await api.push(sample(version: 2, deleted: true))).deleted, isTrue);
  });
  test('Server conflict preserves the current remote copy', () async {
    final api = RestApi(
      'http://localhost',
      'x',
      client: MockClient(
        (_) async => http.Response(
          jsonEncode({'current': sample(version: 2).wire()}),
          409,
        ),
      ),
    );
    await expectLater(
      api.push(sample(version: 1)),
      throwsA(
        isA<RemoteConflict>().having(
          (e) => e.current.version,
          'remote version',
          2,
        ),
      ),
    );
  });
  test('Invalid JSON and authentication failures are explicit', () async {
    for (final response in [
      http.Response('bad json', 200),
      http.Response('{}', 401),
    ]) {
      final api = RestApi(
        'http://localhost',
        'x',
        client: MockClient((_) async => response),
      );
      await expectLater(api.changes(0), throwsA(isA<ApiFailure>()));
    }
  });
  test('Changefeed sends cursor and parses tombstones', () async {
    final api = RestApi(
      'http://localhost',
      'x',
      client: MockClient((r) async {
        expect(r.url.queryParameters['since'], '4');
        return http.Response(
          jsonEncode({
            'datasetId': 'dataset-a',
            'cursor': 5,
            'entries': [sample(version: 5, deleted: true).wire()],
          }),
          200,
        );
      }),
    );
    final batch = await api.changes(4);
    expect(batch.cursor, 5);
    expect(batch.entries.single.deleted, isTrue);
  });
}
