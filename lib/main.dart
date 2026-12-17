import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import 'config/api_config.dart';
import 'config/feature_flags.dart';
import 'data/services/api_client.dart';
import 'data/services/billing_gateway.dart';
import 'data/services/local_storage_service.dart';
import 'data/services/secret_store.dart';
import 'data/services/sync_service.dart';
import 'ui/theme/app_theme.dart';
import 'ui/view_models/workout_view_model.dart';
import 'ui/views/onboarding_view.dart';
import 'ui/views/storage_error_view.dart';
import 'ui/views/today_view.dart';

void main() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  WidgetsFlutterBinding.ensureInitialized();
  await _start();
}

/// Opens storage and runs the app, or shows [StorageErrorApp] (with Retry)
/// if storage cannot be opened. The error is already reported by storage.
Future<void> _start() async {
  final LocalStorageService storageService;
  try {
    storageService = await LocalStorageService.init();
  } catch (_) {
    runApp(StorageErrorApp(onRetry: _start));
    return;
  }
  final syncService = SyncService(
    api: kApiBaseUrl.isEmpty ? null : ApiClient(baseUrl: kApiBaseUrl),
    storage: storageService,
    secrets: const SecureSecretStore(),
  );
  runApp(
    WorkoutPlannerApp(storageService: storageService, syncService: syncService),
  );
}

class WorkoutPlannerApp extends StatefulWidget {
  final LocalStorageService? storageService;

  /// Backend sync; null in tests and when running without storage.
  final SyncService? syncService;

  /// Theme override; the app ships dark-only, and UI audit tests use this to
  /// render the same root under a light theme.
  final ThemeData? theme;

  const WorkoutPlannerApp({
    super.key,
    this.storageService,
    this.syncService,
    this.theme,
  });

  @override
  State<WorkoutPlannerApp> createState() => _WorkoutPlannerAppState();
}

class _WorkoutPlannerAppState extends State<WorkoutPlannerApp>
    with WidgetsBindingObserver {
  late final WorkoutViewModel _viewModel;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _viewModel = WorkoutViewModel(
      storageService: widget.storageService,
      billing: kBusinessFeatures ? InAppPurchaseGateway() : null,
    );
    final sync = widget.syncService;
    if (sync != null) {
      sync.attach(_viewModel);
      sync.start();
    }
  }

  /// Gives queued storage writes the chance to finish before the OS may
  /// suspend or kill the app.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      widget.storageService?.flush();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.syncService?.stop();
    _viewModel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<WorkoutViewModel>.value(
      value: _viewModel,
      child: MaterialApp(
        title: 'Workout Planner',
        debugShowCheckedModeBanner: false,
        theme: widget.theme ?? AppTheme.darkTheme,
        home: Consumer<WorkoutViewModel>(
          builder: (context, viewModel, _) {
            if (!viewModel.isOnboardingComplete) {
              return OnboardingView(viewModel: viewModel);
            }
            return TodayView(viewModel: viewModel);
          },
        ),
      ),
    );
  }
}
