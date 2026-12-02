import 'dart:convert';

import 'package:feline_health_mobile/l10n/app_localizations.dart';
import 'package:feline_health_mobile/models/health_models.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:feline_health_mobile/services/notification_service.dart';
import 'package:feline_health_mobile/state/health_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class MockNotificationClient implements NotificationClient {
  final List<({String catName, AlertItem alert})> alertCalls = [];
  final List<({String catName, TelemetryEvent event})> activityCalls = [];

  @override
  Future<void> initialize() async {}

  @override
  Future<void> showAlertNotification({
    required String catName,
    required AlertItem alert,
  }) async {
    alertCalls.add((catName: catName, alert: alert));
  }

  @override
  Future<void> showActivityNotification({
    required String catName,
    required TelemetryEvent event,
  }) async {
    activityCalls.add((catName: catName, event: event));
  }
}

Map<String, dynamic> _catJson(String status, int unackCount) => {
      'id': 'cat-mochi-01',
      'household_id': 'hh-8842',
      'name': 'Mochi',
      'age_years': 4.0,
      'breed': 'Domestic Shorthair',
      'baseline_weight_g': 4350.0,
      'medical_notes': 'Healthy',
      'created_at': '2026-12-01T00:00:00Z',
      'current_status': status,
      'unacknowledged_alert_count': unackCount,
      'device': null,
    };

Map<String, dynamic> _alertJson(String id, {String severity = 'CRITICAL'}) => {
      'id': id,
      'cat_id': 'cat-mochi-01',
      'household_id': 'hh-8842',
      'related_event_id': 'evt-1',
      'severity': severity,
      'alert_type': 'FLUTD_FREQUENCY_SPIKE',
      'title': 'Urgent: Frequent Straining',
      'message': '9 visits in 24h',
      'recommended_action': 'Contact vet immediately',
      'metrics_snapshot': {},
      'triggered_at': '2026-12-02T09:00:00Z',
      'acknowledged_at': null,
    };

Map<String, dynamic> _eventJson(String eventId, String eventType) => {
      'id': 1,
      'event_id': eventId,
      'device_id': 'litter-box-001a',
      'household_id': 'hh-8842',
      'cat_id': 'cat-mochi-01',
      'timestamp': '2026-12-02T09:00:00Z',
      'event_type': eventType,
      'duration_sec': eventType == 'litter_visit' ? 42 : 20,
      'delta_weight_g': eventType == 'litter_visit' ? 38.5 : null,
      'cat_weight_g': eventType == 'litter_visit' ? 4350.0 : null,
      'water_ml': eventType == 'water_intake' ? 28.0 : null,
      'created_at': '2026-12-02T09:00:00Z',
    };

Map<String, dynamic> _summaryJson({
  required String status,
  required List<Map<String, dynamic>> activeAlerts,
}) =>
    {
      'cat': {
        'id': 'cat-mochi-01',
        'household_id': 'hh-8842',
        'name': 'Mochi',
        'created_at': '2026-12-01T00:00:00Z',
      },
      'device': null,
      'current_status': status,
      'baseline_7d': {
        'mean_daily_visits': 3.0,
        'avg_duration_sec': 50.0,
        'mean_daily_output_g': 120.0,
        'mean_daily_water_ml': 180.0,
        'days_sampled': 7,
      },
      'daily_series': [],
      'active_alerts': activeAlerts,
    };

void main() {
  test('Initial load seeds watermarks without firing historical notifications',
      () async {
    final notifier = MockNotificationClient();
    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(jsonEncode([_catJson('CRITICAL', 1)]), 200);
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryJson(
            status: 'CRITICAL',
            activeAlerts: [_alertJson('old-alert-1')],
          )),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/alerts') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'count': 1,
            'alerts': [_alertJson('old-alert-1')],
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/events') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'days': 30,
            'count': 2,
            'events': [
              _eventJson('old-evt-1', 'litter_visit'),
              _eventJson('old-evt-2', 'water_intake'),
            ],
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      notificationClient: notifier,
      persistPreferences: false,
    );

    await controller.initialize();
    expect(notifier.alertCalls, isEmpty);
    expect(notifier.activityCalls, isEmpty);
  });

  test('New CRITICAL alert triggers notification when enabled and suppresses when disabled',
      () async {
    final notifier = MockNotificationClient();
    final activeAlerts = <Map<String, dynamic>>[];

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(
          jsonEncode([
            _catJson(
              activeAlerts.isEmpty ? 'NORMAL' : 'CRITICAL',
              activeAlerts.length,
            )
          ]),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryJson(
            status: activeAlerts.isEmpty ? 'NORMAL' : 'CRITICAL',
            activeAlerts: activeAlerts,
          )),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/alerts') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'count': activeAlerts.length,
            'alerts': activeAlerts,
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/events') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'days': 30,
            'count': 0,
            'events': [],
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      notificationClient: notifier,
      persistPreferences: false,
    );

    await controller.initialize();
    expect(notifier.alertCalls, isEmpty);

    // New CRITICAL alert arrives on poll
    activeAlerts.add(_alertJson('new-alert-1'));
    await controller.pollOnce();
    expect(notifier.alertCalls, hasLength(1));
    expect(notifier.alertCalls.first.alert.id, 'new-alert-1');

    // Polling again with same alert does not duplicate
    await controller.pollOnce();
    expect(notifier.alertCalls, hasLength(1));

    // Disable Health Danger Alerts -> new alert is suppressed
    await controller.setHealthAlertsEnabled(false);
    activeAlerts.add(_alertJson('new-alert-2'));
    await controller.pollOnce();
    expect(notifier.alertCalls, hasLength(1));
  });

  test('New litter/water events trigger activity notifications and respect toggle',
      () async {
    final notifier = MockNotificationClient();
    final eventsList = <Map<String, dynamic>>[
      _eventJson('evt-base-1', 'litter_visit'),
    ];

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(jsonEncode([_catJson('NORMAL', 0)]), 200);
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryJson(status: 'NORMAL', activeAlerts: [])),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/alerts') {
        return http.Response(
          jsonEncode({'cat_id': 'cat-mochi-01', 'count': 0, 'alerts': []}),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/events') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'days': 30,
            'count': eventsList.length,
            'events': eventsList,
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/demo/simulate-event') {
        final evType = req.url.queryParameters['event_type'] ?? 'water_intake';
        final newEv = _eventJson('evt-sim-${eventsList.length + 1}', evType);
        eventsList.add(newEv);
        return http.Response(
          jsonEncode({
            'status': 'accepted',
            'anomaly_check': 'normal',
            'event': newEv,
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      notificationClient: notifier,
      persistPreferences: false,
    );

    await controller.initialize();
    expect(notifier.activityCalls, isEmpty);

    // Poll detects new litter_visit
    eventsList.add(_eventJson('evt-poll-2', 'litter_visit'));
    await controller.pollOnce();
    expect(notifier.activityCalls, hasLength(1));
    expect(notifier.activityCalls.last.event.eventType, 'litter_visit');

    // Simulate live water drink triggers water_intake notification immediately (without duplicate on next poll)
    await controller.simulateLiveEvent('water_intake');
    expect(notifier.activityCalls, hasLength(2));
    expect(notifier.activityCalls.last.event.eventType, 'water_intake');

    await controller.pollOnce();
    expect(notifier.activityCalls, hasLength(2));

    // Toggle off Pet Activity Updates -> new event is suppressed
    await controller.setPetActivityEnabled(false);
    eventsList.add(_eventJson('evt-poll-4', 'litter_visit'));
    await controller.pollOnce();
    expect(notifier.activityCalls, hasLength(2));
  });

  test('loadDemoScenario fires 1 alert notification for FLUTD and 0 historical activity banners',
      () async {
    final notifier = MockNotificationClient();

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/demo/load-scenario') {
        return http.Response(
          jsonEncode({
            'scenario': 'flutd',
            'cat_id': 'cat-mochi-01',
            'events_loaded': 231,
            'alerts_triggered': 2,
            'current_status': 'CRITICAL',
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats') {
        return http.Response(jsonEncode([_catJson('CRITICAL', 2)]), 200);
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryJson(
            status: 'CRITICAL',
            activeAlerts: [_alertJson('flutd-alert-1')],
          )),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/alerts') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'count': 1,
            'alerts': [_alertJson('flutd-alert-1')],
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/events') {
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'days': 30,
            'count': 2,
            'events': [
              _eventJson('hist-1', 'litter_visit'),
              _eventJson('hist-2', 'water_intake'),
            ],
          }),
          200,
        );
      }
      return http.Response('Not Found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      notificationClient: notifier,
      persistPreferences: false,
    );

    await controller.initialize();
    await controller.loadDemoScenario('flutd');

    expect(notifier.alertCalls, hasLength(1));
    expect(notifier.alertCalls.first.alert.id, 'flutd-alert-1');
    expect(notifier.activityCalls, isEmpty);
  });

  test('LocalNotificationService formats localized alert & activity messages across en, zh_TW, ja, ko',
      () {
    final litterEv = TelemetryEvent.fromJson(_eventJson('ev-l', 'litter_visit'));
    final waterEv = TelemetryEvent.fromJson(_eventJson('ev-w', 'water_intake'));

    for (final code in AppLocalizations.supportedCodes) {
      final urgentTitle =
          LocalNotificationService.formatAlertTitle(code, 'Mochi', true);
      final watchTitle =
          LocalNotificationService.formatAlertTitle(code, 'Mochi', false);
      final litterMsg = LocalNotificationService.formatActivityNotification(
          code, 'Mochi', litterEv);
      final waterMsg = LocalNotificationService.formatActivityNotification(
          code, 'Mochi', waterEv);

      expect(urgentTitle, contains('Mochi'));
      expect(watchTitle, contains('Mochi'));
      expect(litterMsg, isNotNull);
      expect(litterMsg!.title, contains('Mochi'));
      expect(waterMsg, isNotNull);
      expect(waterMsg!.body, contains('28'));
    }

    expect(
      LocalNotificationService.formatAlertTitle('zh_TW', 'Mochi', true),
      contains('FLUTD'),
    );
    expect(
      LocalNotificationService.formatActivityNotification(
              'zh_TW', 'Mochi', litterEv)!
          .title,
      contains('貓砂盆'),
    );
  });
}
