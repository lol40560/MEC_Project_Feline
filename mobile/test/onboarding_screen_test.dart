import 'dart:convert';

import 'package:feline_health_mobile/models/cat_avatar.dart';
import 'package:feline_health_mobile/screens/home_screen.dart';
import 'package:feline_health_mobile/screens/onboarding_screen.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:feline_health_mobile/state/health_controller.dart';
import 'package:feline_health_mobile/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Future<void> _pumpFrames(WidgetTester tester, [int count = 5]) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  testWidgets(
      'OnboardingScreen completes 2-step flow (Cat & Avatar -> All Set -> Home)',
      (WidgetTester tester) async {
    final cats = <Map<String, dynamic>>[];
    var pairCallCount = 0;

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/devices/pair') {
        pairCallCount++;
        return http.Response('{}', 200);
      }

      if (req.url.path == '/api/v1/cats' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final created = {
          'id': 'cat-yuzu-01',
          'household_id': 'hh-8842',
          'name': body['name'],
          'age_years': body['age_years'],
          'breed': body['breed'],
          'baseline_weight_g': body['baseline_weight_g'],
          'medical_notes': body['medical_notes'],
          'created_at': '2026-12-02T10:00:00Z',
        };
        cats.add({
          ...created,
          'current_status': 'NORMAL',
          'unacknowledged_alert_count': 0,
          'device': null,
        });
        return http.Response(jsonEncode(created), 201);
      }

      if (req.url.path == '/api/v1/cats' && req.method == 'GET') {
        return http.Response(jsonEncode(cats), 200);
      }

      if (req.url.path == '/api/v1/cats/cat-yuzu-01/summary') {
        return http.Response(
          jsonEncode({
            'cat': cats.first,
            'device': null,
            'current_status': 'NORMAL',
            'baseline_7d': {
              'mean_daily_visits': 0.0,
              'avg_duration_sec': null,
              'mean_daily_output_g': 0.0,
              'mean_daily_water_ml': 0.0,
              'days_sampled': 0,
            },
            'daily_series': [],
            'active_alerts': [],
          }),
          200,
        );
      }

      if (req.url.path == '/api/v1/cats/cat-yuzu-01/alerts') {
        return http.Response(
          jsonEncode({'cat_id': 'cat-yuzu-01', 'count': 0, 'alerts': []}),
          200,
        );
      }

      if (req.url.path == '/api/v1/cats/cat-yuzu-01/events') {
        return http.Response(
          jsonEncode(
              {'cat_id': 'cat-yuzu-01', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }

      return http.Response('Not Found', 404);
    });

    final controller = HealthController(
      apiClient:
          ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
      persistPreferences: false,
    );
    await controller.initialize();

    var completed = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: StatefulBuilder(
          builder: (context, setState) {
            if (completed) {
              return HomeScreen(
                controller: controller,
                onOpenSettings: () {},
              );
            }
            return OnboardingScreen(
              controller: controller,
              onComplete: () => setState(() => completed = true),
            );
          },
        ),
      ),
    );
    await _pumpFrames(tester, 5);

    // Step 1: Customize Avatar & Add Cat directly
    expect(find.text('Meet your cat & customize avatar'), findsOneWidget);
    expect(find.text('Avatar Preview'), findsOneWidget);

    final tuxedoBtn = find.text('Tuxedo');
    await tester.ensureVisible(tuxedoBtn);
    await tester.tap(tuxedoBtn);
    await tester.pump();

    final crownBtn = find.text('Crown');
    await tester.ensureVisible(crownBtn);
    await tester.tap(crownBtn);
    await tester.pump();

    final nameField = find.widgetWithText(TextFormField, 'Cat Name *');
    await tester.ensureVisible(nameField);
    await tester.enterText(nameField, 'Yuzu');
    await tester.pump();

    final continueBtn = find.text('Continue');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await _pumpFrames(tester, 5);

    expect(pairCallCount, 0);
    expect(controller.avatarForCat('cat-yuzu-01').coat, CatCoat.tuxedo);
    expect(controller.avatarForCat('cat-yuzu-01').accessory, CatAccessory.crown);

    // Step 2: All Set -> Start Monitoring -> HomeScreen
    expect(find.text("You're all set!"), findsOneWidget);
    expect(find.text('Health Danger Alerts'), findsOneWidget);

    final startBtn = find.text('Start Monitoring');
    await tester.ensureVisible(startBtn);
    await tester.tap(startBtn);
    await _pumpFrames(tester, 6);

    expect(completed, isTrue);
    expect(controller.onboardingCompleted, isTrue);
    expect(find.text('Yuzu is purring happily!'), findsOneWidget);
    expect(pairCallCount, 0);
  });

  testWidgets(
      'OnboardingScreen supports adding multiple cats in Step 1',
      (WidgetTester tester) async {
    final cats = <Map<String, dynamic>>[];

    final mockHttp = MockClient((req) async {
      if (req.url.path == '/api/v1/cats' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final id = 'cat-${cats.length + 1}';
        final created = {
          'id': id,
          'household_id': 'hh-8842',
          'name': body['name'],
          'created_at': '2026-12-02T10:00:00Z',
        };
        cats.add({
          ...created,
          'current_status': 'NORMAL',
          'unacknowledged_alert_count': 0,
          'device': null,
        });
        return http.Response(jsonEncode(created), 201);
      }

      if (req.url.path == '/api/v1/cats' && req.method == 'GET') {
        return http.Response(jsonEncode(cats), 200);
      }

      if (req.url.path.endsWith('/summary')) {
        return http.Response(
          jsonEncode({
            'cat': cats.first,
            'device': null,
            'current_status': 'NORMAL',
            'baseline_7d': {
              'mean_daily_visits': 0.0,
              'avg_duration_sec': null,
              'mean_daily_output_g': 0.0,
              'mean_daily_water_ml': 0.0,
              'days_sampled': 0,
            },
            'daily_series': [],
            'active_alerts': [],
          }),
          200,
        );
      }

      if (req.url.path.endsWith('/alerts')) {
        return http.Response(
          jsonEncode({'cat_id': 'cat-1', 'count': 0, 'alerts': []}),
          200,
        );
      }

      if (req.url.path.endsWith('/events')) {
        return http.Response(
          jsonEncode({'cat_id': 'cat-1', 'days': 30, 'count': 0, 'events': []}),
          200,
        );
      }

      return http.Response('Not Found', 404);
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
        home: OnboardingScreen(
          controller: controller,
          onComplete: () {},
        ),
      ),
    );
    await _pumpFrames(tester, 5);

    final nameField = find.widgetWithText(TextFormField, 'Cat Name *');
    await tester.ensureVisible(nameField);
    await tester.enterText(nameField, 'Mochi');
    await tester.pump();

    final addAnotherBtn = find.text('+ Add Another Cat');
    await tester.ensureVisible(addAnotherBtn);
    await tester.tap(addAnotherBtn);
    await _pumpFrames(tester, 4);

    await tester.ensureVisible(nameField);
    await tester.enterText(nameField, 'Miso');
    await tester.pump();

    final continueBtn = find.text('Continue');
    await tester.ensureVisible(continueBtn);
    await tester.tap(continueBtn);
    await _pumpFrames(tester, 5);

    expect(find.text("You're all set!"), findsOneWidget);
    expect(find.text('Mochi'), findsOneWidget);
    expect(find.text('Miso'), findsOneWidget);
  });
}
