import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

/// Displays an anchored AdMob banner on Android while staying inactive in tests and non-Android
/// builds.
///
/// Uses Google's official test banner ID outside release builds so testing never triggers invalid
/// clicks on live ads.
class const AdBanner({super.key}) extends StatefulWidget {
  static const testBannerAdUnitId = 'ca-app-pub-3940256099942544/6300978111';
  static const releaseBannerAdUnitId = String.fromEnvironment(
    'ADMOB_BANNER_UNIT_ID',
    defaultValue: 'ca-app-pub-5874766696576185/3178364380',
  );

  /// Active banner unit ID: live unit in release mode, Google test unit otherwise.
  static String get bannerAdUnitId => kReleaseMode ? releaseBannerAdUnitId : testBannerAdUnitId;

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState() extends State<AdBanner> {
  static Future<InitializationStatus>? _initFuture;

  BannerAd? _bannerAd;
  bool _isLoaded = false;

  bool get _isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  Future<void> _ensureInitialized() async {
    _initFuture ??= MobileAds.instance.initialize();
    await _initFuture;
  }

  @override
  void initState() {
    super.initState();
    if (_isSupported) {
      _loadBanner();
    }
  }

  Future<void> _loadBanner() async {
    try {
      await _ensureInitialized();
      if (!mounted) return;
      final bannerAd = BannerAd(
        adUnitId: AdBanner.bannerAdUnitId,
        size: AdSize.banner,
        request: const AdRequest(),
        listener: BannerAdListener(
          onAdLoaded: (ad) {
            if (!mounted) {
              ad.dispose();
              return;
            }
            setState(() {
              _isLoaded = true;
            });
          },
          onAdFailedToLoad: (ad, error) {
            ad.dispose();
            debugPrint('AdBanner failed to load: $error');
            if (mounted) {
              setState(() {
                _bannerAd = null;
                _isLoaded = false;
              });
            }
          },
        ),
      );
      _bannerAd = bannerAd;
      await bannerAd.load();
    } catch (error) {
      debugPrint('AdBanner initialization error: $error');
    }
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    _bannerAd = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bannerAd = _bannerAd;
    if (!_isLoaded || bannerAd == null) {
      return const SizedBox.shrink();
    }
    return SafeArea(
      top: false,
      child: Center(
        child: SizedBox(
          width: bannerAd.size.width.toDouble(),
          height: bannerAd.size.height.toDouble(),
          child: AdWidget(ad: bannerAd),
        ),
      ),
    );
  }
}
