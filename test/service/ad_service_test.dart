import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/service/ad_service.dart';

void main() {
  test('uses Google test App Open and Interstitial IDs outside release builds', () {
    expect(AdService.appOpenAdUnitId, AdService.testAppOpenAdUnitId);
    expect(AdService.interstitialAdUnitId, AdService.testInterstitialAdUnitId);
  });

  test('showNewGameAdThen invokes callback immediately once in tests', () {
    final service = AdService();
    addTearDown(service.dispose);
    service.start();

    var calls = 0;
    service.showNewGameAdThen(() {
      calls++;
    });

    expect(calls, 1);
  });
}
