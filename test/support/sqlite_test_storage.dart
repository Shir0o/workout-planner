import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:workout_planner/data/services/local_storage_service.dart';

/// SQLite through FFI, without a background isolate (works under flutter_test).
DatabaseFactory testDatabaseFactory() {
  sqfliteFfiInit();
  return databaseFactoryFfiNoIsolate;
}

/// A database path in a fresh temp folder, deleted after the test.
String tempDatabasePath() {
  final dir = Directory.systemTemp.createTempSync('wp_sqlite_test_');
  addTearDown(() async {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return '${dir.path}/workout_planner.db';
}

/// The app's storage on SQLite, backed by a temp file, as the app opens it on
/// Android/iOS (including the one-time import from [SharedPreferences]).
/// Closed after the test.
Future<LocalStorageService> openSqliteTestStorage({String? path}) async {
  final prefs = await SharedPreferences.getInstance();
  final storage = await LocalStorageService.open(
    prefs,
    databaseFactory: testDatabaseFactory(),
    path: path ?? tempDatabasePath(),
  );
  addTearDown(() async => storage.sqlite?.close());
  return storage;
}
