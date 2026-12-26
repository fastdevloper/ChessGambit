import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/service/ad_service.dart';

void main() {
  test('uses Google test App Open and Interstitial IDs outside release builds', () {
    expect(AdService.appOpenAdUnitId, AdService.testAppOpenAdUnitId);
    expect(AdService.interstitialAdUnitId, AdService.testInterstitialAdUnitId);
    expect(AdService.releaseAppOpenAdUnitId, 'ca-app-pub-5874766696576185/1900583919');
    expect(AdService.releaseInterstitialAdUnitId, 'ca-app-pub-5874766696576185/5201534672');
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
