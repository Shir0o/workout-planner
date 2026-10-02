import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/services/local_storage_service.dart';
import 'ui/theme/app_theme.dart';
import 'ui/view_models/workout_view_model.dart';
import 'ui/views/onboarding_view.dart';
import 'ui/views/today_view.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storageService = await LocalStorageService.init();
  runApp(WorkoutPlannerApp(storageService: storageService));
}

class WorkoutPlannerApp extends StatelessWidget {
  final LocalStorageService? storageService;

  const WorkoutPlannerApp({super.key, this.storageService});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<WorkoutViewModel>(
      create: (_) => WorkoutViewModel(storageService: storageService),
      child: MaterialApp(
        title: 'Workout Planner',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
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
