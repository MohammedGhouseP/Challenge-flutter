import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Thin wrapper around [FlutterSecureStorage]. Use this for anything
/// that smells like PII or an auth artifact (tokens, refresh tokens,
/// session JSON, sensitive user preferences). For UI-only prefs
/// (theme choice, onboarding seen) keep using SharedPreferences.
///
/// Backed by:
///   - Android: AES-encrypted SharedPreferences via EncryptedSharedPreferences
///   - iOS:     Keychain (after-first-unlock, this-device-only)
///
/// All reads can return null when the key is missing or platform
/// storage hasn't been initialized yet.
class SecureStorageService {
  SecureStorageService._();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  static FlutterSecureStorage get instance => _storage;

  static Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  static Future<String?> read(String key) => _storage.read(key: key);

  static Future<void> delete(String key) => _storage.delete(key: key);

  static Future<void> clear() => _storage.deleteAll();
}

/// Drop-in [LocalStorage] for `supabase_flutter` that persists the
/// Supabase session to the platform-secure keystore instead of
/// SharedPreferences (which stores plaintext on Android < 11 and is
/// readable on rooted devices).
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage();

  static const _sessionKey = 'supabase.auth.session';

  final FlutterSecureStorage _store = SecureStorageService.instance;

  @override
  Future<void> initialize() async {
    // FlutterSecureStorage has no async init step; the call exists so
    // platforms that need warm-up can hook in. Nothing to do here.
  }

  @override
  Future<String?> accessToken() => _store.read(key: _sessionKey);

  @override
  Future<bool> hasAccessToken() async =>
      (await _store.read(key: _sessionKey)) != null;

  @override
  Future<void> persistSession(String persistSessionString) =>
      _store.write(key: _sessionKey, value: persistSessionString);

  @override
  Future<void> removePersistedSession() =>
      _store.delete(key: _sessionKey);
}
