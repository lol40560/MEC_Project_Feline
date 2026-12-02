import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';

class ApiConfig {
  static const String _baseUrlKey = 'felineguard_backend_base_url';
  static const String _healthAlertsKey = 'felineguard_notify_health_alerts';
  static const String _petActivityKey = 'felineguard_notify_pet_activity';
  static const String _onboardingKey = 'felineguard_onboarding_completed';
  static const String _catAvatarsKey = 'felineguard_cat_avatars_v1';
  static const String _dailyQuestsPrefix = 'felineguard_daily_quests_v1_';
  static const String _localeCodeKey = 'felineguard_locale_code_v1';
  static const String _hapticsEnabledKey = 'felineguard_haptics_enabled_v1';

  static String get defaultBaseUrl {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  static String normalizeBaseUrl(String raw) {
    var trimmed = raw.trim();
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  static Future<String> loadBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_baseUrlKey);
    if (saved == null || saved.trim().isEmpty) {
      return defaultBaseUrl;
    }
    return normalizeBaseUrl(saved);
  }

  static Future<String> saveBaseUrl(String url) async {
    final normalized = normalizeBaseUrl(url);
    final prefs = await SharedPreferences.getInstance();
    if (normalized.isEmpty) {
      await prefs.remove(_baseUrlKey);
      return defaultBaseUrl;
    }
    await prefs.setString(_baseUrlKey, normalized);
    return normalized;
  }

  static Future<String> resetBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_baseUrlKey);
    return defaultBaseUrl;
  }

  static Future<bool> loadHealthAlertsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_healthAlertsKey) ?? true;
  }

  static Future<void> saveHealthAlertsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_healthAlertsKey, enabled);
  }

  static Future<bool> loadPetActivityEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_petActivityKey) ?? true;
  }

  static Future<void> savePetActivityEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_petActivityKey, enabled);
  }

  static Future<bool> loadOnboardingCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingKey) ?? false;
  }

  static Future<void> saveOnboardingCompleted(bool completed) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey, completed);
  }

  static Future<Map<String, CatAvatarConfig>> loadCatAvatars() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catAvatarsKey);
    if (raw == null || raw.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      final map = <String, CatAvatarConfig>{};
      for (final entry in decoded.entries) {
        if (entry.value is Map<String, dynamic>) {
          map[entry.key] =
              CatAvatarConfig.fromJson(entry.value as Map<String, dynamic>);
        }
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  static Future<void> saveCatAvatar(
    String catId,
    CatAvatarConfig avatar,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await loadCatAvatars();
    current[catId] = avatar;
    final encoded = jsonEncode(
      current.map((k, v) => MapEntry(k, v.toJson())),
    );
    await prefs.setString(_catAvatarsKey, encoded);
  }

  static Future<Set<String>> loadCompletedQuests(String dateKey) async {
    final prefs = await SharedPreferences.getInstance();
    final items = prefs.getStringList('$_dailyQuestsPrefix$dateKey');
    if (items == null) return <String>{};
    return items.toSet();
  }

  static Future<void> saveCompletedQuests(
    String dateKey,
    Set<String> questIds,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      '$_dailyQuestsPrefix$dateKey',
      questIds.toList(),
    );
  }

  static Future<String> loadLocaleCode() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_localeCodeKey);
    if (saved != null && AppLocalizations.supportedCodes.contains(saved)) {
      return saved;
    }
    return 'en';
  }

  static Future<void> saveLocaleCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    final normalized =
        AppLocalizations.supportedCodes.contains(code) ? code : 'en';
    await prefs.setString(_localeCodeKey, normalized);
  }

  static Future<bool> loadHapticsEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_hapticsEnabledKey) ?? true;
  }

  static Future<void> saveHapticsEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_hapticsEnabledKey, enabled);
  }
}
