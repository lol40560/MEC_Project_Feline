import 'dart:convert';

import 'package:feline_health_mobile/config/api_config.dart';
import 'package:feline_health_mobile/screens/settings_screen.dart';
import 'package:feline_health_mobile/screens/trends_screen.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:feline_health_mobile/state/health_controller.dart';
import 'package:feline_health_mobile/theme/app_theme.dart';
import 'package:feline_health_mobile/widgets/expanded_chart_modal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _mock30DaySummary() {
  final start = DateTime(2026, 11, 3);
  final series = List<Map<String, dynamic>>.generate(30, (i) {
    final d = start.add(Duration(days: i));
    final mm = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return {
      'date': '2026-$mm-$dd',
      'visit_count': 3 + (i % 2),
      'avg_duration_sec': 48.0,
      'total_output_g': 115.0 + (i % 5) * 4,
      'total_water_ml': 175.0 + (i % 4) * 8,
      'avg_cat_weight_g': 4350.0 - i * 3.0,
    };
  });

  final hourly = List<int>.generate(24, (h) => h == 2 || h == 14 ? 4 : 1);

  return {
    'cat': {
      'id': 'cat-mochi-01',
      'household_id': 'hh-8842',
      'name': 'Mochi',
      'age_years': 4.0,
      'breed': 'Domestic Shorthair',
      'baseline_weight_g': 4350.0,
      'medical_notes': 'Healthy',
      'created_at': '2026-11-01T00:00:00Z',
    },
    'device': {
      'id': 'litter-box-001a',
      'device_type': 'litter_box',
      'last_seen_at': '2026-12-02T08:00:00Z',
      'battery_pct': 86,
      'rssi_dbm': -59,
      'firmware_version': '0.1.0',
    },
    'current_status': 'NORMAL',
    'wellness_score': 94,
    'box_freshness': {
      'freshness_score': 88,
      'visits_since_scoop': 2,
      'voc_index': 135,
      'humidity_pct': 54.0,
      'last_scooped_at': null,
    },
    'hourly_activity': hourly,
    'baseline_7d': {
      'mean_daily_visits': 3.2,
      'avg_duration_sec': 48.0,
      'mean_daily_output_g': 121.0,
      'mean_daily_water_ml': 185.0,
      'days_sampled': 7,
    },
    'daily_series': series,
    'active_alerts': [],
  };
}

List<Map<String, dynamic>> _mockEvents() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day, 15, 28);
  final yesterday = today.subtract(const Duration(days: 1, hours: 2));
  return [
    {
      'id': 1,
      'event_id': 'evt-hb-1',
      'device_id': 'litter-box-001a',
      'household_id': 'hh-8842',
      'cat_id': 'cat-mochi-01',
      'timestamp': yesterday.toUtc().toIso8601String(),
      'event_type': 'heartbeat',
      'duration_sec': null,
      'delta_weight_g': null,
      'cat_weight_g': null,
      'water_ml': null,
    },
    {
      'id': 2,
      'event_id': 'evt-water-1',
      'device_id': 'litter-box-001a',
      'household_id': 'hh-8842',
      'cat_id': 'cat-mochi-01',
      'timestamp': yesterday.toUtc().toIso8601String(),
      'event_type': 'water_intake',
      'duration_sec': 22,
      'delta_weight_g': null,
      'cat_weight_g': null,
      'water_ml': 32.0,
    },
    {
      'id': 3,
      'event_id': 'evt-visit-1',
      'device_id': 'litter-box-001a',
      'household_id': 'hh-8842',
      'cat_id': 'cat-mochi-01',
      'timestamp': today.toUtc().toIso8601String(),
      'event_type': 'litter_visit',
      'duration_sec': 46,
      'delta_weight_g': 41.5,
      'cat_weight_g': 4350.0,
      'water_ml': null,
    },
  ];
}

MockClient _buildMockClient() {
  final events = _mockEvents();
  return MockClient((req) async {
    if (req.url.path == '/api/v1/cats') {
      return http.Response(
        jsonEncode([
          {
            'id': 'cat-mochi-01',
            'household_id': 'hh-8842',
            'name': 'Mochi',
            'created_at': '2026-11-01T00:00:00Z',
            'current_status': 'NORMAL',
            'unacknowledged_alert_count': 0,
            'device': {
              'id': 'litter-box-001a',
              'device_type': 'litter_box',
              'last_seen_at': '2026-12-02T08:00:00Z',
              'battery_pct': 86,
              'rssi_dbm': -59,
              'firmware_version': '0.1.0',
            },
          }
        ]),
        200,
      );
    }
    if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
      return http.Response(jsonEncode(_mock30DaySummary()), 200);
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
          'count': events.length,
          'events': events,
        }),
        200,
      );
    }
    return http.Response('Not found', 404);
  });
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'TrendsScreen 30D renders evenly-spaced X-axis labels, 24-Hour Activity Rhythm, and date-grouped Recent Activity without Heartbeat rows',
      (WidgetTester tester) async {
    final controller = HealthController(
      apiClient: ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: _buildMockClient(),
      ),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: TrendsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    // Evenly-spaced 30D labels appear on BOTH the bar chart and the line chart
    expect(find.text('11-03'), findsWidgets);
    expect(find.text('11-09'), findsWidgets);
    expect(find.text('11-15'), findsWidgets);
    expect(find.text('11-21'), findsWidgets);
    expect(find.text('11-27'), findsWidgets);

    // 24-Hour Activity Rhythm card
    final hourlyHeading = find.text('24-Hour Activity Rhythm');
    await tester.scrollUntilVisible(hourlyHeading, 200);
    expect(hourlyHeading, findsOneWidget);
    expect(find.text('12a'), findsOneWidget);
    expect(find.text('6a'), findsOneWidget);
    expect(find.text('12p'), findsOneWidget);
    expect(find.text('6p'), findsOneWidget);

    // Body Weight Trend card
    final weightHeading = find.text('Body Weight Trend');
    await tester.scrollUntilVisible(weightHeading, 200);
    expect(weightHeading, findsOneWidget);

    // Recent Activity filters out heartbeats & groups by Today / Yesterday with time-only rows
    final recentHeading = find.text('Recent Activity');
    await tester.scrollUntilVisible(recentHeading, 200);
    expect(recentHeading, findsOneWidget);
    expect(find.text('2 events'), findsOneWidget);
    expect(find.text('Heartbeat'), findsNothing);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Litter Visit'), findsOneWidget);
    expect(find.text('Water Intake'), findsOneWidget);

    final now = DateTime.now();
    final todayTime = DateFormat('HH:mm')
        .format(DateTime(now.year, now.month, now.day, 15, 28));
    expect(find.text(todayTime), findsOneWidget);
  });

  testWidgets(
      'SettingsScreen displays Smart Litter Box with collapsed Device Details and routes Sensor Heartbeat Logs to Developer Tools',
      (WidgetTester tester) async {
    final controller = HealthController(
      apiClient: ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: _buildMockClient(),
      ),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SettingsScreen(
          controller: controller,
          onReplayOnboarding: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('My Cats & Avatars'), findsOneWidget);
    expect(find.text('Notifications'), findsOneWidget);

    final smartBoxHeading = find.text('Smart Litter Box');
    await tester.scrollUntilVisible(
      smartBoxHeading,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(smartBoxHeading, findsOneWidget);
    expect(find.text('Connected ESP32 Sensor'), findsNothing);
    expect(find.text('Online'), findsOneWidget);

    // Device Details starts collapsed, hiding hardware jargon until tapped
    final detailsTile = find.text('Device Details');
    await tester.scrollUntilVisible(
      detailsTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(detailsTile);
    await tester.pumpAndSettle();
    expect(detailsTile, findsOneWidget);
    expect(find.text('HX711 load cell + SGP40/BME680'), findsNothing);

    await tester.tap(detailsTile);
    await tester.pumpAndSettle();
    expect(find.text('HX711 load cell + SGP40/BME680'), findsOneWidget);
    expect(find.text('ESP32'), findsOneWidget);

    // Pitch & Developer Tools starts collapsed
    final devTile = find.text('Pitch & Developer Tools');
    await tester.scrollUntilVisible(
      devTile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(devTile);
    await tester.pumpAndSettle();
    expect(devTile, findsOneWidget);
    expect(find.text('Live Pitch Demo Mode'), findsNothing);
    expect(find.text('Server Connection'), findsNothing);

    await tester.tap(devTile);
    await tester.pumpAndSettle();

    expect(find.text('Live Pitch Demo Mode'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('simulate_ambiguous_visit_btn')),
      findsOneWidget,
    );
    expect(find.text('Simulate 2-Cat Ambiguous Visit'), findsOneWidget);
    expect(find.text('Sensor Heartbeat Logs'), findsOneWidget);
    expect(find.text('litter-box-001a · online'), findsOneWidget);
    expect(find.text('Server Connection'), findsOneWidget);
  });

  testWidgets(
      'Tapping expand button on TrendsScreen opens ExpandedChartModal with stats, supports landscape, and closes cleanly',
      (WidgetTester tester) async {
    final controller = HealthController(
      apiClient: ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: _buildMockClient(),
      ),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: TrendsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    // Tap expand button on Daily Litter Visits card
    final expandBtn = find.byKey(const ValueKey('expand_chart_dailyVisits'));
    expect(expandBtn, findsOneWidget);
    await tester.tap(expandBtn);
    await tester.pumpAndSettle();

    expect(find.byType(ExpandedChartModal), findsOneWidget);
    expect(find.text('Min'), findsOneWidget);
    expect(find.text('Average'), findsOneWidget);
    expect(find.text('Max'), findsOneWidget);
    expect(find.text('7-Day Baseline'), findsOneWidget);

    // Resize to landscape mobile viewport and verify zero overflow
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpAndSettle();

    expect(find.byType(ExpandedChartModal), findsOneWidget);
    expect(find.text('Min'), findsOneWidget);

    // Close modal cleanly
    await tester.tap(find.byKey(const ValueKey('close_expanded_chart')));
    await tester.pumpAndSettle();
    expect(find.byType(ExpandedChartModal), findsNothing);
    expect(find.byType(TrendsScreen), findsOneWidget);
  });

  testWidgets(
      'Switching language in SettingsScreen updates UI live to zh_TW and persists to SharedPreferences',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    final controller = HealthController(
      apiClient: ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: _buildMockClient(),
      ),
      persistPreferences: true,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: SettingsScreen(
          controller: controller,
          onReplayOnboarding: () {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);

    final langHeading = find.text('Language');
    await tester.scrollUntilVisible(
      langHeading,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(langHeading, findsOneWidget);

    final zhOption = find.byKey(const ValueKey('lang_option_zh_TW'));
    await tester.scrollUntilVisible(
      zhOption,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(zhOption);
    await tester.pumpAndSettle();
    await tester.tap(zhOption);
    await tester.pumpAndSettle();

    // Live UI update in Traditional Chinese
    expect(find.text('設定'), findsOneWidget);
    expect(find.text('語言'), findsOneWidget);
    final smartBoxZh = find.text('智慧貓砂盆');
    await tester.scrollUntilVisible(
      smartBoxZh,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(smartBoxZh, findsOneWidget);
    expect(controller.localeCode, 'zh_TW');
    expect(await ApiConfig.loadLocaleCode(), 'zh_TW');
  });

  testWidgets(
      'TrendsScreen renders stacked Pee vs. Poop chart, Output-only chart without water, and waste-type + ID pills',
      (WidgetTester tester) async {
    final now = DateTime.now();
    final todayBase = DateTime(now.year, now.month, now.day, 10, 0);
    final phase1Series = List<Map<String, dynamic>>.generate(7, (i) {
      final d = todayBase.subtract(Duration(days: 6 - i));
      final mm = d.month.toString().padLeft(2, '0');
      final dd = d.day.toString().padLeft(2, '0');
      return {
        'date': '${d.year}-$mm-$dd',
        'visit_count': 3,
        'pee_count': 2,
        'poop_count': 1,
        'avg_duration_sec': 46.0,
        'total_output_g': 118.0 + i * 3,
        'total_water_ml': 0.0,
        'avg_cat_weight_g': 4350.0,
      };
    });

    final phase1Events = [
      {
        'id': 11,
        'event_id': 'evt-pee-1',
        'device_id': 'litter-box-001a',
        'household_id': 'hh-8842',
        'cat_id': 'cat-mochi-01',
        'timestamp': todayBase.toUtc().toIso8601String(),
        'event_type': 'litter_visit',
        'duration_sec': 42,
        'delta_weight_g': 35.0,
        'cat_weight_g': 4350.0,
        'water_ml': null,
        'waste_type': 'pee',
        'identification_method': 'weight',
        'identification_confidence': 0.94,
      },
      {
        'id': 12,
        'event_id': 'evt-poop-1',
        'device_id': 'litter-box-001a',
        'household_id': 'hh-8842',
        'cat_id': 'cat-mochi-01',
        'timestamp':
            todayBase.add(const Duration(minutes: 20)).toUtc().toIso8601String(),
        'event_type': 'litter_visit',
        'duration_sec': 58,
        'delta_weight_g': 44.0,
        'cat_weight_g': 4350.0,
        'water_ml': null,
        'waste_type': 'poop',
        'identification_method': 'vision',
        'identification_confidence': 0.91,
      },
      {
        'id': 13,
        'event_id': 'evt-both-1',
        'device_id': 'litter-box-001a',
        'household_id': 'hh-8842',
        'cat_id': 'cat-mochi-01',
        'timestamp':
            todayBase.add(const Duration(minutes: 40)).toUtc().toIso8601String(),
        'event_type': 'litter_visit',
        'duration_sec': 74,
        'delta_weight_g': 68.0,
        'cat_weight_g': 4350.0,
        'water_ml': null,
        'waste_type': 'both',
        'identification_method': 'manual',
        'identification_confidence': 1.0,
      },
      {
        'id': 14,
        'event_id': 'evt-none-1',
        'device_id': 'litter-box-001a',
        'household_id': 'hh-8842',
        'cat_id': 'cat-mochi-01',
        'timestamp':
            todayBase.add(const Duration(minutes: 55)).toUtc().toIso8601String(),
        'event_type': 'litter_visit',
        'duration_sec': 19,
        'delta_weight_g': 2.0,
        'cat_weight_g': 4350.0,
        'water_ml': null,
        'waste_type': 'none',
        'identification_method': 'weight',
        'identification_confidence': 0.88,
      },
    ];

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(
          jsonEncode([
            {
              'id': 'cat-mochi-01',
              'household_id': 'hh-8842',
              'name': 'Mochi',
              'created_at': '2026-11-01T00:00:00Z',
              'current_status': 'NORMAL',
              'unacknowledged_alert_count': 0,
            }
          ]),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        final summary = _mock30DaySummary();
        summary['daily_series'] = phase1Series;
        (summary['baseline_7d'] as Map<String, dynamic>)['mean_daily_pee'] = 2.0;
        (summary['baseline_7d'] as Map<String, dynamic>)['mean_daily_poop'] = 1.0;
        (summary['baseline_7d'] as Map<String, dynamic>)['mean_daily_water_ml'] =
            0.0;
        return http.Response(jsonEncode(summary), 200);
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
            'count': phase1Events.length,
            'events': phase1Events,
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final controller = HealthController(
      apiClient: ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: mockHttp,
      ),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: TrendsScreen(controller: controller),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Pee vs. Poop Breakdown'), findsOneWidget);

    final outputTitle = find.text('Daily Output (g)');
    await tester.scrollUntilVisible(outputTitle, 200);
    expect(outputTitle, findsOneWidget);
    expect(find.text('Optional Phase 2 water sensor'), findsOneWidget);
    expect(find.text('Output & Water Intake'), findsNothing);

    final recentHeading = find.text('Recent Activity');
    await tester.scrollUntilVisible(recentHeading, 200);
    expect(recentHeading, findsOneWidget);

    final peePill = find.text('Pee');
    await tester.scrollUntilVisible(peePill, 150);
    expect(peePill, findsWidgets);
    expect(find.text('Poop'), findsWidgets);
    expect(find.text('Pee + Poop'), findsOneWidget);
    expect(find.text('Play / No Waste'), findsOneWidget);
    expect(find.textContaining('Weight ID'), findsWidgets);
    expect(find.textContaining('Vision AI'), findsOneWidget);
    expect(find.textContaining('Confirmed'), findsOneWidget);
  });
}
