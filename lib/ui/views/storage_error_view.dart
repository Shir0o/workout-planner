import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shown instead of the app when local storage cannot be opened after the
/// move to SQLite. The app never falls back to the older copy then, since it
/// would hide newer data; Retry tries to open storage again.
class StorageErrorApp extends StatefulWidget {
  /// Opens storage again; completes when the attempt is over (a successful
  /// attempt replaces this app).
  final Future<void> Function() onRetry;

  const StorageErrorApp({super.key, required this.onRetry});

  @override
  State<StorageErrorApp> createState() => _StorageErrorAppState();
}

class _StorageErrorAppState extends State<StorageErrorApp> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Workout Planner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      home: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  "Couldn't open your saved data",
                  key: Key('storage-error-title'),
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Your workouts are still on this device. Nothing was '
                  'changed or deleted. Try again, or restart the phone if '
                  'this keeps happening.',
                ),
                const SizedBox(height: 24),
                FilledButton(
                  key: const Key('storage-error-retry'),
                  onPressed: _retrying ? null : _retry,
                  child: Text(_retrying ? 'Trying…' : 'Try again'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
