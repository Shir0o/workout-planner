import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// In-memory stand-in for the Worker's `/v1` API (docs/spec/MVP.md §4.3),
/// served through a [MockClient] so tests never touch the network.
class FakeWorker {
  static const baseUrl = 'https://api.test';

  bool offline = false;
  final List<http.Request> requests = [];

  /// When set, `GET /v1/changes` answers with the state at request time but
  /// only once this completes (a pull still in flight).
  Future<void>? changesGate;

  String? userId;
  String? deviceSecret;
  bool accountDeleted = false;
  Map<String, dynamic>? plan;
  int version = 0;
  final List<Map<String, dynamic>> changes = []; // all sources, oldest first
  final Map<String, Map<String, dynamic>> sessions = {};
  final List<Map<String, dynamic>> tokens = [];
  int _ids = 0;

  late final MockClient client = MockClient(_handle);

  /// "METHOD /path" of every request received, oldest first.
  List<String> get calls =>
      requests.map((r) => '${r.method} ${r.url.path}').toList();

  /// Simulates an MCP write tool: bumps the version and records an AI change.
  Map<String, dynamic> aiEdit(
    Map<String, dynamic> Function(Map<String, dynamic> plan) edit, {
    String clientName = 'Claude',
    String summary = 'AI edit',
  }) {
    final before = plan;
    final after = edit(jsonDecode(jsonEncode(before)) as Map<String, dynamic>);
    return _write(
      after,
      source: 'ai',
      clientName: clientName,
      summary: summary,
    );
  }

  /// A server-side write that is not an AI change (e.g. another device).
  void appEdit(Map<String, dynamic> Function(Map<String, dynamic> plan) edit) {
    final after = edit(jsonDecode(jsonEncode(plan)) as Map<String, dynamic>);
    _write(after, source: 'app', clientName: '', summary: 'Edited in the app');
  }

  Map<String, dynamic> _write(
    Map<String, dynamic> after, {
    required String source,
    required String clientName,
    required String summary,
  }) {
    final before = plan;
    version++;
    plan = after;
    final change = {
      'id': 'chg-${++_ids}',
      'source': source,
      'clientName': clientName,
      'summary': summary,
      'rationale': null,
      'before': before,
      'after': after,
      'version': version,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
      'undoneAt': null,
    };
    changes.add(change);
    return change;
  }

  Future<http.Response> _handle(http.Request request) async {
    if (offline) throw http.ClientException('offline', request.url);
    requests.add(request);
    final path = request.url.path;
    final method = request.method;

    if (path == '/v1/register' && method == 'POST') {
      userId = 'user-${++_ids}';
      deviceSecret = 'wpd_secret_${_ids}_abcdefghijklmnop';
      accountDeleted = false;
      return _json({'userId': userId, 'deviceSecret': deviceSecret}, 201);
    }

    final auth = request.headers['Authorization'];
    if (deviceSecret == null || auth != 'Bearer $deviceSecret') {
      return _json({'error': 'Unauthorized'}, 401);
    }
    final body = request.body.isEmpty ? null : jsonDecode(request.body);
    final segments = request.url.pathSegments;

    if (path == '/v1/plan' && method == 'GET') {
      return _json({'plan': plan, 'version': version});
    }
    if (path == '/v1/plan' && method == 'PUT') {
      final map = body as Map<String, dynamic>;
      if (map['baseVersion'] != version) {
        return _json({
          'error': 'Plan has changed on the server',
          'plan': plan,
          'version': version,
        }, 409);
      }
      _write(
        map['plan'] as Map<String, dynamic>,
        source: 'app',
        clientName: '',
        summary: 'Edited in the app',
      );
      return _json({'version': version});
    }
    if (path == '/v1/sessions' && method == 'POST') {
      final map = body as Map<String, dynamic>;
      sessions[map['id'] as String] = map;
      return _json({});
    }
    if (path == '/v1/changes' && method == 'GET') {
      final since = int.parse(
        request.url.queryParameters['sinceVersion'] ?? '0',
      );
      final ai = changes
          .where((c) => c['source'] == 'ai' && (c['version'] as int) > since)
          .toList();
      final response = _json({'version': version, 'plan': plan, 'changes': ai});
      final gate = changesGate;
      if (gate != null) await gate;
      return response;
    }
    if (segments.length == 4 &&
        segments[1] == 'changes' &&
        segments[3] == 'undo' &&
        method == 'POST') {
      final change = changes.where((c) => c['id'] == segments[2]).firstOrNull;
      if (change == null) return _json({'error': 'Change not found'}, 404);
      if (change['before'] == null) {
        return _json({'error': 'No earlier plan'}, 400);
      }
      if (change['version'] != version) {
        return _json({
          'error': 'A later version of the plan exists',
          'plan': plan,
          'version': version,
        }, 409);
      }
      change['undoneAt'] = DateTime.now().toUtc().toIso8601String();
      _write(
        change['before'] as Map<String, dynamic>,
        source: 'app',
        clientName: '',
        summary: 'Undo: ${change['summary']}',
      );
      return _json({'version': version, 'plan': plan});
    }
    if (path == '/v1/tokens' && method == 'GET') {
      return _json(tokens);
    }
    if (path == '/v1/tokens' && method == 'POST') {
      final map = body as Map<String, dynamic>;
      final id = 'tok-${++_ids}';
      tokens.add({
        'id': id,
        'clientName': map['clientName'],
        'scopes': map['scopes'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'lastUsedAt': null,
        'revoked': false,
      });
      return _json({
        'id': id,
        'token': 'wp_token$_ids',
        'mcpUrl': '$baseUrl/mcp/wp_token${_ids}abcd',
      }, 201);
    }
    if (path == '/v1/tokens' && method == 'DELETE') {
      for (final t in tokens) {
        t['revoked'] = true;
      }
      return http.Response('', 204);
    }
    if (segments.length == 3 && segments[1] == 'tokens') {
      final token = tokens.where((t) => t['id'] == segments[2]).firstOrNull;
      if (token == null) return _json({'error': 'Token not found'}, 404);
      if (method == 'PATCH') {
        token['scopes'] = (body as Map<String, dynamic>)['scopes'];
        return _json(token);
      }
      if (method == 'DELETE') {
        token['revoked'] = true;
        return http.Response('', 204);
      }
    }
    if (path == '/v1/account' && method == 'DELETE') {
      accountDeleted = true;
      deviceSecret = null;
      plan = null;
      version = 0;
      changes.clear();
      sessions.clear();
      tokens.clear();
      return http.Response('', 204);
    }
    return _json({'error': 'Not found'}, 404);
  }

  static http.Response _json(Object? body, [int status = 200]) {
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
