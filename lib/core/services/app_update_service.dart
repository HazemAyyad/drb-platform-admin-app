import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../platform/tenant_scope.dart';

enum UpdateResult { available, current, failed }

class DrbRelease {
  const DrbRelease(this.title, this.message, this.url, this.mandatory);
  final String title, message;
  final Uri url;
  final bool mandatory;

  static DrbRelease? parse(Map<String, dynamic> data) {
    if (data['status'] != 'success' || data['has_update'] is! bool) {
      throw const FormatException();
    }
    if (data['has_update'] == false) return null;
    final url = Uri.parse(data['url'] as String);
    if (url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty) {
      throw const FormatException();
    }
    return DrbRelease(data['title'] as String, data['message'] as String, url,
        data['force_update'] as bool);
  }
}

class AppUpdateService {
  AppUpdateService._();
  static final instance = AppUpdateService._();
  final release = ValueNotifier<DrbRelease?>(null);
  final installed = ValueNotifier<String>('');
  Future<UpdateResult>? _pending;

  Future<UpdateResult> checkForUpdate() =>
      _pending ??= _check().whenComplete(() => _pending = null);

  Future<UpdateResult> _check() async {
    final env = PlatformRuntime.environment;
    final os = defaultTargetPlatform.name;
    if (kIsWeb || env == null || !['android', 'iOS', 'windows'].contains(os)) {
      return UpdateResult.failed;
    }
    final client = Dio(BaseOptions(
        baseUrl: env.identity,
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 5),
        followRedirects: false));
    try {
      final info = await PackageInfo.fromPlatform();
      installed.value = '${info.version} (${info.buildNumber})';
      final response = await client
          .get<Map<String, dynamic>>('public/app-update', queryParameters: {
        'platform': os.toLowerCase(),
        'current_version': info.version,
        'current_build': int.parse(info.buildNumber),
      });
      release.value = DrbRelease.parse(response.data!);
      return release.value == null
          ? UpdateResult.current
          : UpdateResult.available;
    } catch (_) {
      return UpdateResult.failed;
    } finally {
      client.close(force: true);
    }
  }
}

// Above the shop navigator so a session transition cannot dismiss the prompt.
class AppUpdateGate extends StatelessWidget {
  const AppUpdateGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<DrbRelease?>(
      valueListenable: AppUpdateService.instance.release,
      child: child,
      builder: (_, update, content) => Stack(fit: StackFit.expand, children: [
            ExcludeFocus(excluding: update != null, child: content!),
            if (update != null) ...[
              const ModalBarrier(dismissible: false, color: Colors.black54),
              _UpdateDialog(key: ObjectKey(update), update: update),
            ],
          ]));
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({super.key, required this.update});
  final DrbRelease update;
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  String? error;
  bool busy = false;

  Future<void> open() async {
    try {
      if (await launchUrl(widget.update.url,
          mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    if (mounted) setState(() => error = 'تعذّر فتح الرابط. حاول مجددًا.');
  }

  Future<void> retry() async {
    setState(() => busy = true);
    final result = await AppUpdateService.instance.checkForUpdate();
    if (!mounted) return;
    setState(() {
      busy = false;
      if (result == UpdateResult.failed) error = 'تعذّر الاتصال بالمنصة.';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          scrollable: true,
          title: Text(widget.update.title),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.update.message),
            if (error != null)
              Text(error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ]),
          actions: [
            if (!widget.update.mandatory)
              TextButton(
                  onPressed: () =>
                      AppUpdateService.instance.release.value = null,
                  child: const Text('لاحقاً'))
            else
              TextButton(
                  onPressed: busy ? null : retry,
                  child: const Text('إعادة التحقق')),
            FilledButton(onPressed: open, child: const Text('تحديث الآن')),
          ]);
}
