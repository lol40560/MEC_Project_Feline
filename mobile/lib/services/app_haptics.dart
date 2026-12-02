import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/services.dart';

enum AppHapticType {
  none,
  selection,
  light,
  medium,
  success,
  warning,
  error,
}

/// Centralized haptic feedback helper respecting the user's haptics toggle.
class AppHaptics {
  AppHaptics._();

  static bool enabled = true;

  static Future<void> trigger(AppHapticType type) {
    if (!enabled || type == AppHapticType.none) {
      return Future<void>.value();
    }
    return switch (type) {
      AppHapticType.none => Future<void>.value(),
      AppHapticType.selection => HapticFeedback.selectionClick(),
      AppHapticType.light => HapticFeedback.lightImpact(),
      AppHapticType.medium => HapticFeedback.mediumImpact(),
      AppHapticType.success => HapticFeedback.successNotification(),
      AppHapticType.warning => HapticFeedback.warningNotification(),
      AppHapticType.error => HapticFeedback.errorNotification(),
    };
  }

  static Future<void> selection() => trigger(AppHapticType.selection);
  static Future<void> light() => trigger(AppHapticType.light);
  static Future<void> medium() => trigger(AppHapticType.medium);
  static Future<void> success() => trigger(AppHapticType.success);
  static Future<void> warning() => trigger(AppHapticType.warning);
  static Future<void> error() => trigger(AppHapticType.error);
}

/// Tracks chart long-press/scrubbing gestures so haptics fire only on entry
/// and when crossing into a new data index (with light throttling).
class ChartScrubHapticTracker {
  ChartScrubHapticTracker({
    this.minStepInterval = const Duration(milliseconds: 25),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration minStepInterval;
  final DateTime Function() _now;

  int? _lastIndex;
  bool _isActive = false;
  DateTime? _lastFiredAt;

  void reset() {
    _lastIndex = null;
    _isActive = false;
    _lastFiredAt = null;
  }

  void handleTouch({
    required FlTouchEvent event,
    required int? touchedIndex,
  }) {
    if (event is FlPointerHoverEvent) return;

    if (!event.isInterestedForInteractions || touchedIndex == null) {
      reset();
      return;
    }

    if (event is FlLongPressStart) {
      _isActive = true;
      _lastIndex = touchedIndex;
      _lastFiredAt = _now();
      AppHaptics.medium();
      return;
    }

    if (!_isActive) {
      _isActive = true;
      _lastIndex = touchedIndex;
      _lastFiredAt = _now();
      AppHaptics.light();
      return;
    }

    if (touchedIndex != _lastIndex) {
      final now = _now();
      if (_lastFiredAt == null ||
          now.difference(_lastFiredAt!) >= minStepInterval) {
        AppHaptics.selection();
        _lastFiredAt = now;
      }
      _lastIndex = touchedIndex;
    }
  }

  void onCustomLongPressStart(int index) {
    _isActive = true;
    _lastIndex = index;
    _lastFiredAt = _now();
    AppHaptics.medium();
  }

  void onCustomScrubIndex(int index) {
    if (!_isActive) {
      _isActive = true;
      _lastIndex = index;
      _lastFiredAt = _now();
      AppHaptics.light();
      return;
    }
    if (index != _lastIndex) {
      final now = _now();
      if (_lastFiredAt == null ||
          now.difference(_lastFiredAt!) >= minStepInterval) {
        AppHaptics.selection();
        _lastFiredAt = now;
      }
      _lastIndex = index;
    }
  }

  void onCustomEnd() {
    reset();
  }
}
