import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:uuid/uuid.dart';

/// A random per-install identifier keeps repeated openings from counting as
/// additional devices. Never send a hardware identifier or push token.
Future<Map<String, dynamic>?> installedDrbVersion() async {
  final platform = defaultTargetPlatform.name.toLowerCase();
  if (kIsWeb || !{'android', 'ios', 'windows'}.contains(platform)) return null;
  final info = await PackageInfo.fromPlatform();
  final box = GetStorage('retail_branding');
  const key = 'drb_installation_id';
  var id = box.read<String>(key);
  if (id == null) {
    id = const Uuid().v4();
    await box.write(key, id);
  }
  return {
    'installation': id,
    'platform': platform,
    'version': info.version,
    'build': int.parse(info.buildNumber)
  };
}
