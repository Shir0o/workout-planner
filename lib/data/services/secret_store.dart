import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Key/value store for credentials; tests use [MemorySecretStore].
abstract class SecretStore {
  Future<String?> read(String key);

  /// Writing null deletes the key.
  Future<void> write(String key, String? value);
}

class SecureSecretStore implements SecretStore {
  final FlutterSecureStorage _storage;

  const SecureSecretStore([this._storage = const FlutterSecureStorage()]);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String? value) => value == null
      ? _storage.delete(key: key)
      : _storage.write(key: key, value: value);
}

class MemorySecretStore implements SecretStore {
  final Map<String, String> values;

  MemorySecretStore([Map<String, String>? initial]) : values = {...?initial};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String? value) async {
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
  }
}
