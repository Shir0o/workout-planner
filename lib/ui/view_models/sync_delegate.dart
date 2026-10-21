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

  /// True once this device has an account on the server.
  bool get isRegistered;

  /// A local edit changed the plan template; push it (debounced).
  void planEdited();

  /// A session was finished or edited; upload it.
  void sessionSaved(WorkoutSessionLog log);

  /// Registers the device if needed and creates an AI token.
  Future<NewAiConnection> connectAi({
    required String clientName,
    required bool canWrite,
  });

  Future<List<ConnectedAi>> listAis();
  Future<ConnectedAi> setAiWriteAccess(String id, bool canWrite);
  Future<void> revokeAi(String id);
  Future<void> revokeAllAis();

  /// Deletes the server account (queued when offline) and forgets the
  /// device credentials. Never throws.
  Future<void> deleteAccount();
}
