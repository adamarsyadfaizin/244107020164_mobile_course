import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../domain/repositories/api_key_repository.dart';

/// API key disimpan terenkripsi (Android Keystore / iOS Keychain), tidak
/// pernah di source code atau SharedPreferences.
class SecureApiKeyRepository implements ApiKeyRepository {
  SecureApiKeyRepository([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'gemini_api_key';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> save(String key) => _storage.write(key: _key, value: key.trim());

  @override
  Future<void> delete() => _storage.delete(key: _key);
}
