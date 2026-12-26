import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// App-wide provider managing AdMob App Open and New Game Interstitial ads.
final adServiceProvider = Provider<AdService>((ref) {
  final service = AdService();
  ref.onDispose(service.dispose);
  return service;
}, name: 'AdServiceProvider');

/// Manages AdMob initialization, App Open ads (on launch and background resume), and Interstitial
/// ads shown before starting a new game.
///
/// Outside release builds, Google's official Android test ad unit IDs are always used so testing
/// never produces invalid traffic on live ad units. In release builds, pass the real unit IDs via
/// `--dart-define=ADMOB_APP_OPEN_UNIT_ID=...` and `--dart-define=ADMOB_INTERSTITIAL_UNIT_ID=...`.
class AdService() {
  static const testAppOpenAdUnitId = 'ca-app-pub-3940256099942544/9257395921';
  static const testInterstitialAdUnitId = 'ca-app-pub-3940256099942544/1033173712';

  static const releaseAppOpenAdUnitId = String.fromEnvironment(
    'ADMOB_APP_OPEN_UNIT_ID',
    defaultValue: 'ca-app-pub-5874766696576185/1900583919',
  );
  static const releaseInterstitialAdUnitId = String.fromEnvironment(
    'ADMOB_INTERSTITIAL_UNIT_ID',
    defaultValue: 'ca-app-pub-5874766696576185/5201534672',
  );

  static const _appOpenMaxCacheAge = Duration(hours: 4);
  static const _appOpenMinBackground = Duration(seconds: 30);
  static const _interstitialCooldown = Duration(seconds: 45);

  /// Active App Open ad unit ID: live unit in release mode, Google test unit otherwise.
  static String get appOpenAdUnitId => kReleaseMode ? releaseAppOpenAdUnitId : testAppOpenAdUnitId;

  /// Active Interstitial ad unit ID: live unit in release mode, Google test unit otherwise.
  static String get interstitialAdUnitId =>
      kReleaseMode ? releaseInterstitialAdUnitId : testInterstitialAdUnitId;

  bool get _isSupported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  Future<InitializationStatus>? _initFuture;
  AppLifecycleListener? _lifecycleListener;

  AppOpenAd? _appOpenAd;
  DateTime? _appOpenLoadTime;
  bool _isLoadingAppOpen = false;
  bool _showAppOpenOnFirstLoad = true;

  InterstitialAd? _interstitialAd;
  bool _isLoadingInterstitial = false;
  DateTime? _lastInterstitialShownAt;

  bool _started = false;
  bool _disposed = false;
  bool _isShowingAd = false;
  bool _isInForeground = true;
  DateTime? _lastBackgroundAt;
  DateTime? _lastAdDismissedAt;

  /// Initializes the Mobile Ads SDK (on Android outside tests), listens for foreground transitions,
  /// and preloads App Open and Interstitial ads.
  void start() {
    if (_started || _disposed || !_isSupported) return;
    _started = true;

    _lifecycleListener = AppLifecycleListener(onStateChange: _onLifecycleChanged);
    unawaited(_initAndPreload());
  }

  Future<void> _initAndPreload() async {
    try {
      _initFuture ??= MobileAds.instance.initialize();
      await _initFuture;
      if (_disposed) return;
      await Future.wait([_loadAppOpenAd(), _loadInterstitialAd()]);
    } catch (error) {
      debugPrint('AdService initialization error: $error');
    }
  }

  void _onLifecycleChanged(AppLifecycleState state) {
    if (_disposed) return;
    switch (state) {
      case AppLifecycleState.resumed:
        final backgroundAt = _lastBackgroundAt;
        _lastBackgroundAt = null;
        _isInForeground = true;
        if (backgroundAt == null || _isShowingAd) return;
        if (DateTime.now().difference(backgroundAt) < _appOpenMinBackground) return;
        final dismissedAt = _lastAdDismissedAt;
        if (dismissedAt != null && DateTime.now().difference(dismissedAt) < _appOpenMinBackground) {
          return;
        }
        showAppOpenAdIfAvailable();
      case AppLifecycleState.paused:
        _isInForeground = false;
        if (!_isShowingAd) {
          _lastBackgroundAt = DateTime.now();
        }
      case AppLifecycleState.inactive:
      case AppLifecycleState.hidden:
      case AppLifecycleState.detached:
        break;
    }
  }

  bool get _isAppOpenAdAvailable {
    final loadTime = _appOpenLoadTime;
    return _appOpenAd != null &&
        loadTime != null &&
        DateTime.now().difference(loadTime) < _appOpenMaxCacheAge;
  }

  Future<void> _loadAppOpenAd() async {
    final unitId = appOpenAdUnitId;
    if (_disposed ||
        !_isSupported ||
        unitId.isEmpty ||
        _isLoadingAppOpen ||
        _isAppOpenAdAvailable) {
      return;
    }
    _isLoadingAppOpen = true;
    try {
      await AppOpenAd.load(
        adUnitId: unitId,
        request: const AdRequest(),
        adLoadCallback: AppOpenAdLoadCallback(
          onAdLoaded: (ad) {
            _isLoadingAppOpen = false;
            if (_disposed) {
              ad.dispose();
              return;
            }
            _appOpenAd?.dispose();
            _appOpenAd = ad;
            _appOpenLoadTime = DateTime.now();
            if (_showAppOpenOnFirstLoad) {
              _showAppOpenOnFirstLoad = false;
              if (_isInForeground && !_isShowingAd) {
                showAppOpenAdIfAvailable();
              }
            }
          },
          onAdFailedToLoad: (error) {
            _isLoadingAppOpen = false;
            _showAppOpenOnFirstLoad = false;
            debugPrint('AppOpenAd failed to load: $error');
          },
        ),
      );
    } catch (error) {
      _isLoadingAppOpen = false;
      _showAppOpenOnFirstLoad = false;
      debugPrint('AppOpenAd load error: $error');
    }
  }

  /// Shows a cached App Open ad if valid and no other fullscreen ad is visible.
  void showAppOpenAdIfAvailable() {
    if (_disposed || !_isSupported || _isShowingAd) return;
    if (!_isAppOpenAdAvailable) {
      _appOpenAd?.dispose();
      _appOpenAd = null;
      _appOpenLoadTime = null;
      unawaited(_loadAppOpenAd());
      return;
    }

    final ad = _appOpenAd!;
    _appOpenAd = null;
    _appOpenLoadTime = null;
    _isShowingAd = true;

    ad.fullScreenContentCallback = FullScreenContentCallback<AppOpenAd>(
      onAdDismissedFullScreenContent: (dismissedAd) {
        _isShowingAd = false;
        _lastAdDismissedAt = DateTime.now();
        dismissedAd.dispose();
        unawaited(_loadAppOpenAd());
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        _isShowingAd = false;
        _lastAdDismissedAt = DateTime.now();
        debugPrint('AppOpenAd failed to show: $error');
        failedAd.dispose();
        unawaited(_loadAppOpenAd());
      },
    );
    unawaited(ad.show());
  }

  Future<void> _loadInterstitialAd() async {
    final unitId = interstitialAdUnitId;
    if (_disposed ||
        !_isSupported ||
        unitId.isEmpty ||
        _isLoadingInterstitial ||
        _interstitialAd != null) {
      return;
    }
    _isLoadingInterstitial = true;
    try {
      await InterstitialAd.load(
        adUnitId: unitId,
        request: const AdRequest(),
        adLoadCallback: InterstitialAdLoadCallback(
          onAdLoaded: (ad) {
            _isLoadingInterstitial = false;
            if (_disposed) {
              ad.dispose();
              return;
            }
            _interstitialAd?.dispose();
            _interstitialAd = ad;
          },
          onAdFailedToLoad: (error) {
            _isLoadingInterstitial = false;
            debugPrint('InterstitialAd failed to load: $error');
          },
        ),
      );
    } catch (error) {
      _isLoadingInterstitial = false;
      debugPrint('InterstitialAd load error: $error');
    }
  }

  /// Shows a preloaded New Game interstitial if ready and past cooldown, then runs [onContinue]
  /// exactly once. Always calls [onContinue] immediately when unavailable or unsupported so game
  /// creation is never blocked.
  void showNewGameAdThen(VoidCallback onContinue) {
    var continued = false;
    void proceed() {
      if (continued) return;
      continued = true;
      onContinue();
    }

    if (_disposed || !_isSupported || _isShowingAd || interstitialAdUnitId.isEmpty) {
      proceed();
      return;
    }

    final lastShown = _lastInterstitialShownAt;
    if (lastShown != null && DateTime.now().difference(lastShown) < _interstitialCooldown) {
      proceed();
      return;
    }

    final ad = _interstitialAd;
    if (ad == null) {
      unawaited(_loadInterstitialAd());
      proceed();
      return;
    }

    _interstitialAd = null;
    _isShowingAd = true;
    _lastInterstitialShownAt = DateTime.now();

    ad.fullScreenContentCallback = FullScreenContentCallback<InterstitialAd>(
      onAdDismissedFullScreenContent: (dismissedAd) {
        _isShowingAd = false;
        _lastAdDismissedAt = DateTime.now();
        dismissedAd.dispose();
        unawaited(_loadInterstitialAd());
        proceed();
      },
      onAdFailedToShowFullScreenContent: (failedAd, error) {
        _isShowingAd = false;
        _lastAdDismissedAt = DateTime.now();
        debugPrint('InterstitialAd failed to show: $error');
        failedAd.dispose();
        unawaited(_loadInterstitialAd());
        proceed();
      },
    );
    unawaited(ad.show());
  }

  void dispose() {
    _disposed = true;
    _lifecycleListener?.dispose();
    _lifecycleListener = null;
    _appOpenAd?.dispose();
    _appOpenAd = null;
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }
}
