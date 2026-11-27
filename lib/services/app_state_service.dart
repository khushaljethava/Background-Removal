import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent app state for tracking usage counters, onboarding, and preferences.
class AppStateService {
  static final AppStateService _instance = AppStateService._internal();
  factory AppStateService() => _instance;
  AppStateService._internal();

  static const String _keyProcessCount = 'process_count';
  static const String _keyOnboardingDone = 'onboarding_done';
  static const String _keyReviewPrompted = 'review_prompted';
  static const String _keyAutoSaveToGallery = 'auto_save_gallery';
  static const String _keyThemeMode = 'theme_mode';
  static const String _keyFavoriteIds = 'favorite_ids';
  static const String _keyTipsSeen = 'tips_seen';

  SharedPreferences? _prefs;

  static const String _keyFirstLaunchDone = 'v2_first_launch_done';
  static const String _keySaveCount = 'save_count';

  /// True during the app's first session; no interstitials then.
  bool isFirstSession = true;

  // --- Save counter (interstitial frequency) ---

  int get saveCount => _prefs?.getInt(_keySaveCount) ?? 0;

  Future<void> incrementSaveCount() async {
    await init();
    await _prefs!.setInt(_keySaveCount, saveCount + 1);
  }

  static final ValueNotifier<String> themeModeNotifier = ValueNotifier<String>('system');

  /// Re-reads SharedPreferences (tests set mock values between cases).
  @visibleForTesting
  Future<void> reloadForTest() async {
    _prefs = null;
    await init();
  }

  Future<void> init() async {
    final firstInit = _prefs == null;
    _prefs ??= await SharedPreferences.getInstance();
    if (firstInit) {
      // First launch of this install (or of v2 for updating users).
      isFirstSession = !(_prefs!.getBool(_keyFirstLaunchDone) ?? false);
      await _prefs!.setBool(_keyFirstLaunchDone, true);
    }
    themeModeNotifier.value = _prefs?.getString(_keyThemeMode) ?? 'system';
    proNotifier.value = _prefs?.getBool(_keyIsPro) ?? false;
  }

  // --- Process counter (for smart ad frequency) ---

  int get processCount => _prefs?.getInt(_keyProcessCount) ?? 0;

  Future<void> incrementProcessCount() async {
    await init();
    await _prefs!.setInt(_keyProcessCount, processCount + 1);
  }

  // --- Onboarding ---

  bool get isOnboardingDone => _prefs?.getBool(_keyOnboardingDone) ?? false;

  Future<void> setOnboardingDone() async {
    await init();
    await _prefs!.setBool(_keyOnboardingDone, true);
  }

  // --- Review prompt ---

  bool get hasPromptedReview => _prefs?.getBool(_keyReviewPrompted) ?? false;

  /// Should prompt review after 5 successful removals, only once.
  bool get shouldPromptReview => processCount >= 5 && !hasPromptedReview;

  Future<void> setReviewPrompted() async {
    await init();
    await _prefs!.setBool(_keyReviewPrompted, true);
  }

  // --- Auto-save to gallery ---

  bool get autoSaveToGallery => _prefs?.getBool(_keyAutoSaveToGallery) ?? false;

  Future<void> setAutoSaveToGallery(bool value) async {
    await init();
    await _prefs!.setBool(_keyAutoSaveToGallery, value);
  }

  // --- Theme ---

  String get themeMode => _prefs?.getString(_keyThemeMode) ?? 'system';

  Future<void> setThemeMode(String value) async {
    await init();
    await _prefs!.setString(_keyThemeMode, value);
    themeModeNotifier.value = value;
  }

  ThemeMode get effectiveThemeMode {
    switch (themeMode) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  // --- Favorites (history entry ids) ---

  Set<String> get favoriteIds {
    final raw = _prefs?.getString(_keyFavoriteIds);
    if (raw == null) return {};
    try {
      final list = jsonDecode(raw) as List<dynamic>?;
      return list?.map((e) => e.toString()).toSet() ?? {};
    } catch (_) {
      return {};
    }
  }

  Future<void> setFavoriteIds(Set<String> ids) async {
    await init();
    await _prefs!.setString(_keyFavoriteIds, jsonEncode(ids.toList()));
  }

  Future<void> toggleFavorite(String id) async {
    final set = favoriteIds.toSet();
    if (set.contains(id)) {
      set.remove(id);
    } else {
      set.add(id);
    }
    await setFavoriteIds(set);
  }

  bool isFavorite(String id) => favoriteIds.contains(id);

  // --- JPEG export quality (Settings slider) ---

  static const String _keyJpegQuality = 'jpeg_quality';

  int get jpegQuality => _prefs?.getInt(_keyJpegQuality) ?? 95;

  Future<void> setJpegQuality(int value) async {
    await init();
    await _prefs!.setInt(_keyJpegQuality, value);
  }

  // --- Default export format ('PNG' | 'JPEG', Settings dropdown) ---

  static const String _keyExportFormat = 'export_format';

  String get exportFormat => _prefs?.getString(_keyExportFormat) ?? 'PNG';

  Future<void> setExportFormat(String value) async {
    await init();
    await _prefs!.setString(_keyExportFormat, value);
  }

  // --- Pro (remove ads) ---

  static const String _keyIsPro = 'is_pro';

  /// UI listens to this to hide ad widgets instantly after purchase.
  static final ValueNotifier<bool> proNotifier = ValueNotifier<bool>(false);

  bool get isPro => _prefs?.getBool(_keyIsPro) ?? false;

  // ponytail: local flag only; add server receipt validation if piracy matters.
  Future<void> setPro(bool value) async {
    await init();
    await _prefs!.setBool(_keyIsPro, value);
    proNotifier.value = value;
  }

  // --- Tips (first-time / how to use) ---

  bool get tipsSeen => _prefs?.getBool(_keyTipsSeen) ?? false;

  Future<void> setTipsSeen(bool value) async {
    await init();
    await _prefs!.setBool(_keyTipsSeen, value);
  }
}
