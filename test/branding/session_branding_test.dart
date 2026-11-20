import 'package:flutter_test/flutter_test.dart';
import 'package:doctorbike/branding/store_branding.dart';
import 'package:doctorbike/platform/platform_session.dart';
import 'package:doctorbike/platform/tenant_scope.dart';
import '../platform/platform_session_test.dart' show PlatformFixture;
import 'store_branding_test.dart' show brandingFixture;

void main() {
  test(
      'offline restart keeps only visual branding and recovers central identity before reentering a store',
      () async {
    final disk = <String, String>{};
    BrandingCache cache() => BrandingCache(
        environment: 'https://platform.example/',
        read: (key) => disk[key],
        write: (key, value) async {
          disk[key] = value;
        });
    final first = PlatformFixture(brandingCache: cache());
    first.brands.addAll({'a': brandingFixture('a'), 'b': brandingFixture('b')});
    await first.login(remember: true);
    await first.enter('b');
    final centralToken = first.storage.value;
    first.dispose();
    final restarted = PlatformFixture(brandingCache: cache())..offline = true;
    restarted.brands
        .addAll({'a': brandingFixture('a'), 'b': brandingFixture('b')});
    restarted.storage.value = centralToken;
    await restarted.session.restore();
    expect(restarted.session.stage, PlatformStage.unavailable);
    expect(restarted.session.branding!.storeId, 'b');
    expect(PlatformRuntime.branding, isNull);
    expect(PlatformRuntime.lease, isNull);
    expect(restarted.session.localUser, isNull);
    restarted.offline = false;
    await restarted.session.chooseAnother();
    expect(restarted.session.account!['id'], 'central-owner');
    expect(restarted.session.branding, isNull);
    await restarted.enter('a');
    expect(restarted.session.ready, isTrue);
    expect(PlatformRuntime.branding!.storeId, 'a');
    expect(restarted.session.localUser!['user']['name'], 'Owner a');
    restarted.dispose();
    PlatformRuntime.environment = null;
  });
}
