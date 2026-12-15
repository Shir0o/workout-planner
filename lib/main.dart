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
import 'ui/views/today_view.dart';

void main() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  WidgetsFlutterBinding.ensureInitialized();
  final storageService = await LocalStorageService.init();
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

class _WorkoutPlannerAppState extends State<WorkoutPlannerApp> {
  late final WorkoutViewModel _viewModel;

  @override
  void initState() {
    super.initState();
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

  @override
  void dispose() {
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
