import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/api_config.dart';
import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';
import '../models/health_models.dart';
import '../services/api_client.dart';
import '../services/app_haptics.dart';
import '../services/notification_service.dart';

class HealthController extends ChangeNotifier {
  HealthController({
    required ApiClient apiClient,
    NotificationClient? notificationClient,
    this.persistPreferences = true,
  })  : _api = apiClient,
        _notifications = notificationClient ?? const NoOpNotificationClient();

  final ApiClient _api;
  final NotificationClient _notifications;
  final bool persistPreferences;

  List<CatItem> cats = [];
  String? selectedCatId;
  int chartDays = 30;
  CatSummary? summary;
  List<AlertItem> alerts = [];
  List<TelemetryEvent> events = [];
  List<TelemetryEvent> unassignedEvents = [];

  bool isLoading = false;
  bool isSwitchingScenario = false;
  bool isSimulatingEvent = false;
  bool isScooping = false;
  String? assigningEventId;
  bool healthAlertsEnabled = true;
  bool petActivityEnabled = true;
  bool hapticsEnabled = true;
  bool onboardingCompleted = false;
  Map<String, CatAvatarConfig> catAvatars = {};
  Set<String> completedQuestIds = {};
  String? acknowledgingAlertId;
  String? errorMessage;
  String? activeScenario;
  String localeCode = 'en';

  Locale get locale => AppLocalizations.localeFromCode(localeCode);

  String get todayQuestDateKey =>
      DateFormat('yyyy-MM-dd').format(DateTime.now());

  final Map<String, Set<String>> _seenAlertIds = {};
  final Map<String, Set<String>> _seenEventIds = {};
  Timer? _pollTimer;
  bool _isPollingInFlight = false;
  bool _disposed = false;

  String get baseUrl => _api.baseUrl;

  Uri? vetReportUri({int days = 30}) {
    final id = selectedCatId;
    if (id == null) return null;
    return _api.vetReportUri(id, days: days);
  }

  Future<void> initialize() async {
    if (persistPreferences) {
      healthAlertsEnabled = await ApiConfig.loadHealthAlertsEnabled();
      petActivityEnabled = await ApiConfig.loadPetActivityEnabled();
      hapticsEnabled = await ApiConfig.loadHapticsEnabled();
      onboardingCompleted = await ApiConfig.loadOnboardingCompleted();
      catAvatars = await ApiConfig.loadCatAvatars();
      completedQuestIds =
          await ApiConfig.loadCompletedQuests(todayQuestDateKey);
      localeCode = await ApiConfig.loadLocaleCode();
      if (_notifications is LocalNotificationService) {
        _notifications.setLocaleCode(localeCode);
      }
    }
    AppHaptics.enabled = hapticsEnabled;
    await refresh(notifyNew: false);
  }

  Future<void> setLocaleCode(String code) async {
    final normalized =
        AppLocalizations.supportedCodes.contains(code) ? code : 'en';
    if (normalized == localeCode) return;
    localeCode = normalized;
    if (_notifications is LocalNotificationService) {
      _notifications.setLocaleCode(normalized);
    }
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveLocaleCode(normalized);
    }
  }

  Future<void> toggleQuest(String questId) async {
    final next = Set<String>.from(completedQuestIds);
    if (next.contains(questId)) {
      next.remove(questId);
    } else {
      next.add(questId);
    }
    completedQuestIds = next;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveCompletedQuests(todayQuestDateKey, next);
    }
  }

  Future<void> markQuestCompleted(String questId) async {
    if (completedQuestIds.contains(questId)) return;
    final next = Set<String>.from(completedQuestIds)..add(questId);
    completedQuestIds = next;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveCompletedQuests(todayQuestDateKey, next);
    }
  }

  Future<ScoopResult> scoopLitterBox() async {
    final catId = selectedCatId;
    if (catId == null) {
      throw StateError('No cat selected');
    }
    isScooping = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _api.recordScoop(catId);
      await markQuestCompleted('scoop');
      await _loadCatData(catId, notifyNew: false);
      return result;
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isScooping = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  CatAvatarConfig avatarForCat(String? catId) {
    if (catId == null) return CatAvatarConfig.defaultMochi;
    return catAvatars[catId] ?? CatAvatarConfig.defaultMochi;
  }

  Future<void> saveCatAvatar(String catId, CatAvatarConfig avatar) async {
    catAvatars[catId] = avatar;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveCatAvatar(catId, avatar);
    }
  }

  Future<PairedDevice> pairDevice({
    required String deviceId,
    String deviceType = 'litter_box',
    String? catId,
  }) async {
    final device = await _api.pairDevice(
      deviceId: deviceId,
      deviceType: deviceType,
      catId: catId,
    );
    await refresh(preferredCatId: catId, notifyNew: false);
    return device;
  }

  Future<void> completeOnboarding() async {
    onboardingCompleted = true;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveOnboardingCompleted(true);
    }
  }

  void startPolling({Duration interval = const Duration(seconds: 5)}) {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(interval, (_) {
      pollOnce();
    });
  }

  void stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<void> pollOnce() async {
    if (_disposed ||
        _isPollingInFlight ||
        isLoading ||
        isSwitchingScenario ||
        isSimulatingEvent) {
      return;
    }
    final catId = selectedCatId;
    if (catId == null) return;

    _isPollingInFlight = true;
    try {
      cats = await _api.getCats();
      if (_disposed) return;
      await _loadCatData(catId, notifyNew: true);
      if (!_disposed) {
        notifyListeners();
      }
    } catch (_) {
      // Ignore transient polling failures to keep UI calm.
    } finally {
      _isPollingInFlight = false;
    }
  }

  Future<void> refresh({
    String? preferredCatId,
    bool notifyNew = false,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      cats = await _api.getCats();

      if (preferredCatId != null && cats.any((c) => c.id == preferredCatId)) {
        selectedCatId = preferredCatId;
      } else if (selectedCatId != null &&
          cats.any((c) => c.id == selectedCatId)) {
        // Keep current selection
      } else if (cats.any((c) => c.id == 'cat-mochi-01')) {
        selectedCatId = 'cat-mochi-01';
      } else if (cats.isNotEmpty) {
        selectedCatId = cats.first.id;
      } else {
        selectedCatId = null;
      }

      if (selectedCatId != null) {
        await _loadCatData(selectedCatId!, notifyNew: notifyNew);
      } else {
        summary = null;
        alerts = [];
        events = [];
        unassignedEvents = await _fetchUnassignedSafely();
      }
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<List<TelemetryEvent>> _fetchUnassignedSafely() async {
    try {
      return await _api.getUnassignedEvents();
    } catch (_) {
      return [];
    }
  }

  Future<void> _loadCatData(String catId, {required bool notifyNew}) async {
    final results = await Future.wait([
      _api.getCatSummary(catId, days: chartDays),
      _api.getCatAlerts(catId),
      _api.getCatEvents(catId, days: 30),
      _fetchUnassignedSafely(),
    ]);
    final loadedSummary = results[0] as CatSummary;
    final loadedAlerts = results[1] as List<AlertItem>;
    final loadedEvents = results[2] as List<TelemetryEvent>;
    final loadedUnassigned = results[3] as List<TelemetryEvent>;

    summary = loadedSummary;
    alerts = loadedAlerts;
    events = loadedEvents;
    unassignedEvents = loadedUnassigned;

    await _processNotifications(
      catId: catId,
      summary: loadedSummary,
      events: loadedEvents,
      notifyNew: notifyNew,
    );
  }

  Future<TelemetryEvent> assignUnassignedEvent(
    String eventId,
    String catId,
  ) async {
    assigningEventId = eventId;
    errorMessage = null;
    notifyListeners();

    try {
      final updated = await _api.assignEventCat(eventId, catId);
      unassignedEvents =
          unassignedEvents.where((e) => e.eventId != eventId).toList();
      await refresh(preferredCatId: selectedCatId ?? catId, notifyNew: false);
      return updated;
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      assigningEventId = null;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<SimulatedEventResult> simulateAmbiguousVisit() async {
    isSimulatingEvent = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _api.simulateAmbiguousVisit();
      await refresh(preferredCatId: selectedCatId, notifyNew: false);
      return result;
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isSimulatingEvent = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<void> _processNotifications({
    required String catId,
    required CatSummary summary,
    required List<TelemetryEvent> events,
    required bool notifyNew,
  }) async {
    final seenAlerts = _seenAlertIds[catId];
    final seenEvents = _seenEventIds[catId];

    // First time seeing this cat: record watermarks silently so 30-day history never spams.
    if (seenAlerts == null || seenEvents == null) {
      _seenAlertIds[catId] = summary.activeAlerts.map((a) => a.id).toSet();
      _seenEventIds[catId] = events.map((e) => e.eventId).toSet();
      return;
    }

    final newAlerts =
        summary.activeAlerts.where((a) => !seenAlerts.contains(a.id)).toList();
    for (final a in summary.activeAlerts) {
      seenAlerts.add(a.id);
    }

    final newActivityEvents = events
        .where((e) =>
            (e.eventType == 'litter_visit' || e.eventType == 'water_intake') &&
            !seenEvents.contains(e.eventId))
        .toList();
    for (final e in events) {
      seenEvents.add(e.eventId);
    }

    if (!notifyNew) return;

    if (healthAlertsEnabled && newAlerts.isNotEmpty) {
      await _notifications.showAlertNotification(
        catName: summary.cat.name,
        alert: newAlerts.first,
      );
    }

    if (petActivityEnabled && newActivityEvents.isNotEmpty) {
      await _notifications.showActivityNotification(
        catName: summary.cat.name,
        event: newActivityEvents.last,
      );
    }
  }

  Future<void> selectCat(String catId) async {
    if (catId == selectedCatId) return;
    selectedCatId = catId;
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      await _loadCatData(catId, notifyNew: false);
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> setChartDays(int days) async {
    if (days == chartDays) return;
    chartDays = days;
    final id = selectedCatId;
    if (id == null) {
      notifyListeners();
      return;
    }

    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      summary = await _api.getCatSummary(id, days: chartDays);
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> acknowledgeAlert(String alertId) async {
    acknowledgingAlertId = alertId;
    errorMessage = null;
    notifyListeners();

    try {
      await _api.acknowledgeAlert(alertId);
      cats = await _api.getCats();
      if (selectedCatId != null) {
        await _loadCatData(selectedCatId!, notifyNew: false);
      }
    } catch (e) {
      errorMessage = e.toString();
    } finally {
      acknowledgingAlertId = null;
      notifyListeners();
    }
  }

  Future<DemoLoadResult> loadDemoScenario(String scenario) async {
    isSwitchingScenario = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _api.loadDemoScenario(scenario);
      activeScenario = scenario;

      // Reset watermarks for this cat so 30-day synthetic history does not flood notifications.
      _seenAlertIds.remove(result.catId);
      _seenEventIds.remove(result.catId);

      await refresh(preferredCatId: result.catId, notifyNew: false);

      if (scenario != 'healthy' &&
          healthAlertsEnabled &&
          summary != null &&
          summary!.activeAlerts.isNotEmpty) {
        await _notifications.showAlertNotification(
          catName: summary!.cat.name,
          alert: summary!.activeAlerts.first,
        );
      }

      return result;
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isSwitchingScenario = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<SimulatedEventResult> simulateLiveEvent(String eventType) async {
    isSimulatingEvent = true;
    errorMessage = null;
    notifyListeners();

    try {
      final result = await _api.simulateEvent(eventType);
      final targetCatId = result.event.catId ?? 'cat-mochi-01';

      // Mark this simulated event ID before refresh so polling doesn't fire a duplicate.
      _seenEventIds
          .putIfAbsent(targetCatId, () => <String>{})
          .add(result.event.eventId);

      await refresh(preferredCatId: targetCatId, notifyNew: true);

      if (petActivityEnabled) {
        final catName = summary?.cat.name ?? 'Mochi';
        await _notifications.showActivityNotification(
          catName: catName,
          event: result.event,
        );
      }

      return result;
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isSimulatingEvent = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  Future<void> setHealthAlertsEnabled(bool enabled) async {
    healthAlertsEnabled = enabled;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveHealthAlertsEnabled(enabled);
    }
  }

  Future<void> setPetActivityEnabled(bool enabled) async {
    petActivityEnabled = enabled;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.savePetActivityEnabled(enabled);
    }
  }

  Future<void> setHapticsEnabled(bool enabled) async {
    hapticsEnabled = enabled;
    AppHaptics.enabled = enabled;
    notifyListeners();
    if (persistPreferences) {
      await ApiConfig.saveHapticsEnabled(enabled);
    }
  }

  Future<CatProfile> addCat(CatCreateInput input) async {
    final created = await _api.createCat(input);
    await refresh(preferredCatId: created.id, notifyNew: false);
    return created;
  }

  Future<bool> testConnection(String candidateUrl) async {
    final probe = ApiClient(baseUrl: candidateUrl);
    try {
      return await probe.checkHealth();
    } finally {
      probe.dispose();
    }
  }

  Future<String> updateBaseUrl(String newUrl) async {
    final saved = await ApiConfig.saveBaseUrl(newUrl);
    _api.updateBaseUrl(saved);
    _seenAlertIds.clear();
    _seenEventIds.clear();
    await refresh(notifyNew: false);
    return saved;
  }

  Future<String> resetBaseUrl() async {
    final def = await ApiConfig.resetBaseUrl();
    _api.updateBaseUrl(def);
    _seenAlertIds.clear();
    _seenEventIds.clear();
    await refresh(notifyNew: false);
    return def;
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    _api.dispose();
    super.dispose();
  }
}
