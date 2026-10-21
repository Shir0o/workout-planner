import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:workout_planner/data/services/api_client.dart';
import 'package:workout_planner/domain/data/seed_data.dart';
import 'package:workout_planner/domain/models/models.dart';

const _secret = 'wpd_device';

/// One expected request and its canned response.
class _Route {
  final String method;
  final String path;
  final int status;
  final Object? response;
  http.Request? received;

  _Route(this.method, this.path, this.status, [this.response]);
}

ApiClient _client(_Route route) {
  return ApiClient(
    baseUrl: 'https://api.test/',
    client: MockClient((request) async {
      route.received = request;
      expect(request.method, route.method);
      expect(request.url.toString(), 'https://api.test${route.path}');
      final body = route.response;
      return http.Response(
        body == null ? '' : jsonEncode(body),
        route.status,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    }),
  );
}

Map<String, dynamic>? _body(_Route r) => r.received!.body.isEmpty
    ? null
    : jsonDecode(r.received!.body) as Map<String, dynamic>;

void main() {
  final plan = SeedData.createGalpinFullBodyPlan();
  final planJson = jsonDecode(jsonEncode(plan.toJson()));

  test('register: no auth, returns userId and secret', () async {
    final r = _Route('POST', '/v1/register', 201, {
      'userId': 'u1',
      'deviceSecret': 'wpd_x',
    });
    final reg = await _client(r).register();
    expect(reg.userId, 'u1');
    expect(reg.deviceSecret, 'wpd_x');
    expect(r.received!.headers['Authorization'], isNull);
  });

  test('getPlan: bearer auth, plan or null', () async {
    final r = _Route('GET', '/v1/plan', 200, {'plan': planJson, 'version': 3});
    final res = await _client(r).getPlan(_secret);
    expect(res.version, 3);
    expect(res.plan!.id, plan.id);
    expect(r.received!.headers['Authorization'], 'Bearer $_secret');

    final empty = _Route('GET', '/v1/plan', 200, {'plan': null, 'version': 0});
    expect((await _client(empty).getPlan(_secret)).plan, isNull);
  });

  test('putPlan: sends the template and base version', () async {
    final w = plan.workouts.first;
    final e = w.exercises.first;
    final s = e.sets.first.copyWith(
      isCompleted: true,
      actualWeight: 90,
      actualReps: 5,
    );
    final inProgress = plan.copyWith(
      workouts: [
        w.copyWith(
          exercises: [
            e.copyWith(sets: [s, ...e.sets.skip(1)]),
            ...w.exercises.skip(1),
          ],
        ),
        ...plan.workouts.skip(1),
      ],
    );
    final r = _Route('PUT', '/v1/plan', 200, {'version': 4});
    final version = await _client(r)
        .putPlan(_secret, inProgress, baseVersion: 3);
    expect(version, 4);
    final body = _body(r)!;
    expect(body['baseVersion'], 3);
    final sentSet =
        ((body['plan']['workouts'] as List).first['exercises'] as List)
            .first['sets']
            .first;
    expect(sentSet['isCompleted'], isFalse);
    expect(sentSet['actualWeight'], isNull);
    expect(sentSet['actualReps'], isNull);
    expect(r.received!.headers['Content-Type'], 'application/json');
  });

  test('putPlan: 409 maps to ConflictException with the server plan', () async {
    final r = _Route('PUT', '/v1/plan', 409, {
      'error': 'Plan has changed on the server',
      'plan': planJson,
      'version': 7,
    });
    await expectLater(
      _client(r).putPlan(_secret, plan, baseVersion: 3),
      throwsA(
        isA<ConflictException>()
            .having((e) => e.statusCode, 'statusCode', 409)
            .having((e) => e.version, 'version', 7)
            .having((e) => e.plan?.id, 'plan.id', plan.id)
            .having(
              (e) => e.message,
              'message',
              'Plan has changed on the server',
            ),
      ),
    );
  });

  test('postSession: sends the log JSON', () async {
    final log = WorkoutSessionLog(
      id: 'session-1',
      workoutKey: 'A',
      workoutTitle: 'Workout A',
      startTime: DateTime.utc(2026, 10, 21, 10),
      endTime: DateTime.utc(2026, 10, 21, 11),
      durationSeconds: 3600,
      totalVolumeKg: 800,
      totalSets: 0,
      completedSets: const [],
    );
    final r = _Route('POST', '/v1/sessions', 200, {});
    await _client(r).postSession(_secret, log);
    expect(_body(r)!['id'], 'session-1');
    expect(_body(r)!['workoutKey'], 'A');
  });

  test('getChanges: parses AI changes, before may be null', () async {
    final r = _Route('GET', '/v1/changes?sinceVersion=2', 200, {
      'version': 4,
      'plan': planJson,
      'changes': [
        {
          'id': 'c3',
          'source': 'ai',
          'clientName': 'Claude',
          'summary': 'Created plan',
          'rationale': null,
          'before': null,
          'after': planJson,
          'version': 3,
          'createdAt': '2026-10-21T10:00:00.000Z',
          'undoneAt': null,
        },
        {
          'id': 'c4',
          'source': 'ai',
          'clientName': 'Claude',
          'summary': 'Back squat 4×4 → 4×3',
          'rationale': 'Deload',
          'before': planJson,
          'after': planJson,
          'version': 4,
          'createdAt': '2026-10-21T10:05:00.000Z',
          'undoneAt': '2026-10-21T10:06:00.000Z',
        },
      ],
    });
    final res = await _client(r).getChanges(_secret, sinceVersion: 2);
    expect(res.version, 4);
    expect(res.plan, isNotNull);
    expect(res.changes.map((c) => c.id), ['c3', 'c4']);
    expect(res.changes.first.before, isNull);
    expect(res.changes.first.source, PlanChangeSource.ai);
    expect(res.changes.first.undone, isFalse);
    expect(res.changes.last.before, isNotNull);
    expect(res.changes.last.undone, isTrue);
    expect(res.changes.last.version, 4);
  });

  test('undoChange: returns the restored plan; 409 and 400 map', () async {
    final ok = _Route('POST', '/v1/changes/c%201/undo', 200, {
      'version': 5,
      'plan': planJson,
    });
    final res = await _client(ok).undoChange(_secret, 'c 1');
    expect(res.version, 5);
    expect(res.plan!.id, plan.id);

    final conflict = _Route('POST', '/v1/changes/c1/undo', 409, {
      'error': 'A later version of the plan exists',
      'plan': planJson,
      'version': 6,
    });
    await expectLater(
      _client(conflict).undoChange(_secret, 'c1'),
      throwsA(isA<ConflictException>().having((e) => e.version, 'v', 6)),
    );

    final first = _Route('POST', '/v1/changes/c1/undo', 400, {
      'error': 'This change created the first plan',
    });
    await expectLater(
      _client(first).undoChange(_secret, 'c1'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 400)
            .having((e) => e is ConflictException, 'is conflict', isFalse),
      ),
    );
  });

  test('listTokens: bare array', () async {
    final r = _Route('GET', '/v1/tokens', 200, [
      {
        'id': 't1',
        'clientName': 'Claude',
        'scopes': ['read', 'write'],
        'createdAt': '2026-10-21T10:00:00.000Z',
        'lastUsedAt': null,
        'revoked': false,
      },
      {
        'id': 't2',
        'clientName': 'ChatGPT',
        'scopes': ['read'],
        'createdAt': '2026-10-21T10:00:00.000Z',
        'lastUsedAt': '2026-10-21T11:00:00.000Z',
        'revoked': true,
      },
    ]);
    final tokens = await _client(r).listTokens(_secret);
    expect(tokens.map((t) => t.id), ['t1', 't2']);
    expect(tokens.first.canWrite, isTrue);
    expect(tokens.first.lastUsedAt, isNull);
    expect(tokens.last.canWrite, isFalse);
    expect(tokens.last.revoked, isTrue);
    expect(tokens.last.lastUsedAt, DateTime.utc(2026, 10, 21, 11));
  });

  test('createToken: name and scopes in, URL out', () async {
    final r = _Route('POST', '/v1/tokens', 201, {
      'id': 't1',
      'token': 'wp_abc',
      'mcpUrl': 'https://api.test/mcp/wp_abc',
    });
    final created = await _client(r)
        .createToken(_secret, clientName: 'Claude', canWrite: false);
    expect(created.mcpUrl, 'https://api.test/mcp/wp_abc');
    expect(created.token, 'wp_abc');
    expect(_body(r), {
      'clientName': 'Claude',
      'scopes': ['read'],
    });
  });

  test('updateTokenScopes: PATCH returns the token', () async {
    final r = _Route('PATCH', '/v1/tokens/t1', 200, {
      'id': 't1',
      'clientName': 'Claude',
      'scopes': ['read', 'write'],
      'createdAt': '2026-10-21T10:00:00.000Z',
      'lastUsedAt': null,
      'revoked': false,
    });
    final token = await _client(r)
        .updateTokenScopes(_secret, 't1', canWrite: true);
    expect(token.canWrite, isTrue);
    expect(_body(r), {
      'scopes': ['read', 'write'],
    });
  });

  test('revoke one, revoke all, delete account: 204', () async {
    await _client(_Route('DELETE', '/v1/tokens/t1', 204))
        .revokeToken(_secret, 't1');
    await _client(_Route('DELETE', '/v1/tokens', 204)).revokeAllTokens(_secret);
    await _client(_Route('DELETE', '/v1/account', 204)).deleteAccount(_secret);
  });

  test(
    '401 maps to an unauthorized ApiException with the server message',
    () async {
      final r = _Route('GET', '/v1/plan', 401, {
        'error': 'Invalid device secret',
      });
      await expectLater(
        _client(r).getPlan(_secret),
        throwsA(
          isA<ApiException>()
              .having((e) => e.isUnauthorized, 'isUnauthorized', isTrue)
              .having((e) => e.message, 'message', 'Invalid device secret'),
        ),
      );
    },
  );

  test('network failures map to statusCode 0', () async {
    final client = ApiClient(
      baseUrl: 'https://api.test',
      client: MockClient((r) async => throw http.ClientException('down')),
    );
    await expectLater(
      client.getPlan(_secret),
      throwsA(
        isA<ApiException>().having((e) => e.isNetworkError, 'network', isTrue),
      ),
    );
  });

  test('non-JSON error bodies still map to ApiException', () async {
    final client = ApiClient(
      baseUrl: 'https://api.test',
      client: MockClient((r) async => http.Response('Bad gateway', 502)),
    );
    await expectLater(
      client.getPlan(_secret),
      throwsA(
        isA<ApiException>()
            .having((e) => e.statusCode, 'statusCode', 502)
            .having((e) => e.message, 'message', 'HTTP 502'),
      ),
    );
  });
}
