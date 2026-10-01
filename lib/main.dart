import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'ui/theme/app_theme.dart';
import 'ui/view_models/workout_view_model.dart';
import 'ui/views/today_view.dart';

void main() {
  runApp(const WorkoutPlannerApp());
}

class WorkoutPlannerApp extends StatelessWidget {
  const WorkoutPlannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider<WorkoutViewModel>(
      create: (_) => WorkoutViewModel(),
      child: MaterialApp(
        title: 'Workout Planner',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.darkTheme,
        home: Consumer<WorkoutViewModel>(
          builder: (context, viewModel, _) {
            return TodayView(viewModel: viewModel);
          },
        ),
      ),
    );
  }
}
