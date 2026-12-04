class DeviceHealth {
  const DeviceHealth({
    required this.id,
    required this.deviceType,
    this.lastSeenAt,
    this.batteryPct,
    this.rssiDbm,
    this.firmwareVersion,
  });

  final String id;
  final String deviceType;
  final DateTime? lastSeenAt;
  final int? batteryPct;
  final int? rssiDbm;
  final String? firmwareVersion;

  factory DeviceHealth.fromJson(Map<String, dynamic> json) {
    return DeviceHealth(
      id: json['id'] as String,
      deviceType: json['device_type'] as String? ?? 'litter_box',
      lastSeenAt: json['last_seen_at'] != null
          ? DateTime.tryParse(json['last_seen_at'] as String)
          : null,
      batteryPct: (json['battery_pct'] as num?)?.toInt(),
      rssiDbm: (json['rssi_dbm'] as num?)?.toInt(),
      firmwareVersion: json['firmware_version'] as String?,
    );
  }
}

class PairedDevice {
  const PairedDevice({
    required this.id,
    required this.householdId,
    this.catId,
    required this.deviceType,
    this.lastSeenAt,
    this.batteryPct,
    this.rssiDbm,
    this.firmwareVersion,
  });

  final String id;
  final String householdId;
  final String? catId;
  final String deviceType;
  final DateTime? lastSeenAt;
  final int? batteryPct;
  final int? rssiDbm;
  final String? firmwareVersion;

  factory PairedDevice.fromJson(Map<String, dynamic> json) {
    return PairedDevice(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? 'hh-8842',
      catId: json['cat_id'] as String?,
      deviceType: json['device_type'] as String? ?? 'litter_box',
      lastSeenAt: json['last_seen_at'] != null
          ? DateTime.tryParse(json['last_seen_at'] as String)
          : null,
      batteryPct: (json['battery_pct'] as num?)?.toInt(),
      rssiDbm: (json['rssi_dbm'] as num?)?.toInt(),
      firmwareVersion: json['firmware_version'] as String?,
    );
  }
}

class CatProfile {
  const CatProfile({
    required this.id,
    required this.householdId,
    required this.name,
    this.ageYears,
    this.breed,
    this.baselineWeightG,
    this.medicalNotes,
    required this.createdAt,
  });

  final String id;
  final String householdId;
  final String name;
  final double? ageYears;
  final String? breed;
  final double? baselineWeightG;
  final String? medicalNotes;
  final DateTime createdAt;

  factory CatProfile.fromJson(Map<String, dynamic> json) {
    return CatProfile(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? 'hh-8842',
      name: json['name'] as String,
      ageYears: (json['age_years'] as num?)?.toDouble(),
      breed: json['breed'] as String?,
      baselineWeightG: (json['baseline_weight_g'] as num?)?.toDouble(),
      medicalNotes: json['medical_notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }
}

class CatItem extends CatProfile {
  const CatItem({
    required super.id,
    required super.householdId,
    required super.name,
    super.ageYears,
    super.breed,
    super.baselineWeightG,
    super.medicalNotes,
    required super.createdAt,
    required this.currentStatus,
    required this.unacknowledgedAlertCount,
    this.device,
  });

  final String currentStatus;
  final int unacknowledgedAlertCount;
  final DeviceHealth? device;

  factory CatItem.fromJson(Map<String, dynamic> json) {
    return CatItem(
      id: json['id'] as String,
      householdId: json['household_id'] as String? ?? 'hh-8842',
      name: json['name'] as String,
      ageYears: (json['age_years'] as num?)?.toDouble(),
      breed: json['breed'] as String?,
      baselineWeightG: (json['baseline_weight_g'] as num?)?.toDouble(),
      medicalNotes: json['medical_notes'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      currentStatus: json['current_status'] as String? ?? 'NORMAL',
      unacknowledgedAlertCount:
          (json['unacknowledged_alert_count'] as num?)?.toInt() ?? 0,
      device: json['device'] != null
          ? DeviceHealth.fromJson(json['device'] as Map<String, dynamic>)
          : null,
    );
  }
}

class Baseline7d {
  const Baseline7d({
    required this.meanDailyVisits,
    this.meanDailyPee = 0.0,
    this.meanDailyPoop = 0.0,
    this.avgDurationSec,
    required this.meanDailyOutputG,
    required this.meanDailyWaterMl,
    required this.daysSampled,
  });

  final double meanDailyVisits;
  final double meanDailyPee;
  final double meanDailyPoop;
  final double? avgDurationSec;
  final double meanDailyOutputG;
  final double meanDailyWaterMl;
  final int daysSampled;

  factory Baseline7d.fromJson(Map<String, dynamic> json) {
    return Baseline7d(
      meanDailyVisits: (json['mean_daily_visits'] as num?)?.toDouble() ?? 0.0,
      meanDailyPee: (json['mean_daily_pee'] as num?)?.toDouble() ?? 0.0,
      meanDailyPoop: (json['mean_daily_poop'] as num?)?.toDouble() ?? 0.0,
      avgDurationSec: (json['avg_duration_sec'] as num?)?.toDouble(),
      meanDailyOutputG:
          (json['mean_daily_output_g'] as num?)?.toDouble() ?? 0.0,
      meanDailyWaterMl:
          (json['mean_daily_water_ml'] as num?)?.toDouble() ?? 0.0,
      daysSampled: (json['days_sampled'] as num?)?.toInt() ?? 0,
    );
  }
}

class DailyPoint {
  const DailyPoint({
    required this.date,
    required this.visitCount,
    this.peeCount = 0,
    this.poopCount = 0,
    this.avgDurationSec,
    required this.totalOutputG,
    required this.totalWaterMl,
    this.avgCatWeightG,
  });

  final String date;
  final int visitCount;
  final int peeCount;
  final int poopCount;
  final double? avgDurationSec;
  final double totalOutputG;
  final double totalWaterMl;
  final double? avgCatWeightG;

  factory DailyPoint.fromJson(Map<String, dynamic> json) {
    return DailyPoint(
      date: json['date'] as String,
      visitCount: (json['visit_count'] as num?)?.toInt() ?? 0,
      peeCount: (json['pee_count'] as num?)?.toInt() ?? 0,
      poopCount: (json['poop_count'] as num?)?.toInt() ?? 0,
      avgDurationSec: (json['avg_duration_sec'] as num?)?.toDouble(),
      totalOutputG: (json['total_output_g'] as num?)?.toDouble() ?? 0.0,
      totalWaterMl: (json['total_water_ml'] as num?)?.toDouble() ?? 0.0,
      avgCatWeightG: (json['avg_cat_weight_g'] as num?)?.toDouble(),
    );
  }
}

class AlertItem {
  const AlertItem({
    required this.id,
    required this.catId,
    required this.householdId,
    this.relatedEventId,
    required this.severity,
    required this.alertType,
    required this.title,
    required this.message,
    required this.recommendedAction,
    required this.triggeredAt,
    this.acknowledgedAt,
  });

  final String id;
  final String catId;
  final String householdId;
  final String? relatedEventId;
  final String severity;
  final String alertType;
  final String title;
  final String message;
  final String recommendedAction;
  final DateTime triggeredAt;
  final DateTime? acknowledgedAt;

  bool get isAcknowledged => acknowledgedAt != null;

  factory AlertItem.fromJson(Map<String, dynamic> json) {
    return AlertItem(
      id: json['id'] as String,
      catId: json['cat_id'] as String,
      householdId: json['household_id'] as String? ?? 'hh-8842',
      relatedEventId: json['related_event_id'] as String?,
      severity: json['severity'] as String? ?? 'WARNING',
      alertType: json['alert_type'] as String? ?? '',
      title: json['title'] as String? ?? 'Health Alert',
      message: json['message'] as String? ?? '',
      recommendedAction: json['recommended_action'] as String? ?? '',
      triggeredAt: DateTime.parse(json['triggered_at'] as String),
      acknowledgedAt: json['acknowledged_at'] != null
          ? DateTime.tryParse(json['acknowledged_at'] as String)
          : null,
    );
  }
}

class Recent3dMetrics {
  const Recent3dMetrics({
    this.visits,
    this.pee,
    this.poop,
    this.durationSec,
    this.outputG,
    this.waterMl,
  });

  final double? visits;
  final double? pee;
  final double? poop;
  final double? durationSec;
  final double? outputG;
  final double? waterMl;

  factory Recent3dMetrics.fromJson(Map<String, dynamic> json) {
    return Recent3dMetrics(
      visits: (json['mean_daily_visits'] as num?)?.toDouble(),
      pee: (json['mean_daily_pee'] as num?)?.toDouble(),
      poop: (json['mean_daily_poop'] as num?)?.toDouble(),
      durationSec: (json['avg_duration_sec'] as num?)?.toDouble(),
      outputG: (json['mean_daily_output_g'] as num?)?.toDouble(),
      waterMl: (json['mean_daily_water_ml'] as num?)?.toDouble(),
    );
  }
}

class BoxFreshness {
  const BoxFreshness({
    required this.freshnessScore,
    required this.visitsSinceScoop,
    required this.vocIndex,
    required this.humidityPct,
    this.lastScoopedAt,
  });

  final int freshnessScore;
  final int visitsSinceScoop;
  final int vocIndex;
  final double humidityPct;
  final DateTime? lastScoopedAt;

  factory BoxFreshness.fallback() => const BoxFreshness(
        freshnessScore: 92,
        visitsSinceScoop: 0,
        vocIndex: 85,
        humidityPct: 52.0,
      );

  factory BoxFreshness.fromJson(Map<String, dynamic> json) {
    return BoxFreshness(
      freshnessScore: (json['freshness_score'] as num?)?.toInt() ?? 92,
      visitsSinceScoop: (json['visits_since_scoop'] as num?)?.toInt() ?? 0,
      vocIndex: (json['voc_index'] as num?)?.toInt() ?? 85,
      humidityPct: (json['humidity_pct'] as num?)?.toDouble() ?? 52.0,
      lastScoopedAt: json['last_scooped_at'] != null
          ? DateTime.tryParse(json['last_scooped_at'] as String)
          : null,
    );
  }
}

class ScoopResult {
  const ScoopResult({
    required this.catId,
    required this.lastScoopedAt,
    required this.boxFreshness,
  });

  final String catId;
  final DateTime lastScoopedAt;
  final BoxFreshness boxFreshness;

  factory ScoopResult.fromJson(Map<String, dynamic> json) {
    return ScoopResult(
      catId: json['cat_id'] as String,
      lastScoopedAt: DateTime.parse(json['last_scooped_at'] as String),
      boxFreshness: BoxFreshness.fromJson(
        json['box_freshness'] as Map<String, dynamic>,
      ),
    );
  }
}

class CatSummary {
  const CatSummary({
    required this.cat,
    this.device,
    required this.currentStatus,
    required this.wellnessScore,
    required this.boxFreshness,
    required this.hourlyActivity,
    required this.baseline7d,
    this.recent3dFromApi,
    required this.dailySeries,
    required this.activeAlerts,
  });

  final CatProfile cat;
  final DeviceHealth? device;
  final String currentStatus;
  final int wellnessScore;
  final BoxFreshness boxFreshness;
  final List<int> hourlyActivity;
  final Baseline7d baseline7d;
  final Recent3dMetrics? recent3dFromApi;
  final List<DailyPoint> dailySeries;
  final List<AlertItem> activeAlerts;

  double? get latestWeightKg {
    for (var i = dailySeries.length - 1; i >= 0; i--) {
      final w = dailySeries[i].avgCatWeightG;
      if (w != null && w > 0) {
        return w / 1000.0;
      }
    }
    if (cat.baselineWeightG != null && cat.baselineWeightG! > 0) {
      return cat.baselineWeightG! / 1000.0;
    }
    return null;
  }

  String get weightTrendLabel {
    final weights = dailySeries
        .map((d) => d.avgCatWeightG)
        .whereType<double>()
        .where((w) => w > 0)
        .toList();
    if (weights.length < 4) {
      return 'Stable';
    }
    final recentSlice = weights.sublist(weights.length - 3);
    final recentAvg =
        recentSlice.fold<double>(0.0, (a, b) => a + b) / recentSlice.length;
    final earlierSlice = weights.sublist(0, weights.length - 3);
    final earlierAvg =
        earlierSlice.fold<double>(0.0, (a, b) => a + b) / earlierSlice.length;
    if (earlierAvg <= 0) return 'Stable';
    final pct = (recentAvg - earlierAvg) / earlierAvg;
    if (pct <= -0.02) return 'Trending down';
    if (pct >= 0.02) return 'Trending up';
    return 'Stable';
  }

  Recent3dMetrics get recent3d {
    if (recent3dFromApi != null) {
      return recent3dFromApi!;
    }
    if (dailySeries.isEmpty) {
      return const Recent3dMetrics();
    }
    final startIdx = dailySeries.length > 3 ? dailySeries.length - 3 : 0;
    final recent = dailySeries.sublist(startIdx);
    final n = recent.length;

    final visits = recent.fold<int>(0, (sum, d) => sum + d.visitCount) / n;
    final pee = recent.fold<int>(0, (sum, d) => sum + d.peeCount) / n;
    final poop = recent.fold<int>(0, (sum, d) => sum + d.poopCount) / n;
    final output =
        recent.fold<double>(0.0, (sum, d) => sum + d.totalOutputG) / n;
    final water =
        recent.fold<double>(0.0, (sum, d) => sum + d.totalWaterMl) / n;

    double durWeighted = 0.0;
    int visitTotal = 0;
    for (final d in recent) {
      if (d.avgDurationSec != null && d.visitCount > 0) {
        durWeighted += d.avgDurationSec! * d.visitCount;
        visitTotal += d.visitCount;
      }
    }
    final duration = visitTotal > 0 ? durWeighted / visitTotal : null;

    return Recent3dMetrics(
      visits: visits,
      pee: pee,
      poop: poop,
      durationSec: duration,
      outputG: output,
      waterMl: water,
    );
  }

  factory CatSummary.fromJson(Map<String, dynamic> json) {
    final seriesJson = (json['daily_series'] as List<dynamic>? ?? []);
    final alertsJson = (json['active_alerts'] as List<dynamic>? ?? []);
    final status = json['current_status'] as String? ?? 'NORMAL';
    final defaultWellness = switch (status) {
      'CRITICAL' => 35,
      'WARNING' => 72,
      _ => 94,
    };
    final rawHourly = (json['hourly_activity'] as List<dynamic>?)
            ?.map((e) => (e as num).toInt())
            .toList() ??
        List<int>.filled(24, 0);
    final normalizedHourly = List<int>.generate(
      24,
      (i) => i < rawHourly.length ? rawHourly[i] : 0,
    );

    return CatSummary(
      cat: CatProfile.fromJson(json['cat'] as Map<String, dynamic>),
      device: json['device'] != null
          ? DeviceHealth.fromJson(json['device'] as Map<String, dynamic>)
          : null,
      currentStatus: status,
      wellnessScore:
          (json['wellness_score'] as num?)?.toInt() ?? defaultWellness,
      boxFreshness: json['box_freshness'] != null
          ? BoxFreshness.fromJson(json['box_freshness'] as Map<String, dynamic>)
          : BoxFreshness.fallback(),
      hourlyActivity: normalizedHourly,
      baseline7d:
          Baseline7d.fromJson(json['baseline_7d'] as Map<String, dynamic>),
      recent3dFromApi: json['recent_3d'] is Map<String, dynamic>
          ? Recent3dMetrics.fromJson(json['recent_3d'] as Map<String, dynamic>)
          : null,
      dailySeries: seriesJson
          .map((e) => DailyPoint.fromJson(e as Map<String, dynamic>))
          .toList(),
      activeAlerts: alertsJson
          .map((e) => AlertItem.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}

class TelemetryEvent {
  const TelemetryEvent({
    required this.id,
    required this.eventId,
    required this.deviceId,
    required this.householdId,
    this.catId,
    required this.timestamp,
    required this.eventType,
    this.durationSec,
    this.deltaWeightG,
    this.catWeightG,
    this.waterMl,
    this.wasteType,
    this.identificationMethod,
    this.identificationConfidence,
  });

  final int id;
  final String eventId;
  final String deviceId;
  final String householdId;
  final String? catId;
  final DateTime timestamp;
  final String eventType;
  final int? durationSec;
  final double? deltaWeightG;
  final double? catWeightG;
  final double? waterMl;
  final String? wasteType;
  final String? identificationMethod;
  final double? identificationConfidence;

  factory TelemetryEvent.fromJson(Map<String, dynamic> json) {
    return TelemetryEvent(
      id: (json['id'] as num).toInt(),
      eventId: json['event_id'] as String,
      deviceId: json['device_id'] as String,
      householdId: json['household_id'] as String? ?? 'hh-8842',
      catId: json['cat_id'] as String?,
      timestamp: DateTime.parse(json['timestamp'] as String),
      eventType: json['event_type'] as String,
      durationSec: (json['duration_sec'] as num?)?.toInt(),
      deltaWeightG: (json['delta_weight_g'] as num?)?.toDouble(),
      catWeightG: (json['cat_weight_g'] as num?)?.toDouble(),
      waterMl: (json['water_ml'] as num?)?.toDouble(),
      wasteType: json['waste_type'] as String?,
      identificationMethod: json['identification_method'] as String?,
      identificationConfidence:
          (json['identification_confidence'] as num?)?.toDouble(),
    );
  }
}

class DemoLoadResult {
  const DemoLoadResult({
    required this.scenario,
    required this.catId,
    required this.eventsLoaded,
    required this.alertsTriggered,
    required this.currentStatus,
  });

  final String scenario;
  final String catId;
  final int eventsLoaded;
  final int alertsTriggered;
  final String currentStatus;

  factory DemoLoadResult.fromJson(Map<String, dynamic> json) {
    return DemoLoadResult(
      scenario: json['scenario'] as String,
      catId: json['cat_id'] as String,
      eventsLoaded: (json['events_loaded'] as num).toInt(),
      alertsTriggered: (json['alerts_triggered'] as num).toInt(),
      currentStatus: json['current_status'] as String,
    );
  }
}

class SimulatedEventResult {
  const SimulatedEventResult({
    required this.status,
    required this.anomalyCheck,
    required this.event,
  });

  final String status;
  final String anomalyCheck;
  final TelemetryEvent event;

  factory SimulatedEventResult.fromJson(Map<String, dynamic> json) {
    return SimulatedEventResult(
      status: json['status'] as String? ?? 'accepted',
      anomalyCheck: json['anomaly_check'] as String? ?? 'normal',
      event: TelemetryEvent.fromJson(json['event'] as Map<String, dynamic>),
    );
  }
}

class CatCreateInput {
  const CatCreateInput({
    required this.name,
    this.householdId = 'hh-8842',
    this.breed,
    this.ageYears,
    this.baselineWeightG,
    this.medicalNotes,
  });

  final String name;
  final String householdId;
  final String? breed;
  final double? ageYears;
  final double? baselineWeightG;
  final String? medicalNotes;

  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{
      'household_id': householdId,
      'name': name,
    };
    if (breed != null && breed!.trim().isNotEmpty) {
      map['breed'] = breed!.trim();
    }
    if (ageYears != null) {
      map['age_years'] = ageYears;
    }
    if (baselineWeightG != null) {
      map['baseline_weight_g'] = baselineWeightG;
    }
    if (medicalNotes != null && medicalNotes!.trim().isNotEmpty) {
      map['medical_notes'] = medicalNotes!.trim();
    }
    return map;
  }
}
