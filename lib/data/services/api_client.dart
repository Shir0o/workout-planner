import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../domain/models/models.dart';

/// A failed call to the Worker. [statusCode] is 0 when the request never got
/// an HTTP response (offline, DNS, timeout).
class ApiException implements Exception {
  final int statusCode;
  final String message;
  final Object? body;

  const ApiException(this.statusCode, this.message, [this.body]);

  bool get isNetworkError => statusCode == 0;
  bool get isUnauthorized => statusCode == 401;

  /// Just the message, so views can show it as is.
  @override
  String toString() => message;
}

/// 409 from `PUT /v1/plan` or undo: the server's current plan and version.
class ConflictException extends ApiException {
  final Plan? plan;
  final int version;

  const ConflictException(
    String message, {
    required this.plan,
    required this.version,
    Object? body,
  }) : super(409, message, body);
}

/// 402 from a Pro-only call: the account is on Free.
class ProRequiredException extends ApiException {
  const ProRequiredException(String message, [Object? body])
    : super(402, message, body);
}

class Registration {
  final String userId;
  final String deviceSecret;
  const Registration({required this.userId, required this.deviceSecret});
}

class AppliedHeldEdit {
  final Plan? plan;
  final int version;
  const AppliedHeldEdit({required this.plan, required this.version});
}

class ServerPlan {
  final Plan? plan;
  final int version;
  const ServerPlan({required this.plan, required this.version});
}

class ChangesResponse {
  final int version;
  final Plan? plan;
  final List<PlanChange> changes; // oldest first
  const ChangesResponse({
    required this.version,
    required this.plan,
    required this.changes,
  });
}

class AiToken {
  final String id;
  final String clientName;
  final List<String> scopes;
  final DateTime createdAt;
  final DateTime? lastUsedAt;
  final bool revoked;

  const AiToken({
    required this.id,
    required this.clientName,
    required this.scopes,
    required this.createdAt,
    this.lastUsedAt,
    this.revoked = false,
  });

  bool get canRead => scopes.contains('read');
  bool get canWrite => scopes.contains('write');

  factory AiToken.fromJson(Map<String, dynamic> json) {
    final lastUsed = json['lastUsedAt'] as String?;
    return AiToken(
      id: json['id'] as String,
      clientName: json['clientName'] as String? ?? '',
      scopes: (json['scopes'] as List<dynamic>? ?? const [])
          .map((s) => s as String)
          .toList(),
      createdAt: DateTime.parse(json['createdAt'] as String),
      lastUsedAt: lastUsed == null ? null : DateTime.parse(lastUsed),
      revoked: json['revoked'] as bool? ?? false,
    );
  }
}

class CreatedToken {
  final String id;
  final String token;
  final String mcpUrl;
  const CreatedToken({
    required this.id,
    required this.token,
    required this.mcpUrl,
  });
}

/// The plan as the server stores it: set completion fields cleared (§4.2).
Map<String, dynamic> planTemplateJson(Plan plan) {
  final json = plan.toJson();
  for (final w in json['workouts'] as List<dynamic>) {
    for (final e in (w as Map<String, dynamic>)['exercises'] as List<dynamic>) {
      for (final s in (e as Map<String, dynamic>)['sets'] as List<dynamic>) {
        final set = s as Map<String, dynamic>;
        set['isCompleted'] = false;
        set['actualWeight'] = null;
        set['actualReps'] = null;
      }
    }
  }
  return json;
}

/// Typed client for the app API (docs/spec/MVP.md §4.3). Every call except
/// [register] takes the device secret.
class ApiClient {
  final String baseUrl;
  final http.Client _client;
  final Duration timeout;

  ApiClient({
    required String baseUrl,
    http.Client? client,
    this.timeout = const Duration(seconds: 15),
  }) : baseUrl = baseUrl.endsWith('/')
           ? baseUrl.substring(0, baseUrl.length - 1)
           : baseUrl,
       _client = client ?? http.Client();

  Future<Registration> register() async {
    final json = await _send('POST', '/v1/register', body: const {}) as Map;
    return Registration(
      userId: json['userId'] as String,
      deviceSecret: json['deviceSecret'] as String,
    );
  }

  Future<ServerPlan> getPlan(String secret) async {
    final json = await _send('GET', '/v1/plan', secret: secret) as Map;
    return _serverPlan(json);
  }

  /// Returns the new version; throws [ConflictException] if [baseVersion] is stale.
  Future<int> putPlan(String secret, Plan plan, {required int baseVersion}) {
    return putPlanJson(
      secret,
      planTemplateJson(plan),
      baseVersion: baseVersion,
    );
  }

  Future<int> putPlanJson(
    String secret,
    Map<String, dynamic> planJson, {
    required int baseVersion,
  }) async {
    final json = await _send(
      'PUT',
      '/v1/plan',
      secret: secret,
      body: {'plan': planJson, 'baseVersion': baseVersion},
    ) as Map;
    return json['version'] as int;
  }

  Future<void> postSession(String secret, WorkoutSessionLog log) async {
    await _send('POST', '/v1/sessions', secret: secret, body: log.toJson());
  }

  /// Newest first, at most [limit]. Used to restore history on a new device.
  Future<List<WorkoutSessionLog>> getSessions(
    String secret, {
    int limit = 200,
  }) async {
    final json =
        await _send('GET', '/v1/sessions?limit=$limit', secret: secret) as Map;
    return (json['sessions'] as List<dynamic>? ?? const [])
        .map((s) => WorkoutSessionLog.fromJson(s as Map<String, dynamic>))
        .toList();
  }

  Future<void> deleteSession(String secret, String id) async {
    await _send(
      'DELETE',
      '/v1/sessions/${Uri.encodeComponent(id)}',
      secret: secret,
    );
  }

  Future<ChangesResponse> getChanges(
    String secret, {
    int sinceVersion = 0,
  }) async {
    final json = await _send(
      'GET',
      '/v1/changes?sinceVersion=$sinceVersion',
      secret: secret,
    ) as Map;
    return ChangesResponse(
      version: json['version'] as int,
      plan: _planOrNull(json['plan']),
      changes: (json['changes'] as List<dynamic>? ?? const [])
          .map((c) => PlanChange.fromJson(c as Map<String, dynamic>))
          .toList(),
    );
  }

  /// Returns the restored plan; [ConflictException] if a later version exists.
  Future<ServerPlan> undoChange(String secret, String changeId) async {
    final json = await _send(
      'POST',
      '/v1/changes/${Uri.encodeComponent(changeId)}/undo',
      secret: secret,
    ) as Map;
    return _serverPlan(json);
  }

  Future<List<AiToken>> listTokens(String secret) async {
    final json = await _send('GET', '/v1/tokens', secret: secret) as List;
    return json
        .map((t) => AiToken.fromJson(t as Map<String, dynamic>))
        .toList();
  }

  Future<CreatedToken> createToken(
    String secret, {
    required String clientName,
    required bool canWrite,
  }) async {
    final json = await _send(
      'POST',
      '/v1/tokens',
      secret: secret,
      body: {'clientName': clientName, 'scopes': _scopes(canWrite)},
    ) as Map;
    return CreatedToken(
      id: json['id'] as String,
      token: json['token'] as String,
      mcpUrl: json['mcpUrl'] as String,
    );
  }

  Future<AiToken> updateTokenScopes(
    String secret,
    String tokenId, {
    required bool canWrite,
  }) async {
    final json = await _send(
      'PATCH',
      '/v1/tokens/${Uri.encodeComponent(tokenId)}',
      secret: secret,
      body: {'scopes': _scopes(canWrite)},
    ) as Map<String, dynamic>;
    return AiToken.fromJson(json);
  }

  Future<void> revokeToken(String secret, String tokenId) async {
    await _send(
      'DELETE',
      '/v1/tokens/${Uri.encodeComponent(tokenId)}',
      secret: secret,
    );
  }

  Future<void> revokeAllTokens(String secret) async {
    await _send('DELETE', '/v1/tokens', secret: secret);
  }

  Future<void> deleteAccount(String secret) async {
    await _send('DELETE', '/v1/account', secret: secret);
  }

  // ---- entitlement & billing ----

  Future<Entitlement> getEntitlement(String secret) async {
    final json = await _send('GET', '/v1/entitlement', secret: secret) as Map;
    return Entitlement.fromJson(Map<String, dynamic>.from(json));
  }

  /// Starts the one trial this account gets. Throws [ApiException] 409 when it
  /// was already used.
  Future<Entitlement> startTrial(String secret) async {
    final json =
        await _send('POST', '/v1/entitlement/trial', secret: secret) as Map;
    return Entitlement.fromJson(Map<String, dynamic>.from(json));
  }

  /// Sends a store receipt for server-side checking. Pro is granted only when
  /// Apple or Google confirms an expiry.
  Future<Entitlement> verifyPurchase(
    String secret, {
    required String platform,
    required String productId,
    required String receipt,
  }) async {
    final json = await _send(
      'POST',
      '/v1/entitlement/verify',
      secret: secret,
      body: {'platform': platform, 'productId': productId, 'receipt': receipt},
    ) as Map;
    return Entitlement.fromJson(Map<String, dynamic>.from(json));
  }

  // ---- held AI edits ----

  Future<List<HeldAiEdit>> listHeldEdits(String secret) async {
    final json = await _send('GET', '/v1/held-edits', secret: secret) as Map;
    return (json['edits'] as List<dynamic>? ?? const [])
        .map((e) => HeldAiEdit.fromServerJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AppliedHeldEdit> applyHeldEdit(String secret, String id) async {
    final json = await _send(
      'POST',
      '/v1/held-edits/${Uri.encodeComponent(id)}/apply',
      secret: secret,
    ) as Map;
    return AppliedHeldEdit(
      plan: _planOrNull(json['plan']),
      version: json['version'] as int,
    );
  }

  Future<void> dismissHeldEdit(String secret, String id) async {
    await _send(
      'DELETE',
      '/v1/held-edits/${Uri.encodeComponent(id)}',
      secret: secret,
    );
  }

  // ---- account recovery ----

  /// Rotates the account's recovery code; the previous one stops working.
  Future<String> createRecoveryCode(String secret) async {
    final json =
        await _send('POST', '/v1/account/recovery', secret: secret) as Map;
    return json['code'] as String;
  }

  /// Attaches this device to the account behind [code].
  Future<Registration> recoverAccount(String code) async {
    final json =
        await _send('POST', '/v1/account/recover', body: {'code': code}) as Map;
    return Registration(
      userId: json['userId'] as String,
      deviceSecret: json['deviceSecret'] as String,
    );
  }

  void close() => _client.close();

  static List<String> _scopes(bool canWrite) =>
      canWrite ? const ['read', 'write'] : const ['read'];

  static Plan? _planOrNull(Object? json) =>
      json == null ? null : Plan.fromJson(json as Map<String, dynamic>);

  static ServerPlan _serverPlan(Map json) => ServerPlan(
    plan: _planOrNull(json['plan']),
    version: json['version'] as int,
  );

  Future<Object?> _send(
    String method,
    String path, {
    String? secret,
    Object? body,
  }) async {
    final request = http.Request(method, Uri.parse('$baseUrl$path'));
    request.headers['Accept'] = 'application/json';
    if (secret != null) request.headers['Authorization'] = 'Bearer $secret';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(timeout),
      ).timeout(timeout);
    } on TimeoutException {
      throw const ApiException(0, 'The server took too long to respond');
    } on Exception catch (e) {
      throw ApiException(0, "Can't reach the server", e);
    }

    Object? decoded;
    if (response.body.isNotEmpty) {
      try {
        decoded = jsonDecode(response.body);
      } on FormatException {
        decoded = response.body;
      }
    }

    final status = response.statusCode;
    if (status >= 200 && status < 300) return decoded;

    final message = decoded is Map && decoded['error'] is String
        ? decoded['error'] as String
        : 'HTTP $status';
    if (status == 409 && decoded is Map && decoded['version'] is int) {
      throw ConflictException(
        message,
        plan: _planOrNull(decoded['plan']),
        version: decoded['version'] as int,
        body: decoded,
      );
    }
    if (status == 402) throw ProRequiredException(message, decoded);
    throw ApiException(status, message, decoded);
  }
}
