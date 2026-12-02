import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../l10n/app_localizations.dart';
import '../models/health_models.dart';

abstract class NotificationClient {
  Future<void> initialize();

  Future<void> showAlertNotification({
    required String catName,
    required AlertItem alert,
  });

  Future<void> showActivityNotification({
    required String catName,
    required TelemetryEvent event,
  });
}

class NoOpNotificationClient implements NotificationClient {
  const NoOpNotificationClient();

  @override
  Future<void> initialize() async {}

  @override
  Future<void> showAlertNotification({
    required String catName,
    required AlertItem alert,
  }) async {}

  @override
  Future<void> showActivityNotification({
    required String catName,
    required TelemetryEvent event,
  }) async {}
}

class LocalNotificationService implements NotificationClient {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  static const String healthAlertsChannelId = 'health_alerts';
  static const String petActivityChannelId = 'pet_activity';

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;
  int _nextId = 100;
  String localeCode = 'en';

  void setLocaleCode(String code) {
    localeCode = AppLocalizations.supportedCodes.contains(code) ? code : 'en';
  }

  static String formatAlertTitle(
    String localeCode,
    String catName,
    bool isCritical,
  ) {
    final l10n = AppLocalizations.forCode(localeCode);
    return isCritical
        ? l10n.notifUrgentTitle(catName)
        : l10n.notifWatchTitle(catName);
  }

  static ({String title, String body})? formatActivityNotification(
    String localeCode,
    String catName,
    TelemetryEvent event,
  ) {
    final l10n = AppLocalizations.forCode(localeCode);
    if (event.eventType == 'litter_visit') {
      final dur = event.durationSec ?? 0;
      final out = event.deltaWeightG?.toStringAsFixed(1) ?? '0.0';
      return (
        title: l10n.notifLitterTitle(catName),
        body: l10n.notifLitterBody(dur, out),
      );
    } else if (event.eventType == 'water_intake') {
      final water = event.waterMl?.toStringAsFixed(0) ?? '0';
      return (
        title: l10n.notifWaterTitle(catName),
        body: l10n.notifWaterBody(water),
      );
    }
    return null;
  }

  @override
  Future<void> initialize() async {
    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );
    const settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    try {
      await _plugin.initialize(settings: settings);

      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidPlugin?.requestNotificationsPermission();
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            healthAlertsChannelId,
            'Health Danger Alerts',
            description:
                'Urgent FLUTD urinary obstruction and CKD progression alerts.',
            importance: Importance.max,
            playSound: true,
          ),
        );
        await androidPlugin?.createNotificationChannel(
          const AndroidNotificationChannel(
            petActivityChannelId,
            'Pet Activity Updates',
            description: 'Live litter box visit and water intake notifications.',
            importance: Importance.defaultImportance,
          ),
        );
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final iosPlugin = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await iosPlugin?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      _initialized = true;
    } catch (_) {
      // Fail softly on unsupported platforms or unit-test environments.
    }
  }

  @override
  Future<void> showAlertNotification({
    required String catName,
    required AlertItem alert,
  }) async {
    final l10n = AppLocalizations.forCode(localeCode);
    final isCritical = alert.severity == 'CRITICAL';
    final title = formatAlertTitle(localeCode, catName, isCritical);
    final body = '${alert.title} — ${alert.recommendedAction}';

    final androidDetails = AndroidNotificationDetails(
      healthAlertsChannelId,
      l10n.healthAlertsShort,
      channelDescription: l10n.healthAlertsShortSub,
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentSound: true,
      presentList: true,
    );
    final details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );

    await _plugin.show(
      id: _nextId++,
      title: title,
      body: body,
      notificationDetails: details,
      payload: 'alert:${alert.id}',
    );
  }

  @override
  Future<void> showActivityNotification({
    required String catName,
    required TelemetryEvent event,
  }) async {
    final formatted = formatActivityNotification(localeCode, catName, event);
    if (formatted == null) return;
    final l10n = AppLocalizations.forCode(localeCode);

    final androidDetails = AndroidNotificationDetails(
      petActivityChannelId,
      l10n.dailyActivityShort,
      channelDescription: l10n.dailyActivityShortSub,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentSound: true,
      presentList: true,
    );
    final details = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );

    await _plugin.show(
      id: _nextId++,
      title: formatted.title,
      body: formatted.body,
      notificationDetails: details,
      payload: 'event:${event.eventId}',
    );
  }
}
