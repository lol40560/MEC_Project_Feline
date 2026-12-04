import 'dart:convert';

import 'package:feline_health_mobile/models/cat_avatar.dart';
import 'package:feline_health_mobile/screens/home_screen.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:feline_health_mobile/state/health_controller.dart';
import 'package:feline_health_mobile/theme/app_theme.dart';
import 'package:feline_health_mobile/widgets/cute_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<void> pumpFrames(WidgetTester tester, [int count = 5]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

Map<String, dynamic> _catPayload(String status, int unackCount) => {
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
      'device': {
        'id': 'litter-box-001a',
        'device_type': 'litter_box',
        'last_seen_at': '2026-12-02T08:00:00Z',
        'battery_pct': 86,
        'rssi_dbm': -59,
        'firmware_version': '0.1.0',
      },
    };

Map<String, dynamic> _summaryPayload({
  required bool critical,
  bool scooped = false,
  double waterMl = 178.0,
}) =>
    {
      'cat': {
        'id': 'cat-mochi-01',
        'household_id': 'hh-8842',
        'name': 'Mochi',
        'age_years': 4.0,
        'breed': 'Domestic Shorthair',
        'baseline_weight_g': 4350.0,
        'medical_notes': 'Healthy',
        'created_at': '2026-12-01T00:00:00Z',
      },
      'device': {
        'id': 'litter-box-001a',
        'device_type': 'litter_box',
        'last_seen_at': '2026-12-02T08:00:00Z',
        'battery_pct': 86,
        'rssi_dbm': -59,
        'firmware_version': '0.1.0',
      },
      'current_status': critical ? 'CRITICAL' : 'NORMAL',
      'wellness_score': critical ? 34 : 94,
      'box_freshness': {
        'freshness_score': scooped ? 98 : 88,
        'visits_since_scoop': scooped ? 0 : 2,
        'voc_index': scooped ? 85 : 138,
        'humidity_pct': 54.0,
        'last_scooped_at': scooped ? '2026-12-02T08:10:00Z' : null,
      },
      'hourly_activity': List<int>.generate(24, (h) => h == 8 ? 2 : 0),
      'baseline_7d': {
        'mean_daily_visits': 3.0,
        'mean_daily_pee': 2.0,
        'mean_daily_poop': 1.0,
        'avg_duration_sec': 50.0,
        'mean_daily_output_g': 120.0,
        'mean_daily_water_ml': 180.0,
        'days_sampled': 7,
      },
      'daily_series': [
        {
          'date': '2026-11-30',
          'visit_count': 3,
          'pee_count': 2,
          'poop_count': 1,
          'avg_duration_sec': 49.0,
          'total_output_g': 118.0,
          'total_water_ml': 182.0,
          'avg_cat_weight_g': 4350.0,
        },
        {
          'date': '2026-12-01',
          'visit_count': critical ? 9 : 3,
          'pee_count': critical ? 2 : 2,
          'poop_count': critical ? 0 : 1,
          'avg_duration_sec': critical ? 9.0 : 52.0,
          'total_output_g': critical ? 12.0 : 122.0,
          'total_water_ml': waterMl,
          'avg_cat_weight_g': 4350.0,
        }
      ],
      'active_alerts': critical
          ? [
              {
                'id': 'alert-flutd-1',
                'cat_id': 'cat-mochi-01',
                'household_id': 'hh-8842',
                'related_event_id': 'evt-1',
                'severity': 'CRITICAL',
                'alert_type': 'FLUTD_FREQUENCY_SPIKE',
                'title': 'Urgent: Frequent Straining with Minimal Output',
                'message': '9 litter box visits in 24h with 9.0s avg duration.',
                'recommended_action':
                    'Check litter box for straining and contact a veterinarian immediately.',
                'metrics_snapshot': {},
                'triggered_at': '2026-12-02T07:50:00Z',
                'acknowledged_at': null,
              }
            ]
          : [],
    };

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'HomeScreen renders Hero Stage, integrated Wellness Ring, Sparklines, Sensor Sheet, Petting, Freshness & Quest Sync on 360px mobile viewport',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var scooped = false;

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(jsonEncode([_catPayload('NORMAL', 0)]), 200);
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryPayload(critical: false, scooped: scooped)),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/scoop' &&
          req.method == 'POST') {
        scooped = true;
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'last_scooped_at': '2026-12-02T08:10:00Z',
            'box_freshness': {
              'freshness_score': 98,
              'visits_since_scoop': 0,
              'voc_index': 85,
              'humidity_pct': 54.0,
              'last_scooped_at': '2026-12-02T08:10:00Z',
            },
          }),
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
          jsonEncode(
              {'cat_id': 'cat-mochi-01', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: HomeScreen(controller: controller),
      ),
    );
    await pumpFrames(tester, 8);

    // Hero stage + integrated wellness ring (no redundant pill) + weight pill + sparklines
    expect(find.text('Mochi is purring happily!'), findsOneWidget);
    expect(
      find.text(
          'Litter habits and daily hydration look steady and right on baseline.'),
      findsOneWidget,
    );
    expect(find.byType(CatMascot), findsNWidgets(2));
    expect(find.byType(WellnessScoreRing), findsOneWidget);
    expect(find.text('94 · Thriving'), findsNothing);
    expect(find.text('94'), findsOneWidget);
    expect(find.text('Thriving'), findsOneWidget);
    expect(find.byType(MiniSparkline), findsNWidgets(4));
    expect(find.text('On track'), findsNWidgets(4));
    expect(find.textContaining('4.35 kg · Stable · Auto-ID ready'),
        findsOneWidget);
    expect(find.text('Pee / Day'), findsOneWidget);
    expect(find.text('Poop / Day'), findsOneWidget);
    expect(find.text('Avg Duration'), findsOneWidget);
    expect(find.text('Daily Output'), findsOneWidget);
    expect(find.text('Daily Water'), findsNothing);
    expect(find.text('Vet PDF'), findsOneWidget);

    // Tap-to-pet shows playful bubble
    expect(find.text('Purrrr~ Mochi feels great!'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('hero_cat_mascot')));
    await pumpFrames(tester, 4);
    expect(find.text('Purrrr~ Mochi feels great!'), findsOneWidget);

    // Sensor indicator inside Litter Box Freshness opens ESP32 diagnostics sheet
    final sensorStatus = find.text('Sensor Online · 86%');
    await tester.scrollUntilVisible(
      sensorStatus,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpFrames(tester, 2);
    expect(sensorStatus, findsOneWidget);
    await tester.tap(sensorStatus);
    await pumpFrames(tester, 4);
    expect(find.text('ESP32 Sensor Diagnostics'), findsOneWidget);
    expect(find.text('litter-box-001a'), findsOneWidget);
    expect(find.text('-59 dBm'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await pumpFrames(tester, 4);

    // Litter Box Freshness & "I Scooped!" resets freshness and auto-checks quest
    final freshnessText =
        find.text('Freshness 88% · 2 visits since scoop · Humidity 54%');
    await tester.scrollUntilVisible(
      freshnessText,
      180,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpFrames(tester, 2);
    expect(freshnessText, findsOneWidget);

    final scoopBtn = find.text('I Scooped!');
    await tester.scrollUntilVisible(
      scoopBtn,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpFrames(tester, 2);
    await tester.tap(scoopBtn);
    await pumpFrames(tester, 6);

    expect(scooped, isTrue);
    expect(
      find.text('Freshness 98% · 0 visits since scoop · Humidity 54%'),
      findsOneWidget,
    );
    expect(controller.completedQuestIds.contains('scoop'), isTrue);

    // Toggle another Daily Care Quest
    final waterQuest = find.text('Refresh water bowl');
    await tester.scrollUntilVisible(
      waterQuest,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpFrames(tester, 2);
    expect(find.text('1/3 done today'), findsOneWidget);
    await tester.tap(waterQuest);
    await pumpFrames(tester, 3);
    expect(find.text('2/3 done today'), findsOneWidget);
  });

  testWidgets(
      'Tapping Scoop litter box quest triggers backend scoop & resets freshness',
      (WidgetTester tester) async {
    var scoopCalls = 0;

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(jsonEncode([_catPayload('NORMAL', 0)]), 200);
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryPayload(critical: false, scooped: scoopCalls > 0)),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/scoop' &&
          req.method == 'POST') {
        scoopCalls++;
        return http.Response(
          jsonEncode({
            'cat_id': 'cat-mochi-01',
            'last_scooped_at': '2026-12-02T08:10:00Z',
            'box_freshness': {
              'freshness_score': 98,
              'visits_since_scoop': 0,
              'voc_index': 85,
              'humidity_pct': 54.0,
              'last_scooped_at': '2026-12-02T08:10:00Z',
            },
          }),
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
          jsonEncode(
              {'cat_id': 'cat-mochi-01', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: HomeScreen(controller: controller),
      ),
    );
    await pumpFrames(tester, 6);

    final scoopQuest = find.text('Scoop litter box');
    await tester.scrollUntilVisible(
      scoopQuest,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await pumpFrames(tester, 2);
    await tester.tap(scoopQuest);
    await pumpFrames(tester, 6);

    expect(scoopCalls, 1);
    expect(controller.completedQuestIds.contains('scoop'), isTrue);
    expect(find.text('Synced'), findsOneWidget);
  });

  testWidgets('HomeScreen renders CRITICAL alert and acknowledges it live',
      (WidgetTester tester) async {
    var acknowledged = false;

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/alerts/alert-flutd-1/acknowledge') {
        acknowledged = true;
        return http.Response(
          jsonEncode({
            'id': 'alert-flutd-1',
            'cat_id': 'cat-mochi-01',
            'household_id': 'hh-8842',
            'related_event_id': 'evt-1',
            'severity': 'CRITICAL',
            'alert_type': 'FLUTD_FREQUENCY_SPIKE',
            'title': 'Urgent: Frequent Straining with Minimal Output',
            'message': '9 litter box visits in 24h with 9.0s avg duration.',
            'recommended_action':
                'Check litter box for straining and contact a veterinarian immediately.',
            'metrics_snapshot': {},
            'triggered_at': '2026-12-02T07:50:00Z',
            'acknowledged_at': '2026-12-02T08:05:00Z',
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats') {
        return http.Response(
          jsonEncode([
            _catPayload(
                acknowledged ? 'NORMAL' : 'CRITICAL', acknowledged ? 0 : 1)
          ]),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryPayload(critical: !acknowledged)),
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
          jsonEncode(
              {'cat_id': 'cat-mochi-01', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: HomeScreen(controller: controller),
      ),
    );
    await pumpFrames(tester, 8);

    expect(find.text('Mochi needs your help right now!'), findsOneWidget);
    expect(
      find.text('Urgent: Frequent Straining with Minimal Output'),
      findsOneWidget,
    );
    expect(find.text('Got it — Acknowledge'), findsOneWidget);

    final ackBtn = find.text('Got it — Acknowledge');
    await tester.drag(find.byType(ListView), const Offset(0, -220));
    await pumpFrames(tester, 3);
    await tester.tap(ackBtn);
    await pumpFrames(tester, 6);

    expect(acknowledged, isTrue);
    expect(find.text('Mochi is purring happily!'), findsOneWidget);
    expect(find.text('Got it — Acknowledge'), findsNothing);
  });

  testWidgets(
      'CatMascot renders custom CatAvatarConfig across all moods and variants',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              CatMascot(
                status: 'NORMAL',
                mood: CatMood.thriving,
                variant: CatMascotVariant.seated,
                avatar: CatAvatarConfig(
                  coat: CatCoat.tuxedo,
                  pattern: CatPattern.bicolor,
                  eyeColor: CatEyeColor.emerald,
                  accessory: CatAccessory.crown,
                ),
                size: 90,
              ),
              CatMascot(
                status: 'NORMAL',
                mood: CatMood.curiousWater,
                variant: CatMascotVariant.seated,
                avatar: CatAvatarConfig(
                  coat: CatCoat.calico,
                  pattern: CatPattern.spotted,
                  eyeColor: CatEyeColor.skyBlue,
                  accessory: CatAccessory.bandana,
                ),
                size: 90,
              ),
              CatMascot(
                status: 'NORMAL',
                mood: CatMood.sniffFreshness,
                variant: CatMascotVariant.portrait,
                avatar: CatAvatarConfig(
                  coat: CatCoat.russianBlue,
                  pattern: CatPattern.solid,
                  eyeColor: CatEyeColor.hazel,
                  accessory: CatAccessory.bellCollar,
                ),
                size: 40,
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(CatMascot), findsNWidgets(3));
  });

  testWidgets(
      'HomeScreen renders 1-tap multi-cat disambiguation card and assigns visit to Yuzu',
      (WidgetTester tester) async {
    var assignedCatId = '';
    var hasUnassigned = true;

    final yuzuCat = {
      'id': 'cat-yuzu-02',
      'household_id': 'hh-8842',
      'name': 'Yuzu',
      'age_years': 3.0,
      'breed': 'Domestic Shorthair',
      'baseline_weight_g': 3200.0,
      'medical_notes': '2nd household cat',
      'created_at': '2026-12-01T00:00:00Z',
      'current_status': 'NORMAL',
      'unacknowledged_alert_count': 0,
      'device': _catPayload('NORMAL', 0)['device'],
    };

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats') {
        return http.Response(
          jsonEncode([_catPayload('NORMAL', 0), yuzuCat]),
          200,
        );
      }
      if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
        return http.Response(
          jsonEncode(_summaryPayload(critical: false, waterMl: 0.0)),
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
          jsonEncode(
              {'cat_id': 'cat-mochi-01', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }
      if (req.url.path == '/api/v1/events/unassigned') {
        return http.Response(
          jsonEncode({
            'count': hasUnassigned ? 1 : 0,
            'events': hasUnassigned
                ? [
                    {
                      'id': 99,
                      'event_id': 'evt-ambiguous-1',
                      'device_id': 'litter-box-001a',
                      'household_id': 'hh-8842',
                      'cat_id': null,
                      'timestamp': '2026-12-02T09:15:00Z',
                      'event_type': 'litter_visit',
                      'duration_sec': 42,
                      'delta_weight_g': 36.0,
                      'cat_weight_g': 3790.0,
                      'water_ml': null,
                      'waste_type': 'pee',
                      'identification_method': 'unassigned',
                      'identification_confidence': 0.62,
                    }
                  ]
                : [],
          }),
          200,
        );
      }
      if (req.url.path == '/api/v1/events/evt-ambiguous-1/assign-cat' &&
          req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        assignedCatId = body['cat_id'] as String;
        hasUnassigned = false;
        return http.Response(
          jsonEncode({
            'id': 99,
            'event_id': 'evt-ambiguous-1',
            'device_id': 'litter-box-001a',
            'household_id': 'hh-8842',
            'cat_id': assignedCatId,
            'timestamp': '2026-12-02T09:15:00Z',
            'event_type': 'litter_visit',
            'duration_sec': 42,
            'delta_weight_g': 36.0,
            'cat_weight_g': 3790.0,
            'water_ml': null,
            'waste_type': 'pee',
            'identification_method': 'manual',
            'identification_confidence': 1.0,
          }),
          200,
        );
      }
      return http.Response('Not found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      persistPreferences: false,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: HomeScreen(controller: controller),
      ),
    );
    await pumpFrames(tester, 8);

    expect(find.text('Who just used the litter box?'), findsOneWidget);
    expect(find.textContaining('62% match'), findsOneWidget);

    final yuzuChip = find.byKey(const ValueKey('assign_cat_chip_cat-yuzu-02'));
    await tester.scrollUntilVisible(
      yuzuChip,
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(yuzuChip);
    await pumpFrames(tester, 6);

    expect(assignedCatId, 'cat-yuzu-02');
    expect(find.text('Who just used the litter box?'), findsNothing);
    expect(find.text('Confirmed visit for Yuzu ✓'), findsOneWidget);
  });
}
