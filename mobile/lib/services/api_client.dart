import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/health_models.dart';

class ApiException implements Exception {
  ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  @override
  String toString() => 'ApiException($statusCode): $message';
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 12),
  })  : _baseUrl = ApiConfig.normalizeBaseUrl(baseUrl),
        _http = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  String _baseUrl;
  final http.Client _http;
  final bool _ownsClient;
  final Duration timeout;

  String get baseUrl => _baseUrl;

  void updateBaseUrl(String newBaseUrl) {
    _baseUrl = ApiConfig.normalizeBaseUrl(newBaseUrl);
  }

  Uri _uri(String path, [Map<String, String>? queryParameters]) {
    final parsed = Uri.parse('$_baseUrl$path');
    if (queryParameters == null || queryParameters.isEmpty) {
      return parsed;
    }
    return parsed.replace(queryParameters: queryParameters);
  }

  String vetReportUrl(String catId, {int days = 30}) {
    return vetReportUri(catId, days: days).toString();
  }

  Uri vetReportUri(String catId, {int days = 30}) {
    final encodedId = Uri.encodeComponent(catId);
    return _uri(
      '/api/v1/cats/$encodedId/vet-report.pdf',
      {'days': days.toString()},
    );
  }

  Future<bool> checkHealth() async {
    final resp = await _http.get(_uri('/health')).timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    return data['status'] == 'ok';
  }

  Future<List<CatItem>> getCats() async {
    final resp = await _http.get(_uri('/api/v1/cats')).timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((item) => CatItem.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<CatProfile> createCat(CatCreateInput input) async {
    final resp = await _http
        .post(
          _uri('/api/v1/cats'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(input.toJson()),
        )
        .timeout(timeout);
    if (resp.statusCode != 201 && resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return CatProfile.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<CatSummary> getCatSummary(String catId, {int days = 30}) async {
    final encodedId = Uri.encodeComponent(catId);
    final resp = await _http
        .get(_uri('/api/v1/cats/$encodedId/summary', {'days': '$days'}))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return CatSummary.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<ScoopResult> recordScoop(String catId) async {
    final encodedId = Uri.encodeComponent(catId);
    final resp = await _http
        .post(_uri('/api/v1/cats/$encodedId/scoop'))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return ScoopResult.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<List<TelemetryEvent>> getCatEvents(String catId,
      {int days = 30}) async {
    final encodedId = Uri.encodeComponent(catId);
    final resp = await _http
        .get(_uri('/api/v1/cats/$encodedId/events', {'days': '$days'}))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final eventsJson = body['events'] as List<dynamic>? ?? [];
    return eventsJson
        .map((e) => TelemetryEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<List<AlertItem>> getCatAlerts(String catId) async {
    final encodedId = Uri.encodeComponent(catId);
    final resp = await _http
        .get(_uri('/api/v1/cats/$encodedId/alerts'))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final alertsJson = body['alerts'] as List<dynamic>? ?? [];
    return alertsJson
        .map((e) => AlertItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AlertItem> acknowledgeAlert(String alertId) async {
    final encodedId = Uri.encodeComponent(alertId);
    final resp = await _http
        .post(_uri('/api/v1/alerts/$encodedId/acknowledge'))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return AlertItem.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<DemoLoadResult> loadDemoScenario(String scenario) async {
    final resp = await _http
        .post(_uri('/api/v1/demo/load-scenario', {'scenario': scenario}))
        .timeout(const Duration(seconds: 25));
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return DemoLoadResult.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<SimulatedEventResult> simulateEvent(String eventType) async {
    final resp = await _http
        .post(_uri('/api/v1/demo/simulate-event', {'event_type': eventType}))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return SimulatedEventResult.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<SimulatedEventResult> simulateAmbiguousVisit() async {
    final resp = await _http
        .post(_uri('/api/v1/demo/simulate-ambiguous-visit'))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return SimulatedEventResult.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<List<TelemetryEvent>> getUnassignedEvents({
    String? householdId,
  }) async {
    final query = <String, String>{};
    if (householdId != null) {
      query['household_id'] = householdId;
    }
    final resp = await _http
        .get(_uri('/api/v1/events/unassigned', query))
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final eventsJson = body['events'] as List<dynamic>? ?? [];
    return eventsJson
        .map((e) => TelemetryEvent.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<TelemetryEvent> assignEventCat(String eventId, String catId) async {
    final encodedId = Uri.encodeComponent(eventId);
    final resp = await _http
        .post(
          _uri('/api/v1/events/$encodedId/assign-cat'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'cat_id': catId}),
        )
        .timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    return TelemetryEvent.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  Future<List<PairedDevice>> getDevices() async {
    final resp = await _http.get(_uri('/api/v1/devices')).timeout(timeout);
    if (resp.statusCode != 200) {
      throw _buildError(resp);
    }
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => PairedDevice.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<PairedDevice> pairDevice({
    required String deviceId,
    String deviceType = 'litter_box',
    String? catId,
    String householdId = 'hh-8842',
  }) async {
    final body = <String, dynamic>{
      'device_id': deviceId,
      'device_type': deviceType,
      'household_id': householdId,
    };
    if (catId != null) {
      body['cat_id'] = catId;
    }
    final resp = await _http
        .post(
          _uri('/api/v1/devices/pair'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
    if (resp.statusCode != 200 && resp.statusCode != 201) {
      throw _buildError(resp);
    }
    return PairedDevice.fromJson(
      jsonDecode(resp.body) as Map<String, dynamic>,
    );
  }

  ApiException _buildError(http.Response resp) {
    var message = 'HTTP ${resp.statusCode}';
    try {
      final decoded = jsonDecode(resp.body);
      if (decoded is Map<String, dynamic> && decoded['detail'] != null) {
        message = decoded['detail'].toString();
      }
    } catch (_) {
      if (resp.body.isNotEmpty) {
        message = resp.body;
      }
    }
    return ApiException(resp.statusCode, message);
  }

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }
}
