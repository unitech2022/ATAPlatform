import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// بيحفظ كلمة سر الراوتر مشفّرة على الموبايل (Android Keystore / iOS Keychain).
/// محتاجينها عشان الفحص في الخلفية يقدر يدخل على الراوتر لوحده.
class CredentialStore {
  static const _key = 'router_password';
  final _storage = const FlutterSecureStorage();

  Future<String?> read() async {
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String password) => _storage.write(key: _key, value: password);

  Future<void> clear() => _storage.delete(key: _key);
}
