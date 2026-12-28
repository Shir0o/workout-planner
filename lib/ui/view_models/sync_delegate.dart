import '../../domain/models/models.dart';

/// A freshly created AI connection; [mcpUrl] carries the secret token and is
/// shown to the user once.
class NewAiConnection {
  final ConnectedAi ai;
  final String mcpUrl;
  const NewAiConnection({required this.ai, required this.mcpUrl});
}

/// What [WorkoutViewModel] needs from the backend (implemented by
/// `SyncService`), so the view model stays free of HTTP.
abstract class SyncDelegate {
  /// False when the app was built without `API_BASE_URL`.
  bool get isConfigured;

  /// Configured server origin (for example `https://api.example.com`), or
  /// empty when the app was built without a server.
  String get serverOrigin;

  /// True once this device has an account on the server.
  bool get isRegistered;

  /// A local edit changed the plan template; push it (debounced).
  void planEdited();

  /// A session was finished or edited; upload it.
  void sessionSaved(WorkoutSessionLog log);

  /// A session was deleted on this device; delete the server copy too.
  void sessionDeleted(String id);

  /// Registers the device if needed and creates an AI token.
  Future<NewAiConnection> connectAi({
    required String clientName,
    required bool canWrite,
  });

  Future<List<ConnectedAi>> listAis();
  Future<ConnectedAi> setAiWriteAccess(String id, bool canWrite);
  Future<void> revokeAi(String id);
  Future<void> revokeAllAis();

  /// The server's entitlement for this account, or null when there is no
  /// account yet.
  Future<Entitlement?> fetchEntitlement();

  /// Registers if needed and starts the one server-side trial.
  Future<Entitlement> startTrial();

  /// Sends a store receipt for verification and returns the new entitlement.
  Future<Entitlement> verifyPurchase({
    required String platform,
    required String productId,
    required String receipt,
  });

  Future<List<HeldAiEdit>> listHeldEdits();
  Future<Plan?> applyHeldEdit(String id);
  Future<void> dismissHeldEdit(String id);

  /// Rotates the account recovery code. Null when there is no account.
  Future<String?> createRecoveryCode();

  /// Attaches this device to the account behind [code]. False when rejected.
  Future<bool> recoverAccount(String code);

  /// Deletes the server account (queued when offline) and forgets the
  /// device credentials. Returns true when the server delete completed now
  /// (or there was nothing to delete), false when it is queued for later.
  /// Never throws.
  Future<bool> deleteAccount();
}
