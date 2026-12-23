import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';

/// AdMob completo: banner, intersticial, app-open, premiado e nativo.
/// App ID no AndroidManifest: ca-app-pub-5880219350817278~8076477663
class AdsService with WidgetsBindingObserver {
  AdsService._();
  static final AdsService instance = AdsService._();

  static const bool _useTestAds = false;
  static const _testBanner = 'ca-app-pub-3940256099942544/6300978111';
  static const _testInterstitial = 'ca-app-pub-3940256099942544/1033173712';
  static const _testRewarded = 'ca-app-pub-3940256099942544/5224354917';
  static const _testAppOpen = 'ca-app-pub-3940256099942544/9257395921';
  static const _testNative = 'ca-app-pub-3940256099942544/2247696110';
  static const _realBanner = 'ca-app-pub-5880219350817278/4137232652';
  static const _realInterstitial = 'ca-app-pub-5880219350817278/8133706382';
  static const _realRewarded = 'ca-app-pub-5880219350817278/6819236312';
  static const _realAppOpen = 'ca-app-pub-5880219350817278/8361450440';
  static const _realNative = 'ca-app-pub-5880219350817278/4253161963';
  static bool _ph(String id) => id.contains('0000000000');

  static const List<String> _testDeviceIds = ['B3EEABB8EE11C2BE770B684D95219ECB'];

  bool _init = false;
  bool get _supported => Platform.isAndroid || Platform.isIOS;
  bool adsRemoved = false;

  bool interstitialEnabled = true;
  bool appOpenEnabled = true;
  bool _showingFullScreenAd = false;

  InterstitialAd? _interstitial;
  bool _loadingInterstitial = false;
  AppOpenAd? _appOpenAd;
  DateTime? _lastAppOpenShown;

  static const int interstitialEvery = 8;
  int _actionsSinceLastAd = 0;
  DateTime? _lastInterstitialShown;

  String get bannerUnitId =>
      (_useTestAds || _ph(_realBanner)) ? _testBanner : _realBanner;
  String get _interstitialUnitId =>
      (_useTestAds || _ph(_realInterstitial)) ? _testInterstitial : _realInterstitial;
  String get _rewardedUnitId =>
      (_useTestAds || _ph(_realRewarded)) ? _testRewarded : _realRewarded;
  String get _appOpenUnitId =>
      (_useTestAds || _ph(_realAppOpen)) ? _testAppOpen : _realAppOpen;
  String get nativeUnitId =>
      (_useTestAds || _ph(_realNative)) ? _testNative : _realNative;

  void init() {
    if (_init || !_supported) return;
    _init = true;
    if (kDebugMode) {
      MobileAds.instance.updateRequestConfiguration(
          RequestConfiguration(testDeviceIds: _testDeviceIds));
    }
    MobileAds.instance.initialize();
    WidgetsBinding.instance.addObserver(this);
    if (interstitialEnabled) _preloadInterstitial();
    if (appOpenEnabled) _loadAppOpen();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) maybeShowAppOpen();
  }

  void _preloadInterstitial() {
    if (!_supported || _loadingInterstitial || _interstitial != null) return;
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: _interstitialUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitial = ad;
          _loadingInterstitial = false;
        },
        onAdFailedToLoad: (err) {
          _interstitial = null;
          _loadingInterstitial = false;
        },
      ),
    );
  }

  void registerActionAndMaybeShow() {
    if (!interstitialEnabled) return;
    if (!_supported || adsRemoved || _showingFullScreenAd) return;
    _actionsSinceLastAd++;
    if (_actionsSinceLastAd < interstitialEvery) return;
    final now = DateTime.now();
    if (_lastInterstitialShown != null &&
        now.difference(_lastInterstitialShown!) < const Duration(seconds: 60)) {
      return;
    }
    final ad = _interstitial;
    if (ad == null) {
      _preloadInterstitial();
      return;
    }
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => _showingFullScreenAd = true,
      onAdDismissedFullScreenContent: (ad) {
        _showingFullScreenAd = false;
        ad.dispose();
        _interstitial = null;
        _preloadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        _showingFullScreenAd = false;
        ad.dispose();
        _interstitial = null;
        _preloadInterstitial();
      },
    );
    ad.show();
    _interstitial = null;
    _actionsSinceLastAd = 0;
    _lastInterstitialShown = now;
  }

  void _loadAppOpen() {
    if (!_supported || _appOpenAd != null) return;
    AppOpenAd.load(
      adUnitId: _appOpenUnitId,
      request: const AdRequest(),
      adLoadCallback: AppOpenAdLoadCallback(
        onAdLoaded: (ad) => _appOpenAd = ad,
        onAdFailedToLoad: (err) => _appOpenAd = null,
      ),
    );
  }

  void maybeShowAppOpen() {
    if (!appOpenEnabled) return;
    if (!_supported || adsRemoved || _showingFullScreenAd) return;
    final now = DateTime.now();
    if (_lastAppOpenShown == null) {
      _lastAppOpenShown = now;
      return;
    }
    if (now.difference(_lastAppOpenShown!) < const Duration(minutes: 4)) return;
    final ad = _appOpenAd;
    if (ad == null) {
      _loadAppOpen();
      return;
    }
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdShowedFullScreenContent: (_) => _showingFullScreenAd = true,
      onAdDismissedFullScreenContent: (ad) {
        _showingFullScreenAd = false;
        ad.dispose();
        _appOpenAd = null;
        _loadAppOpen();
      },
      onAdFailedToShowFullScreenContent: (ad, err) {
        _showingFullScreenAd = false;
        ad.dispose();
        _appOpenAd = null;
        _loadAppOpen();
      },
    );
    ad.show();
    _appOpenAd = null;
    _lastAppOpenShown = now;
  }

  Future<bool> showRewarded(void Function() onReward) async {
    if (!_supported) {
      onReward();
      return true;
    }
    final c = Completer<bool>();
    RewardedAd.load(
      adUnitId: _rewardedUnitId,
      request: const AdRequest(),
      rewardedAdLoadCallback: RewardedAdLoadCallback(
        onAdLoaded: (ad) {
          var earned = false;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdShowedFullScreenContent: (_) => _showingFullScreenAd = true,
            onAdDismissedFullScreenContent: (ad) {
              _showingFullScreenAd = false;
              ad.dispose();
              if (!c.isCompleted) c.complete(earned);
            },
            onAdFailedToShowFullScreenContent: (ad, e) {
              _showingFullScreenAd = false;
              ad.dispose();
              if (!c.isCompleted) c.complete(false);
            },
          );
          ad.show(onUserEarnedReward: (ad, r) {
            earned = true;
            onReward();
          });
        },
        onAdFailedToLoad: (e) {
          if (!c.isCompleted) c.complete(false);
        },
      ),
    );
    return c.future;
  }
}
