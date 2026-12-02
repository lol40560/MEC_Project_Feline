import 'dart:convert';

import 'package:feline_health_mobile/models/health_models.dart';
import 'package:feline_health_mobile/services/api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('ApiClient', () {
    test('builds Vet PDF URI properly', () {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000/',
        httpClient: MockClient((_) async => http.Response('{}', 200)),
      );
      expect(
        client.vetReportUrl('cat-mochi-01', days: 30),
        'http://127.0.0.1:8000/api/v1/cats/cat-mochi-01/vet-report.pdf?days=30',
      );
    });

    test('checkHealth returns true on ok', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((req) async {
          expect(req.url.path, '/health');
          return http.Response(jsonEncode({'status': 'ok'}), 200);
        }),
      );
      expect(await client.checkHealth(), isTrue);
    });

    test('getCats parses list of CatItem', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((req) async {
          expect(req.url.path, '/api/v1/cats');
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
                'created_at': '2026-12-01T00:00:00Z',
                'current_status': 'NORMAL',
                'unacknowledged_alert_count': 0,
                'device': {
                  'id': 'litter-box-001a',
                  'device_type': 'litter_box',
                  'last_seen_at': '2026-12-02T08:00:00Z',
                  'battery_pct': 85,
                  'rssi_dbm': -60,
                  'firmware_version': '0.1.0',
                },
              }
            ]),
            200,
          );
        }),
      );

      final cats = await client.getCats();
      expect(cats, hasLength(1));
      expect(cats.first.name, 'Mochi');
      expect(cats.first.currentStatus, 'NORMAL');
      expect(cats.first.device?.batteryPct, 85);
    });

    test('createCat posts payload and parses created profile', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((req) async {
          expect(req.method, 'POST');
          expect(req.url.path, '/api/v1/cats');
          final sent = jsonDecode(req.body) as Map<String, dynamic>;
          expect(sent['name'], 'Yuzu');
          return http.Response(
            jsonEncode({
              'id': 'cat-yuzu-02',
              'household_id': 'hh-8842',
              'name': 'Yuzu',
              'age_years': 5.0,
              'breed': 'Shorthair',
              'baseline_weight_g': 4600.0,
              'medical_notes': null,
              'created_at': '2026-12-02T00:00:00Z',
            }),
            201,
          );
        }),
      );

      final created = await client.createCat(
        const CatCreateInput(
          name: 'Yuzu',
          breed: 'Shorthair',
          ageYears: 5.0,
          baselineWeightG: 4600.0,
        ),
      );
      expect(created.id, 'cat-yuzu-02');
      expect(created.name, 'Yuzu');
    });

    test('getCatSummary, getCatEvents, getCatAlerts, acknowledgeAlert & loadDemoScenario',
        () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((req) async {
          if (req.url.path == '/api/v1/cats/cat-mochi-01/summary') {
            expect(req.url.queryParameters['days'], '7');
            return http.Response(
              jsonEncode({
                'cat': {
                  'id': 'cat-mochi-01',
                  'household_id': 'hh-8842',
                  'name': 'Mochi',
                  'created_at': '2026-12-01T00:00:00Z',
                },
                'device': null,
                'current_status': 'WARNING',
                'wellness_score': 71,
                'box_freshness': {
                  'freshness_score': 82,
                  'visits_since_scoop': 3,
                  'voc_index': 168,
                  'humidity_pct': 61.5,
                  'last_scooped_at': null,
                },
                'hourly_activity': List<int>.generate(24, (i) => i == 9 ? 2 : 0),
                'baseline_7d': {
                  'mean_daily_visits': 3.0,
                  'avg_duration_sec': 50.0,
                  'mean_daily_output_g': 120.0,
                  'mean_daily_water_ml': 180.0,
                  'days_sampled': 7,
                },
                'daily_series': [
                  {
                    'date': '2026-12-01',
                    'visit_count': 3,
                    'avg_duration_sec': 48.0,
                    'total_output_g': 170.0,
                    'total_water_ml': 255.0,
                    'avg_cat_weight_g': 4340.0,
                  }
                ],
                'active_alerts': [],
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/cats/cat-mochi-01/events') {
            return http.Response(
              jsonEncode({
                'cat_id': 'cat-mochi-01',
                'days': 30,
                'count': 1,
                'events': [
                  {
                    'id': 1,
                    'event_id': 'evt-1',
                    'device_id': 'litter-box-001a',
                    'household_id': 'hh-8842',
                    'cat_id': 'cat-mochi-01',
                    'timestamp': '2026-12-02T08:00:00Z',
                    'event_type': 'litter_visit',
                    'duration_sec': 45,
                    'delta_weight_g': 40.0,
                    'cat_weight_g': 4350.0,
                    'water_ml': null,
                    'created_at': '2026-12-02T08:00:00Z',
                  }
                ],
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
          if (req.url.path == '/api/v1/alerts/alert-1/acknowledge') {
            return http.Response(
              jsonEncode({
                'id': 'alert-1',
                'cat_id': 'cat-mochi-01',
                'household_id': 'hh-8842',
                'related_event_id': 'evt-1',
                'severity': 'CRITICAL',
                'alert_type': 'FLUTD_FREQUENCY_SPIKE',
                'title': 'Urgent alert',
                'message': 'Straining detected',
                'recommended_action': 'Call vet',
                'metrics_snapshot': {},
                'triggered_at': '2026-12-02T08:00:00Z',
                'acknowledged_at': '2026-12-02T08:15:00Z',
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/cats/cat-mochi-01/scoop' &&
              req.method == 'POST') {
            return http.Response(
              jsonEncode({
                'cat_id': 'cat-mochi-01',
                'last_scooped_at': '2026-12-02T12:00:00Z',
                'box_freshness': {
                  'freshness_score': 98,
                  'visits_since_scoop': 0,
                  'voc_index': 85,
                  'humidity_pct': 52.0,
                  'last_scooped_at': '2026-12-02T12:00:00Z',
                },
              }),
              200,
            );
          }
          if (req.url.path == '/api/v1/demo/load-scenario') {
            expect(req.url.queryParameters['scenario'], 'flutd');
            return http.Response(
              jsonEncode({
                'scenario': 'flutd',
                'cat_id': 'cat-mochi-01',
                'events_loaded': 231,
                'alerts_triggered': 4,
                'current_status': 'CRITICAL',
              }),
              200,
            );
          }
          return http.Response('Not Found', 404);
        }),
      );

      final summary = await client.getCatSummary('cat-mochi-01', days: 7);
      expect(summary.currentStatus, 'WARNING');
      expect(summary.wellnessScore, 71);
      expect(summary.boxFreshness.freshnessScore, 82);
      expect(summary.boxFreshness.vocIndex, 168);
      expect(summary.hourlyActivity, hasLength(24));
      expect(summary.hourlyActivity[9], 2);
      expect(summary.recent3d.waterMl, 255.0);

      final scoop = await client.recordScoop('cat-mochi-01');
      expect(scoop.boxFreshness.freshnessScore, 98);
      expect(scoop.boxFreshness.visitsSinceScoop, 0);

      final events = await client.getCatEvents('cat-mochi-01');
      expect(events, hasLength(1));
      expect(events.first.eventType, 'litter_visit');

      final alerts = await client.getCatAlerts('cat-mochi-01');
      expect(alerts, isEmpty);

      final acked = await client.acknowledgeAlert('alert-1');
      expect(acked.isAcknowledged, isTrue);

      final demo = await client.loadDemoScenario('flutd');
      expect(demo.currentStatus, 'CRITICAL');
      expect(demo.eventsLoaded, 231);
    });

    test('throws ApiException on HTTP error response', () async {
      final client = ApiClient(
        baseUrl: 'http://127.0.0.1:8000',
        httpClient: MockClient((_) async {
          return http.Response(
            jsonEncode({'detail': "Cat 'missing' not found"}),
            404,
          );
        }),
      );

      expect(
        () => client.getCatSummary('missing'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.statusCode, 'statusCode', 404)
              .having((e) => e.message, 'message', contains('not found')),
        ),
      );
    });
  });
}
