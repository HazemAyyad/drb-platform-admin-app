import 'dart:convert';
import 'package:crypto/crypto.dart';

class PlatformEnvironment {
  PlatformEnvironment(String address, {this.allowLocalHttp = false})
      : root = _validate(address, allowLocalHttp);

  factory PlatformEnvironment.fromBuild() => PlatformEnvironment(
        const String.fromEnvironment('RETAIL_PLATFORM_URL'),
        allowLocalHttp: const bool.fromEnvironment('RETAIL_ALLOW_LOCAL_HTTP'),
      );

  final Uri root;
  final bool allowLocalHttp;
  String get api => root.resolve('api/').toString();
  String get identity => root.resolve('api/platform/').toString();
  String get storageKey =>
      sha256.convert(utf8.encode(root.toString())).toString().substring(0, 20);

  static Uri _validate(String value, bool local) {
    final uri = Uri.tryParse(value.trim());
    final host = uri?.host.toLowerCase() ?? '';
    final localHost = host == 'localhost' ||
        host == '127.0.0.1' ||
        host == '10.0.2.2' ||
        host.startsWith('192.168.') ||
        host.startsWith('10.');
    if (uri == null ||
        !uri.hasAuthority ||
        host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.pathSegments.any((s) => s == '..') ||
        (uri.scheme != 'https' &&
            !(uri.scheme == 'http' && local && localHost))) {
      throw const FormatException(
          'اضبط RETAIL_PLATFORM_URL بعنوان HTTPS للمنصة.');
    }
    return uri.replace(
        path: uri.path.endsWith('/') ? uri.path : '${uri.path}/');
  }

  bool owns(Uri uri) =>
      uri.origin == root.origin && uri.path.startsWith(root.path);
}
