import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../lib/branding/store_branding.dart';

Map<String, dynamic> brandingFixture(String id, {int version = 2}) => {
      'schema_version': 1,
      'store_id': id,
      'store_slug': 'store-$id',
      'display_name': 'Store $id',
      'version': version,
      'customized': true,
      'primary_color': id == 'a' ? '#00796B' : '#AD1457',
      'secondary_color': '#172B4D',
      'splash_policy': 'preserve_original',
    };

void main() {
  test('metadata rejects cross-store, malformed colors and future schemas', () {
    expect(StoreBranding.parse(brandingFixture('a'), storeId: 'b'), isNull);
    expect(StoreBranding.parse(brandingFixture('a'), slug: 'store-b'), isNull);
    expect(StoreBranding.parse({...brandingFixture('a'), 'schema_version': 99}),
        isNull);
    expect(
        StoreBranding.parse(
            {...brandingFixture('a'), 'secondary_color': '#CCCCCC'}),
        isNull);
    expect(
        StoreBranding.parse(
            {...brandingFixture('a'), 'primary_color': '#FFFFFF'}),
        isNull);
    expect(
        StoreBranding.parse({
          ...brandingFixture('a'),
          'logo_base64': 'https://dr-bike.shop/logo.png'
        })!
            .logo,
        isNull);
  });

  test(
      'persistent metadata is isolated by environment and store across restart',
      () async {
    final disk = <String, String>{};
    BrandingCache cache(String env) => BrandingCache(
        environment: env,
        read: (key) => disk[key],
        write: (key, value) async {
          disk[key] = value;
        });
    final a = StoreBranding.parse(brandingFixture('a'))!,
        b = StoreBranding.parse(brandingFixture('b'))!;
    await cache('https://platform.test/').save(a);
    await cache('https://platform.test/').save(b);
    final restarted = cache('https://platform.test/');
    expect(restarted.forStore('a')!.primary, a.primary);
    expect(restarted.forStore('b')!.name, 'Store b');
    expect(restarted.last!.storeId, 'b');
    expect(cache('https://other.test/').forStore('a'), isNull);
    await restarted
        .save(StoreBranding.parse(brandingFixture('b', version: 1))!);
    expect(restarted.forStore('b')!.version, 2);
  });

  test('default Doctor Bike theme stays identical; custom themes keep contrast',
      () {
    final base = ThemeData.light();
    final fallback =
        StoreBranding.parse({...brandingFixture('a'), 'customized': false})!;
    expect(identical(BrandingTheme.apply(base, fallback), base), isTrue);
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final theme = BrandingTheme.apply(ThemeData(brightness: brightness),
          StoreBranding.parse(brandingFixture('a'))!);
      expect(
          StoreBranding.contrast(
              theme.colorScheme.primary, theme.colorScheme.onPrimary),
          greaterThanOrEqualTo(4.5));
      expect(
          StoreBranding.contrast(
              theme.colorScheme.primary, theme.colorScheme.surface),
          greaterThanOrEqualTo(3));
    }
  });
}
