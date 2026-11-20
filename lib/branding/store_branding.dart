import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Public visual metadata only. Never contains accounts, tokens or business data.
class StoreBranding {
  const StoreBranding(
      {required this.storeId,
      required this.slug,
      required this.name,
      required this.version,
      required this.customized,
      required this.primary,
      required this.secondary,
      this.invoiceLabel,
      this.logo});
  final String storeId, slug, name;
  final int version;
  final bool customized;
  final Color primary, secondary;
  final String? invoiceLabel;
  final Uint8List? logo;
  static const legacyPrimary = Color(0xff6b65bd);
  static const legacySecondary = Color(0xff0f0f31);

  static StoreBranding? parse(Object? value, {String? storeId, String? slug}) {
    if (value is! Map ||
        value['schema_version'] != 1 ||
        value['version'] is! int ||
        value['version'] < 1 ||
        value['store_id'] is! String ||
        value['store_slug'] is! String ||
        (storeId != null && value['store_id'] != storeId) ||
        (slug != null && value['store_slug'] != slug)) return null;
    final name = value['display_name'];
    final primary = color(value['primary_color']),
        secondary = color(value['secondary_color']);
    if (name is! String ||
        name.trim().isEmpty ||
        name.length > 100 ||
        primary == null ||
        secondary == null ||
        contrast(primary, Colors.white) < 3 ||
        contrast(secondary, Colors.white) < 4.5) return null;
    Uint8List? logo;
    final encoded = value['logo_base64'];
    if (encoded is String && encoded.length <= 262144) {
      try {
        final bytes = base64Decode(encoded);
        if (bytes.length >= 24 &&
            bytes.length <= 196608 &&
            const [137, 80, 78, 71, 13, 10, 26, 10]
                .asMap()
                .entries
                .every((e) => bytes[e.key] == e.value)) {
          final header = ByteData.sublistView(bytes);
          final width = header.getUint32(16), height = header.getUint32(20);
          if (width > 0 && height > 0 && width <= 1024 && height <= 1024)
            logo = bytes;
        }
      } on FormatException {/* Use the local logo fallback. */}
    }
    final label = value['invoice_label'];
    return StoreBranding(
        storeId: value['store_id'],
        slug: value['store_slug'],
        name: name.trim(),
        version: value['version'],
        customized: value['customized'] == true,
        primary: primary,
        secondary: secondary,
        logo: logo,
        invoiceLabel: label is String && label.length <= 160 ? label : null);
  }

  Map<String, dynamic> toJson() => {
        'schema_version': 1,
        'store_id': storeId,
        'store_slug': slug,
        'display_name': name,
        'version': version,
        'customized': customized,
        'primary_color': hex(primary),
        'secondary_color': hex(secondary),
        'invoice_label': invoiceLabel,
        'logo_base64': logo == null ? null : base64Encode(logo!),
        'splash_policy': 'preserve_original'
      };
  static Color? color(Object? value) =>
      value is String && RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(value)
          ? Color(0xff000000 | int.parse(value.substring(1), radix: 16))
          : null;
  static String hex(Color value) =>
      '#${(value.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, '0').toUpperCase()}';
  static double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (math.max(x, y) + .05) / (math.min(x, y) + .05);
  }

  static Color on(Color color) =>
      contrast(color, Colors.white) >= contrast(color, Colors.black)
          ? Colors.white
          : Colors.black;
}

/// Per-environment/per-store cache; last branding is visual, never a login.
class BrandingCache {
  BrandingCache(
      {required this.environment, required this.read, required this.write});
  final String environment;
  final String? Function(String) read;
  final Future<void> Function(String, String) write;
  String get _prefix => 'branding-v1|$environment|';
  StoreBranding? forStore(String id) =>
      _decode(read('${_prefix}store|$id'), storeId: id);
  StoreBranding? forSlug(String slug) =>
      _decode(read('${_prefix}slug|$slug'), slug: slug);
  StoreBranding? get last {
    final id = read('${_prefix}last');
    return id == null ? null : forStore(id);
  }

  StoreBranding? _decode(String? raw, {String? storeId, String? slug}) {
    if (raw == null || raw.length > 270000) return null;
    try {
      return StoreBranding.parse(jsonDecode(raw), storeId: storeId, slug: slug);
    } on FormatException {
      return null;
    }
  }

  Future<void> save(StoreBranding brand) async {
    final previous = forStore(brand.storeId);
    if (previous != null && previous.version > brand.version) return;
    final raw = jsonEncode(brand.toJson());
    await write('${_prefix}store|${brand.storeId}', raw);
    await write('${_prefix}slug|${brand.slug}', raw);
    await write('${_prefix}last', brand.storeId);
  }
}

class BrandingTheme {
  static ThemeData apply(ThemeData base, StoreBranding? brand) {
    if (brand == null || !brand.customized) return base;
    var primary = brand.primary;
    if (base.brightness == Brightness.dark &&
        StoreBranding.contrast(primary, base.colorScheme.surface) < 3) {
      primary = Color.lerp(primary, Colors.white, .55)!;
    }
    final secondary = base.brightness == Brightness.dark
        ? Color.lerp(brand.secondary, Colors.white, .65)!
        : brand.secondary;
    final container = Color.alphaBlend(
        primary.withValues(alpha: .14), base.colorScheme.surface);
    return base.copyWith(
        primaryColor: primary,
        secondaryHeaderColor: secondary,
        colorScheme: base.colorScheme.copyWith(
            primary: primary,
            onPrimary: StoreBranding.on(primary),
            secondary: secondary,
            onSecondary: StoreBranding.on(secondary),
            primaryContainer: container,
            onPrimaryContainer: StoreBranding.on(container)),
        progressIndicatorTheme:
            base.progressIndicatorTheme.copyWith(color: primary),
        textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: primary)));
  }
}

class BrandingScope extends InheritedWidget {
  const BrandingScope(
      {super.key, required this.branding, required super.child});
  final StoreBranding? branding;
  static StoreBranding? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<BrandingScope>()?.branding;
  static Color accent(BuildContext context, Color fallback) =>
      of(context)?.customized == true
          ? Theme.of(context).colorScheme.primary
          : fallback;
  static Color secondary(BuildContext context, Color fallback) =>
      of(context)?.customized == true
          ? Theme.of(context).colorScheme.secondary
          : fallback;
  @override
  bool updateShouldNotify(BrandingScope oldWidget) =>
      !identical(branding, oldWidget.branding);
}

class StoreBrandLogo extends StatelessWidget {
  const StoreBrandLogo(
      {super.key,
      required this.branding,
      required this.fallback,
      this.width,
      this.height});
  final StoreBranding? branding;
  final Widget fallback;
  final double? width, height;
  @override
  Widget build(BuildContext context) {
    final brand = branding;
    if (brand == null || !brand.customized) return fallback;
    Widget missing() => FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.storefront_outlined,
              size: 42, color: Theme.of(context).colorScheme.primary),
          Text(brand.name, style: Theme.of(context).textTheme.bodyMedium)
        ]));
    return SizedBox(
        width: width,
        height: height,
        child: brand.logo == null
            ? missing()
            : Image.memory(brand.logo!,
                fit: BoxFit.contain,
                gaplessPlayback: false,
                errorBuilder: (_, __, ___) => missing()));
  }
}
