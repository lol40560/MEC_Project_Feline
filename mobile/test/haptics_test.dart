import 'dart:convert';

import 'package:feline_health_mobile/config/api_config.dart';
import 'package:feline_health_mobile/l10n/app_localizations.dart';
import 'package:feline_health_mobile/main.dart';
import 'package:feline_health_mobile/screens/settings_screen.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:feline_health_mobile/services/app_haptics.dart';
import 'package:feline_health_mobile/state/health_controller.dart';
import 'package:feline_health_mobile/theme/app_theme.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

HealthController _makeController() {
  final mockHttp = MockClient((req) async {
    if (req.url.path == '/api/v1/cats') {
      return http.Response(
        jsonEncode([
          {
            'id': 'cat-mochi-01',
            'household_id': 'hh-8842',
            'name': 'Mochi',
            'age_years': 4.0,
            'breed': 'Domestic Shorthair',
            'baseline_weight_g': 4350.0,
            'medical_notes': 'Healthy',
            'created_at': '2026-11-01T00:00:00Z',
            'current_status': 'NORMAL',
            'unacknowledged_alert_count': 0,
          },
        ]),
        200,
      );
    }
    if (req.url.path.endsWith('/summary')) {
      return http.Response(
        jsonEncode({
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
          'device': null,
          'current_status': 'NORMAL',
          'wellness_score': 94,
          'box_freshness': {
            'freshness_score': 88,
            'visits_since_scoop': 2,
            'voc_index': 120,
            'humidity_pct': 52.0,
            'last_scooped_at': null,
          },
          'hourly_activity': List<int>.filled(24, 1),
          'baseline_7d': {
            'mean_daily_visits': 3.0,
            'avg_duration_sec': 48.0,
            'mean_daily_output_g': 120.0,
            'mean_daily_water_ml': 180.0,
            'days_sampled': 7,
          },
          'daily_series': [
            {
              'date': '2026-12-01',
              'visit_count': 3,
              'avg_duration_sec': 48.0,
              'total_output_g': 120.0,
              'total_water_ml': 180.0,
              'avg_cat_weight_g': 4350.0,
            },
          ],
          'active_alerts': [],
        }),
        200,
      );
    }
    if (req.url.path.endsWith('/alerts')) {
      return http.Response(jsonEncode([]), 200);
    }
    if (req.url.path.endsWith('/events')) {
      return http.Response(jsonEncode([]), 200);
    }
    return http.Response('{}', 200);
  });

  return HealthController(
    apiClient: ApiClient(baseUrl: 'http://127.0.0.1:8000', httpClient: mockHttp),
    persistPreferences: true,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  GoogleFonts.config.allowRuntimeFetching = false;

  final recordedHaptics = <String?>[];

  setUp(() {
    recordedHaptics.clear();
    AppHaptics.enabled = true;
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        recordedHaptics.add(call.arguments as String?);
      }
      return null;
    });
  });

  tearDown(() {
    AppHaptics.enabled = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  test('AppHaptics maps semantic methods and respects enabled flag', () async {
    await AppHaptics.selection();
    await AppHaptics.light();
    await AppHaptics.medium();
    await AppHaptics.success();
    await AppHaptics.warning();
    await AppHaptics.error();
    await AppHaptics.trigger(AppHapticType.none);

    expect(recordedHaptics, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.lightImpact',
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.successNotification',
      'HapticFeedbackType.warningNotification',
      'HapticFeedbackType.errorNotification',
    ]);

    recordedHaptics.clear();
    AppHaptics.enabled = false;
    await AppHaptics.selection();
    await AppHaptics.medium();
    await AppHaptics.success();
    expect(recordedHaptics, isEmpty);
  });

  test('ChartScrubHapticTracker fires medium on long-press and deduplicates/throttles steps', () {
    var clock = DateTime(2026, 12, 2, 20, 0, 0);
    final tracker = ChartScrubHapticTracker(
      minStepInterval: const Duration(milliseconds: 25),
      now: () => clock,
    );

    // Desktop hover does not vibrate.
    tracker.handleTouch(
      event: FlPointerHoverEvent(
        const PointerHoverEvent(position: Offset(10, 10)),
      ),
      touchedIndex: 1,
    );
    expect(recordedHaptics, isEmpty);

    // Long press start triggers medium impact.
    tracker.handleTouch(
      event: const FlLongPressStart(
        LongPressStartDetails(localPosition: Offset(20, 20)),
      ),
      touchedIndex: 2,
    );
    expect(recordedHaptics, ['HapticFeedbackType.mediumImpact']);

    // Moving within same index does not re-trigger.
    clock = clock.add(const Duration(milliseconds: 40));
    tracker.handleTouch(
      event: const FlLongPressMoveUpdate(
        LongPressMoveUpdateDetails(localPosition: Offset(22, 20)),
      ),
      touchedIndex: 2,
    );
    expect(recordedHaptics, ['HapticFeedbackType.mediumImpact']);

    // Crossing to index 3 after interval fires selectionClick.
    clock = clock.add(const Duration(milliseconds: 30));
    tracker.handleTouch(
      event: const FlLongPressMoveUpdate(
        LongPressMoveUpdateDetails(localPosition: Offset(40, 20)),
      ),
      touchedIndex: 3,
    );
    expect(recordedHaptics, [
      'HapticFeedbackType.mediumImpact',
      'HapticFeedbackType.selectionClick',
    ]);

    // Rapid move within 5ms is throttled.
    clock = clock.add(const Duration(milliseconds: 5));
    tracker.handleTouch(
      event: const FlLongPressMoveUpdate(
        LongPressMoveUpdateDetails(localPosition: Offset(60, 20)),
      ),
      touchedIndex: 4,
    );
    expect(recordedHaptics.length, 2);

    // Ending resets; next tap starts fresh with lightImpact.
    tracker.handleTouch(
      event: const FlLongPressEnd(
        LongPressEndDetails(localPosition: Offset(60, 20)),
      ),
      touchedIndex: 4,
    );
    tracker.handleTouch(
      event: FlTapDownEvent(
        TapDownDetails(localPosition: Offset(10, 10)),
      ),
      touchedIndex: 0,
    );
    expect(recordedHaptics.last, 'HapticFeedbackType.lightImpact');
  });

  testWidgets('MainShell emits selectionClick only when changing tabs', (
    tester,
  ) async {
    final controller = _makeController();
    await controller.initialize();

    await tester.pumpWidget(
      AppLocalizationsScope(
        localizations: AppLocalizations.en,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: MainShell(
            controller: controller,
            enablePolling: false,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    recordedHaptics.clear();

    final navBar = find.byType(NavigationBar);

    // Tap active Home tab -> no haptic.
    await tester.tap(find.descendant(of: navBar, matching: find.text('Home')));
    await tester.pump();
    expect(recordedHaptics, isEmpty);

    // Switch to Trends tab -> selectionClick.
    await tester.tap(find.descendant(of: navBar, matching: find.text('Trends')));
    await tester.pump();
    expect(recordedHaptics, ['HapticFeedbackType.selectionClick']);

    // Tap Trends again -> no haptic.
    await tester.tap(find.descendant(of: navBar, matching: find.text('Trends')));
    await tester.pump();
    expect(recordedHaptics, ['HapticFeedbackType.selectionClick']);

    // Switch to Settings tab -> selectionClick.
    await tester.tap(find.descendant(of: navBar, matching: find.text('Settings')));
    await tester.pump();
    expect(recordedHaptics, [
      'HapticFeedbackType.selectionClick',
      'HapticFeedbackType.selectionClick',
    ]);
  });

  testWidgets('Settings haptics toggle persists preference and controls AppHaptics.enabled', (
    tester,
  ) async {
    final controller = _makeController();
    await controller.initialize();

    await tester.pumpWidget(
      AppLocalizationsScope(
        localizations: AppLocalizations.en,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: SettingsScreen(controller: controller),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    final toggleFinder = find.byKey(const ValueKey('haptics_toggle'));
    await tester.scrollUntilVisible(
      toggleFinder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(toggleFinder, findsOneWidget);
    expect(controller.hapticsEnabled, isTrue);
    expect(AppHaptics.enabled, isTrue);

    recordedHaptics.clear();

    // Disable haptics -> silent and persisted as false.
    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();
    expect(controller.hapticsEnabled, isFalse);
    expect(AppHaptics.enabled, isFalse);
    expect(await ApiConfig.loadHapticsEnabled(), isFalse);
    expect(recordedHaptics, isEmpty);

    // Re-enable haptics -> emits selectionClick and persists as true.
    await tester.tap(toggleFinder);
    await tester.pumpAndSettle();
    expect(controller.hapticsEnabled, isTrue);
    expect(AppHaptics.enabled, isTrue);
    expect(await ApiConfig.loadHapticsEnabled(), isTrue);
    expect(recordedHaptics, ['HapticFeedbackType.selectionClick']);
  });
}
