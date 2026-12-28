import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../domain/models/models.dart';
import '../../ui/view_models/sync_delegate.dart';
import '../../ui/view_models/workout_view_model.dart';
import 'api_client.dart';
import 'local_storage_service.dart';
import 'secret_store.dart';

/// Keeps the local plan, logs and AI connections in step with the Worker
/// (docs/spec/MVP.md §5). Server wins on conflicts (D3). Failed writes stay
/// in a persisted outbox and are retried on the next [sync].
class SyncService with WidgetsBindingObserver implements SyncDelegate {
  static const String deviceSecretKey = 'wp_device_secret';
  static const String pendingDeleteSecretKey = 'wp_pending_delete_secret';

  static const String opPutPlan = 'putPlan';
  static const String opPostSession = 'postSession';
  static const String opDeleteSession = 'deleteSession';
  static const String opDeleteAccount = 'deleteAccount';

  final ApiClient? api;
  final LocalStorageService storage;
  final SecretStore secrets;
  final Duration pollInterval;
  final Duration pushDebounce;

  WorkoutViewModel? _viewModel;
  Future<void>? _loading;
  String? _secret;
  String? _pendingDeleteSecret;
  String? _serverTemplate; // _templateKey(server plan)
  bool _syncing = false;
  bool _syncAgain = false;
  int _seq = 0;
  Timer? _pollTimer;
  Timer? _debounceTimer;
  bool _observing = false;

  SyncService({
    required this.api,
    required this.storage,
    required this.secrets,
    this.pollInterval = const Duration(seconds: 60),
    this.pushDebounce = const Duration(seconds: 2),
  });

  @override
  bool get isConfigured => api != null;

  @override
  String get serverOrigin {
    final baseUrl = api?.baseUrl;
    if (baseUrl == null || baseUrl.isEmpty) return '';
    final uri = Uri.tryParse(baseUrl);
    if (uri != null && uri.hasScheme && uri.host.isNotEmpty) {
      return uri.origin;
    }
    return baseUrl;
  }

  @override
  bool get isRegistered => _secret != null;

  void attach(WorkoutViewModel viewModel) {
    _viewModel = viewModel;
    viewModel.syncDelegate = this;
    viewModel.remoteUndo = undoRemote;
  }

  /// Loads credentials, syncs once and keeps syncing while foregrounded.
  Future<void> start() async {
    if (api == null) return;
    await _load();
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _startPolling();
    await sync();
  }

  void stop() {
    _pollTimer?.cancel();
    _debounceTimer?.cancel();
    if (_observing) {
      WidgetsBinding.instance.removeObserver(this);
      _observing = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPolling();
      unawaited(sync());
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _pollTimer?.cancel();
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => unawaited(sync()));
  }

  void _scheduleSync() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(pushDebounce, () => unawaited(sync()));
  }

  Future<void> _load() {
    if (api == null) return Future.value();
    return _loading ??= _loadOnce().then((loaded) {
      if (!loaded) _loading = null; // try again next time
    });
  }

  /// False when secure storage could not be read; the account is then left
  /// alone rather than treated as gone.
  Future<bool> _loadOnce() async {
    try {
      _secret = await secrets.read(deviceSecretKey);
      _pendingDeleteSecret = await secrets.read(pendingDeleteSecretKey);
    } catch (e) {
      debugPrint('sync: secure storage unavailable: $e');
      _secret = null;
      return false;
    }
    // App data was cleared but the keychain survived, or the other way
    // round: either way the account cannot be used, start fresh.
    if ((_secret == null) != (storage.getUserId() == null)) {
      await _clearCredentials();
    }
    final vm = _viewModel;
    if (_secret == null && vm != null && vm.hasAccount) {
      await vm.accountRemoved();
    }
    return true;
  }

  // ---- registration ----

  /// Creates the anonymous device account if there is none yet and queues
  /// the current plan and logs for upload. Returns the device secret.
  Future<String> register() async {
    final client = _requireApi();
    await _load();
    final existing = _secret;
    if (existing != null) return existing;
    // Credentials exist but could not be read: a new account would orphan
    // the current one.
    if (storage.getUserId() != null) {
      throw const ApiException(0, "Couldn't read this device's credentials");
    }

    final reg = await client.register();
    await secrets.write(deviceSecretKey, reg.deviceSecret);
    _secret = reg.deviceSecret;
    _serverTemplate = null;
    await storage.setUserId(reg.userId);
    await storage.setPlanVersion(0);
    final ops = storage
        .getOutbox()
        .where((op) => op['type'] == opDeleteAccount)
        .toList();
    await storage.setOutbox(ops);
    await _enqueuePutPlan();
    for (final log in _viewModel?.sessionLogs ?? const <WorkoutSessionLog>[]) {
      await _enqueueSession(log);
    }
    return reg.deviceSecret;
  }

  // ---- SyncDelegate: plan & sessions ----

  @override
  void planEdited() {
    if (!isRegistered) return;
    unawaited(_enqueuePutPlan().then((_) => _scheduleSync()));
  }

  /// Issues the outbox write synchronously (before any await), so it joins
  /// the transaction `WorkoutViewModel.finishWorkout` commits the log in.
  @override
  void sessionSaved(WorkoutSessionLog log) {
    if (!isRegistered) return;
    unawaited(_enqueueSession(log).then((_) => _scheduleSync()));
  }

  @override
  void sessionDeleted(String id) {
    if (!isRegistered) return;
    final ops = storage.getOutbox()
      ..removeWhere((o) => o['type'] == opDeleteSession && o['id'] == id)
      ..removeWhere((o) => o['type'] == opPostSession && o['id'] == id);
    ops.add({'type': opDeleteSession, 'seq': _nextSeq(), 'id': id});
    unawaited(storage.setOutbox(ops).then((_) => _scheduleSync()));
  }

  Future<void> _enqueuePutPlan() async {
    final ops = storage.getOutbox()..removeWhere((o) => o['type'] == opPutPlan);
    // The plan itself is read from the view model at flush time.
    ops.add({'type': opPutPlan, 'seq': _nextSeq()});
    await storage.setOutbox(ops);
  }

  Future<void> _enqueueSession(WorkoutSessionLog log) async {
    final ops = storage.getOutbox()
      ..removeWhere((o) => o['type'] == opPostSession && o['id'] == log.id);
    ops.add({
      'type': opPostSession,
      'seq': _nextSeq(),
      'id': log.id,
      'log': log.toJson(),
    });
    await storage.setOutbox(ops);
  }

  int _nextSeq() => DateTime.now().microsecondsSinceEpoch + _seq++;

  Future<void> _removeOp(Map<String, dynamic> op) async {
    final ops = storage.getOutbox()..removeWhere((o) => o['seq'] == op['seq']);
    await storage.setOutbox(ops);
  }

  /// What decides whether the local and server plans differ: the template
  /// without AI "changed" markers, which the app clears locally on its own.
  static String _templateKey(Plan plan) {
    final json = planTemplateJson(plan);
    for (final w in json['workouts'] as List<dynamic>) {
      for (final e in (w as Map<String, dynamic>)['exercises'] as List) {
        (e as Map<String, dynamic>)
          ..remove('changedByAi')
          ..remove('aiChangeDescription');
      }
    }
    return jsonEncode(json);
  }

  bool get _hasQueuedPlan =>
      storage.getOutbox().any((o) => o['type'] == opPutPlan);

  // ---- sync ----

  /// Flushes the outbox, then pulls AI changes. Never throws.
  Future<void> sync() async {
    if (api == null || _viewModel == null) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      do {
        _syncAgain = false;
        await _syncOnce();
      } while (_syncAgain);
    } catch (e) {
      debugPrint('sync failed: $e');
    } finally {
      _syncing = false;
    }
  }

  Future<void> _syncOnce() async {
    await _load();
    await _flushPendingDelete();
    final secret = _secret;
    if (secret == null) return;
    final since = storage.getPlanVersion();
    try {
      if (!await _flushOutbox(secret)) return;
      await _pull(secret, since);
      await _pullSessions(secret);
      await _refreshEntitlement(secret);
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _forgetAccount();
      } else {
        debugPrint('sync: $e');
      }
    }
  }

  /// Returns false when an op could not be sent and should be retried later.
  Future<bool> _flushOutbox(String secret) async {
    final client = api!;
    final vm = _viewModel!;
    for (final op in storage.getOutbox()) {
      try {
        switch (op['type']) {
          case opPutPlan:
            final plan = vm.currentPlan;
            if (plan == null) {
              await _removeOp(op);
              continue;
            }
            // A server plan is waiting for the workout to finish; pushing the
            // stale local copy would overwrite it.
            if (vm.isHoldingRemotePlan) continue;
            final template = planTemplateJson(plan);
            final encoded = _templateKey(plan);
            if (encoded == _serverTemplate) {
              await _removeOp(op);
              continue;
            }
            try {
              final version = await client.putPlanJson(
                secret,
                template,
                baseVersion: storage.getPlanVersion(),
              );
              await storage.setPlanVersion(version);
              _serverTemplate = encoded;
              await _removeOp(op);
            } on ConflictException catch (e) {
              await _removeOp(op);
              await _adoptServerPlan(e.plan, e.version);
              vm.showMessage('Plan updated from server');
            }
          case opPostSession:
            await client.postSession(
              secret,
              WorkoutSessionLog.fromJson(op['log'] as Map<String, dynamic>),
            );
            await _removeOp(op);
          case opDeleteSession:
            await client.deleteSession(secret, op['id'] as String);
            await storage.removeSessionTombstone(op['id'] as String);
            await _removeOp(op);
          case opDeleteAccount:
            // Handled by _flushPendingDelete.
            break;
          default:
            await _removeOp(op);
        }
      } on ApiException catch (e) {
        if (e.isUnauthorized) rethrow;
        if (e.statusCode == 400) {
          // The server will never accept this op; drop it.
          debugPrint('sync: dropping ${op['type']}: ${e.message}');
          await _removeOp(op);
          continue;
        }
        return false;
      }
    }
    return true;
  }

  Future<void> _pull(String secret, int sinceVersion) async {
    final vm = _viewModel!;
    final res = await api!.getChanges(secret, sinceVersion: sinceVersion);
    // A local edit landed while we were waiting; the next push resolves it.
    if (_hasQueuedPlan) return;
    // Something newer (e.g. an undo) landed while we were waiting.
    if (res.version < storage.getPlanVersion()) return;

    for (final change in res.changes) {
      if (change.undone || change.source != PlanChangeSource.ai) continue;
      vm.applyRemoteChange(change);
    }

    final serverPlan = res.plan;
    if (serverPlan != null) {
      final encoded = _templateKey(serverPlan);
      final local = vm.planForSync;
      if (local == null || _templateKey(local) != encoded) {
        vm.adoptServerPlan(serverPlan);
      }
      _serverTemplate = encoded;
    } else if (vm.currentPlan != null) {
      // Registered but the first push never landed.
      await _enqueuePutPlan();
      _scheduleSync();
    }
    await storage.setPlanVersion(res.version);
  }

  Future<void> _adoptServerPlan(Plan? plan, int version) async {
    await storage.setPlanVersion(version);
    if (plan == null) return;
    _serverTemplate = _templateKey(plan);
    _viewModel?.adoptServerPlan(plan);
  }

  /// Restores history on a reinstall or a new phone. Local edits and
  /// tombstones win over the server copy.
  Future<void> _pullSessions(String secret) async {
    final vm = _viewModel;
    if (vm == null) return;
    try {
      vm.mergeServerSessions(await api!.getSessions(secret));
    } on ApiException catch (e) {
      debugPrint('sync: sessions: $e');
    }
  }

  /// Keeps the paywall and the held-edit card in step with the server. A
  /// failure here never blocks plan sync.
  Future<void> _refreshEntitlement(String secret) async {
    final vm = _viewModel;
    if (vm == null) return;
    try {
      vm.setEntitlement(await api!.getEntitlement(secret));
      vm.setHeldEdits(await api!.listHeldEdits(secret));
    } on ApiException catch (e) {
      debugPrint('sync: entitlement: $e');
    }
  }

  // ---- undo ----

  /// [RemoteUndo] for the view model: undoes on the server and returns the
  /// restored plan. On failure it shows a message and rethrows so the view
  /// model leaves the change in place.
  Future<Plan?> undoRemote(PlanChange change) async {
    final client = api;
    final secret = _secret;
    if (client == null || secret == null) return null;
    final vm = _viewModel;
    try {
      final res = await client.undoChange(secret, change.id);
      await storage.setPlanVersion(res.version);
      final plan = res.plan;
      if (plan != null) _serverTemplate = _templateKey(plan);
      return plan;
    } on ConflictException catch (e) {
      await _adoptServerPlan(e.plan, e.version);
      vm?.dismissChange(change.id);
      vm?.showMessage('Plan changed since — showing latest');
      rethrow;
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await _forgetAccount();
      } else if (e.isNetworkError) {
        vm?.showMessage("Couldn't undo — you're offline");
      } else {
        vm?.showMessage("Couldn't undo: ${e.message}");
      }
      rethrow;
    }
  }

  // ---- SyncDelegate: AI connections ----

  @override
  Future<NewAiConnection> connectAi({
    required String clientName,
    required bool canWrite,
  }) async {
    final secret = await register();
    final created = await _guard(
      () =>
          api!.createToken(secret, clientName: clientName, canWrite: canWrite),
    );
    // Upload the plan before the user pastes the URL into their AI.
    await sync();
    return NewAiConnection(
      ai: ConnectedAi(
        id: created.id,
        name: clientName,
        lastUsed: 'never',
        canRead: true,
        canWrite: canWrite,
      ),
      mcpUrl: created.mcpUrl,
    );
  }

  @override
  Future<List<ConnectedAi>> listAis() async {
    final secret = _secret;
    if (api == null || secret == null) return [];
    final tokens = await _guard(() => api!.listTokens(secret));
    return tokens.where((t) => !t.revoked).map(connectedAiFromToken).toList();
  }

  @override
  Future<ConnectedAi> setAiWriteAccess(String id, bool canWrite) async {
    final token = await _guard(
      () => api!.updateTokenScopes(_requireSecret(), id, canWrite: canWrite),
    );
    return connectedAiFromToken(token);
  }

  @override
  Future<void> revokeAi(String id) async {
    await _guard(() => api!.revokeToken(_requireSecret(), id));
  }

  @override
  Future<void> revokeAllAis() async {
    await _guard(() => api!.revokeAllTokens(_requireSecret()));
  }

  static ConnectedAi connectedAiFromToken(AiToken token, {DateTime? now}) {
    return ConnectedAi(
      id: token.id,
      name: token.clientName,
      lastUsed: lastUsedLabel(token.lastUsedAt, now: now),
      canRead: token.canRead,
      canWrite: token.canWrite,
    );
  }

  /// "never", "just now", "5 min ago", "3 h ago", "2 d ago".
  static String lastUsedLabel(DateTime? time, {DateTime? now}) {
    if (time == null) return 'never';
    final diff = (now ?? DateTime.now()).difference(time);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inHours < 1) return '${diff.inMinutes} min ago';
    if (diff.inDays < 1) return '${diff.inHours} h ago';
    return '${diff.inDays} d ago';
  }

  // ---- SyncDelegate: entitlement & billing ----

  @override
  Future<Entitlement?> fetchEntitlement() async {
    final secret = _secret;
    if (api == null || secret == null) return null;
    return _guard(() => api!.getEntitlement(secret));
  }

  @override
  Future<Entitlement> startTrial() async {
    final secret = await register();
    final entitlement = await _guard(() => api!.startTrial(secret));
    _viewModel?.setEntitlement(entitlement);
    return entitlement;
  }

  @override
  Future<Entitlement> verifyPurchase({
    required String platform,
    required String productId,
    required String receipt,
  }) async {
    final secret = await register();
    final entitlement = await _guard(
      () => api!.verifyPurchase(
        secret,
        platform: platform,
        productId: productId,
        receipt: receipt,
      ),
    );
    _viewModel?.setEntitlement(entitlement);
    return entitlement;
  }

  @override
  Future<List<HeldAiEdit>> listHeldEdits() async {
    final secret = _secret;
    if (api == null || secret == null) return [];
    return _guard(() => api!.listHeldEdits(secret));
  }

  @override
  Future<Plan?> applyHeldEdit(String id) async {
    final secret = _requireSecret();
    final applied = await _guard(() => api!.applyHeldEdit(secret, id));
    await storage.setPlanVersion(applied.version);
    final plan = applied.plan;
    if (plan != null) _serverTemplate = _templateKey(plan);
    return plan;
  }

  @override
  Future<void> dismissHeldEdit(String id) async {
    final secret = _secret;
    if (api == null || secret == null) return;
    await _guard(() => api!.dismissHeldEdit(secret, id));
  }

  @override
  Future<String?> createRecoveryCode() async {
    final secret = await register();
    return _guard(() => api!.createRecoveryCode(secret));
  }

  @override
  Future<bool> recoverAccount(String code) async {
    if (api == null) return false;
    try {
      final recovered = await api!.recoverAccount(code.trim());
      await secrets.write(deviceSecretKey, recovered.deviceSecret);
      _secret = recovered.deviceSecret;
      _serverTemplate = null;
      await storage.setUserId(recovered.userId);
      await storage.setPlanVersion(0);
      await _viewModel?.accountRestored();
      await sync();
      return true;
    } on ApiException {
      return false;
    }
  }

  // ---- account deletion ----

  @override
  Future<bool> deleteAccount() async {
    try {
      await _load();
      final secret = _secret;
      if (api == null || secret == null) {
        await _clearCredentials();
        return true;
      }
      try {
        await api!.deleteAccount(secret);
        await _clearCredentials();
        return true;
      } on ApiException catch (e) {
        if (e.isUnauthorized || e.statusCode == 404) {
          await _clearCredentials();
          return true;
        }
        // Offline: keep only the secret the queued delete needs (saved
        // before the device secret goes, so a crash cannot lose both).
        await secrets.write(pendingDeleteSecretKey, secret);
        _pendingDeleteSecret = secret;
        await _clearCredentials();
        await storage.setOutbox([
          {'type': opDeleteAccount, 'seq': _nextSeq()},
        ]);
        return false;
      }
    } catch (e) {
      debugPrint('sync: deleteAccount failed: $e');
      return false;
    }
  }

  Future<void> _flushPendingDelete() async {
    final secret = _pendingDeleteSecret;
    if (secret == null) {
      final ops = storage.getOutbox();
      if (ops.any((o) => o['type'] == opDeleteAccount)) {
        await storage.setOutbox(
          ops.where((o) => o['type'] != opDeleteAccount).toList(),
        );
      }
      return;
    }
    try {
      await api!.deleteAccount(secret);
    } on ApiException catch (e) {
      if (!e.isUnauthorized && e.statusCode != 404) return;
    }
    await secrets.write(pendingDeleteSecretKey, null);
    _pendingDeleteSecret = null;
    await storage.setOutbox(
      storage.getOutbox().where((o) => o['type'] != opDeleteAccount).toList(),
    );
  }

  Future<void> _clearCredentials() async {
    _secret = null;
    _serverTemplate = null;
    await secrets.write(deviceSecretKey, null);
    await storage.setUserId(null);
    await storage.setPlanVersion(0);
    await storage.setOutbox(
      storage.getOutbox().where((o) => o['type'] == opDeleteAccount).toList(),
    );
  }

  /// The server no longer knows this device (401): drop to no account.
  Future<void> _forgetAccount() async {
    await _clearCredentials();
    await _viewModel?.accountRemoved();
  }

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on ApiException catch (e) {
      if (e.isUnauthorized) await _forgetAccount();
      rethrow;
    }
  }

  ApiClient _requireApi() {
    final client = api;
    if (client == null) {
      throw const ApiException(0, 'Server not configured');
    }
    return client;
  }

  String _requireSecret() {
    _requireApi();
    final secret = _secret;
    if (secret == null) throw StateError('Not connected');
    return secret;
  }
}
