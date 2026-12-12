import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../../../core/services/theme_service.dart';
import '../../../../core/utils/assets_manger.dart';
import '../controller/splash_controller.dart';

class SplashScreen extends GetView<SplashController> {
  const SplashScreen({super.key, this.logo, this.backgroundColor});

  final Widget? logo;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(fit: StackFit.expand, children: [
        Center(
          child: logo ??
              Image.asset(
                ThemeService.isDark.value
                    ? AssetsManager.darkLogo
                    : AssetsManager.whiteLogo,
                height: double.infinity,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
        ),
        Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
                top: false,
                minimum: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: FutureBuilder<PackageInfo>(
                  future: PackageInfo.fromPlatform(),
                  builder: (context, snapshot) {
                    final info = snapshot.data;
                    if (info == null) return const SizedBox.shrink();
                    final background = backgroundColor ??
                        Theme.of(context).scaffoldBackgroundColor;
                    return Text(
                        'v${info.version}  •  Build ${info.buildNumber}',
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: ThemeData.estimateBrightnessForColor(
                                        background) ==
                                    Brightness.dark
                                ? Colors.white70
                                : const Color(0xFF62656B)));
                  },
                ))),
      ]),
    );
  }
}
