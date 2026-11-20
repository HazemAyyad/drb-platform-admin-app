import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class CentralSessionStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

class SecureCentralSessionStore implements CentralSessionStore {
  SecureCentralSessionStore(String environmentKey)
      : _key = 'retail_platform_$environmentKey';
  final String _key;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  // Web sessions remain memory-only; no localStorage fallback for credentials.
  String? _web;
  @override
  Future<String?> read() async =>
      kIsWeb ? _web : await _storage.read(key: _key);
  @override
  Future<void> write(String value) async {
    if (kIsWeb) {
      _web = value;
    } else {
      await _storage.write(key: _key, value: value);
    }
  }

  @override
  Future<void> clear() async {
    _web = null;
    if (!kIsWeb) await _storage.delete(key: _key);
  }
}
