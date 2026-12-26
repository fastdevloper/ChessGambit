import 'package:flutter_test/flutter_test.dart';
import 'package:lichess_mobile/src/widgets/ad_banner.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('uses Google test banner unit ID outside release builds', () {
    expect(AdBanner.bannerAdUnitId, AdBanner.testBannerAdUnitId);
    expect(AdBanner.releaseBannerAdUnitId, 'ca-app-pub-5874766696576185/3178364380');
  });

  testWidgets('renders empty placeholder in test environment', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AdBanner())));

    final banner = find.byType(AdBanner);
    expect(banner, findsOneWidget);
    expect(find.descendant(of: banner, matching: find.byType(SizedBox)), findsOneWidget);
    expect(find.descendant(of: banner, matching: find.byType(SafeArea)), findsNothing);
  });
}
