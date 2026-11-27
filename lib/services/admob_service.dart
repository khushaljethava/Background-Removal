import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'ad_policy.dart';
import 'app_state_service.dart';

/// AdMob for the free version: a banner on Home and an interstitial after
/// every 3rd completed save (see ad_policy.dart). Nothing else.
class AdMobService {
  static final AdMobService _instance = AdMobService._internal();
  factory AdMobService() => _instance;
  AdMobService._internal();

  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  bool _isInitialized = false;
  InterstitialAd? _interstitialAd;
  int _interstitialLoadAttempts = 0;
  static const int _maxFailedLoadAttempts = 3;

  // --- Ad Unit IDs ---

  String get bannerAdUnitId {
    if (kIsWeb) return '';
    if (kDebugMode) {
      return _isAndroid
          ? 'ca-app-pub-3940256099942544/6300978111'
          : 'ca-app-pub-3940256099942544/2934735716';
    }
    return 'ca-app-pub-1875938045281064/2353540360';
  }

  String get interstitialAdUnitId {
    if (kIsWeb) return '';
    if (kDebugMode) {
      return _isAndroid
          ? 'ca-app-pub-3940256099942544/1033173712'
          : 'ca-app-pub-3940256099942544/4411468910';
    }
    return 'ca-app-pub-1875938045281064/4558573865';
  }

  // --- Initialize ---

  Future<void> initialize() async {
    if (kIsWeb) return;
    if (_isInitialized) return;

    await MobileAds.instance.initialize();
    _isInitialized = true;

    loadInterstitialAd();
  }

  // --- Banner ---

  BannerAd createBannerAd({BannerAdListener? listener}) {
    return BannerAd(
      adUnitId: bannerAdUnitId,
      size: AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          debugPrint('Banner ad loaded');
          listener?.onAdLoaded?.call(ad);
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner ad failed to load: ${error.message}');
          listener?.onAdFailedToLoad?.call(ad, error);
          ad.dispose();
        },
      ),
    );
  }

  // --- Interstitial (smart frequency: every 3rd use) ---

  void loadInterstitialAd() {
    if (kIsWeb) return;
    InterstitialAd.load(
      adUnitId: interstitialAdUnitId,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _interstitialAd = ad;
          _interstitialLoadAttempts = 0;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              loadInterstitialAd();
            },
            onAdFailedToShowFullScreenContent: (ad, error) {
              ad.dispose();
              loadInterstitialAd();
            },
          );
        },
        onAdFailedToLoad: (error) {
          _interstitialAd = null;
          _interstitialLoadAttempts++;
          if (_interstitialLoadAttempts < _maxFailedLoadAttempts) {
            loadInterstitialAd();
          }
        },
      ),
    );
  }

  /// Call after a save/share/copy succeeded: counts it and may show an
  /// interstitial. Never call before the user has their result.
  Future<void> afterSuccessfulSave() async {
    final appState = AppStateService();
    await appState.incrementSaveCount();
    if (kIsWeb ||
        !shouldShowInterstitial(
            saveCount: appState.saveCount,
            isFirstSession: appState.isFirstSession,
            isPro: appState.isPro)) {
      return;
    }
    await _showInterstitial();
  }

  Future<bool> _showInterstitial() async {
    if (_interstitialAd != null) {
      await _interstitialAd!.show();
      _interstitialAd = null;
      return true;
    }
    loadInterstitialAd();
    return false;
  }

  // --- Cleanup ---

  void dispose() {
    _interstitialAd?.dispose();
    _interstitialAd = null;
  }
}

/// Widget that displays a banner ad with proper sizing.
class BannerAdWidget extends StatefulWidget {
  const BannerAdWidget({super.key});

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadBannerAd();
  }

  void _loadBannerAd() {
    if (kIsWeb || AppStateService().isPro) return;
    _bannerAd = AdMobService().createBannerAd(
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (mounted) {
            setState(() => _isLoaded = true);
          }
        },
        onAdFailedToLoad: (ad, error) {
          ad.dispose();
        },
      ),
    );
    _bannerAd!.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: AppStateService.proNotifier,
      builder: (context, isPro, _) {
        if (isPro || !_isLoaded || _bannerAd == null) {
          return const SizedBox.shrink();
        }
        return Container(
          alignment: Alignment.center,
          width: _bannerAd!.size.width.toDouble(),
          height: _bannerAd!.size.height.toDouble(),
          child: AdWidget(ad: _bannerAd!),
        );
      },
    );
  }
}
