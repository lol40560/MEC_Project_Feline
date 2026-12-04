import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/health_models.dart';
import '../services/app_haptics.dart';
import '../state/health_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/cute_components.dart';
import '../widgets/expanded_chart_modal.dart';

class TrendsScreen extends StatelessWidget {
  const TrendsScreen({super.key, required this.controller});

  final HealthController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(controller.localeCode);
        final summary = controller.summary;
        final events = controller.events;

        return AppLocalizationsScope(
          localizations: l10n,
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 16,
              title: Text(
                summary != null
                    ? l10n.catTrends(summary.cat.name)
                    : l10n.navTrends,
                style: AppTheme.displayFont(fontSize: 21),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsets.only(right: 16),
                  child: _RangeSegmentedToggle(
                    selectedDays: controller.chartDays,
                    onChanged: controller.setChartDays,
                  ),
                ),
              ],
            ),
            body: summary == null
                ? Center(
                    child: Text(
                      l10n.selectCatForTrends,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                : RefreshIndicator(
                    color: AppColors.sage,
                    onRefresh: () {
                      AppHaptics.light();
                      return controller.refresh();
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                      children: [
                        _VisitsBarChartCard(
                          summary: summary,
                          onExpand: () {
                            AppHaptics.light();
                            showExpandedChartModal(
                              context: context,
                              controller: controller,
                              kind: ExpandedChartKind.dailyVisits,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _HydrationLineChartCard(
                          summary: summary,
                          onExpand: () {
                            AppHaptics.light();
                            showExpandedChartModal(
                              context: context,
                              controller: controller,
                              kind: ExpandedChartKind.hydrationOutput,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _HourlyActivityCard(
                          hourlyActivity: summary.hourlyActivity,
                          events: events,
                          onExpand: () {
                            AppHaptics.light();
                            showExpandedChartModal(
                              context: context,
                              controller: controller,
                              kind: ExpandedChartKind.hourlyActivity,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _BodyWeightChartCard(
                          summary: summary,
                          onExpand: () {
                            AppHaptics.light();
                            showExpandedChartModal(
                              context: context,
                              controller: controller,
                              kind: ExpandedChartKind.bodyWeight,
                            );
                          },
                        ),
                        const SizedBox(height: 16),
                        _RecentActivityCard(events: events),
                      ],
                    ),
                  ),
          ),
        );
      },
    );
  }
}

class _ExpandChartButton extends StatelessWidget {
  const _ExpandChartButton({
    super.key,
    required this.tooltip,
    required this.onTap,
  });

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.subtle,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: const SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              Icons.open_in_full_rounded,
              size: 15,
              color: AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeSegmentedToggle extends StatelessWidget {
  const _RangeSegmentedToggle({
    required this.selectedDays,
    required this.onChanged,
  });

  final int selectedDays;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.subtle,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [7, 30].map((days) {
          final active = selectedDays == days;
          return GestureDetector(
            onTap: () {
              if (days == selectedDays) return;
              AppHaptics.selection();
              onChanged(days);
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
              decoration: BoxDecoration(
                color: active ? AppColors.card : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                boxShadow: active
                    ? const [
                        BoxShadow(
                          color: AppColors.shadow,
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                '${days}D',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: active ? AppColors.sageDark : AppColors.textSecondary,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _VisitsBarChartCard extends StatefulWidget {
  const _VisitsBarChartCard({
    required this.summary,
    required this.onExpand,
  });

  final CatSummary summary;
  final VoidCallback onExpand;

  @override
  State<_VisitsBarChartCard> createState() => _VisitsBarChartCardState();
}

class _VisitsBarChartCardState extends State<_VisitsBarChartCard> {
  final _scrubHaptics = ChartScrubHapticTracker();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final series = widget.summary.dailySeries;
    final hasWasteBreakdown =
        series.any((d) => d.peeCount > 0 || d.poopCount > 0);
    final baseline = widget.summary.baseline7d.meanDailyVisits;
    final maxVisits = series.fold<double>(
      baseline,
      (m, d) => math.max(
        m,
        math.max(
          d.visitCount.toDouble(),
          (d.peeCount + d.poopCount).toDouble(),
        ),
      ),
    );
    final maxY = math.max(5.0, (maxVisits * 1.25).ceilToDouble());
    final labelStep = series.length <= 8 ? 1 : (series.length / 5).ceil();

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onExpand,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.pets_rounded,
                    size: 18,
                    color: AppColors.sageDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasWasteBreakdown
                            ? l10n.peeVsPoopTitle
                            : l10n.dailyLitterVisits,
                        style: AppTheme.displayFont(fontSize: 16.5),
                      ),
                      Text(
                        l10n.dashedBaseline(baseline.toStringAsFixed(1)),
                        style: AppTheme.tabularStyle.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _ExpandChartButton(
                  key: const ValueKey('expand_chart_dailyVisits'),
                  tooltip: l10n.expandChart,
                  onTap: widget.onExpand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: hasWasteBreakdown
                ? [
                    _LegendDot(
                      color: AppColors.waterTeal,
                      label: l10n.wastePee,
                    ),
                    _LegendDot(
                      color: AppColors.amber,
                      label: l10n.wastePoop,
                    ),
                  ]
                : [
                    _LegendDot(
                      color: AppColors.sage.withValues(alpha: 0.36),
                      label: l10n.typical,
                    ),
                    _LegendDot(color: AppColors.sage, label: l10n.today),
                    _LegendDot(color: AppColors.apricot, label: l10n.outlier),
                  ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 196,
            child: series.isEmpty
                ? Center(
                    child: Text(
                      l10n.noDailyVisitData,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : BarChart(
                    BarChartData(
                      maxY: maxY,
                      minY: 0,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval:
                            math.max(1, (maxY / 4).ceilToDouble()),
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: AppColors.gridLine,
                          strokeWidth: 1.1,
                        ),
                      ),
                      extraLinesData: ExtraLinesData(
                        horizontalLines: baseline > 0
                            ? [
                                HorizontalLine(
                                  y: baseline,
                                  color: AppColors.textTertiary
                                      .withValues(alpha: 0.75),
                                  strokeWidth: 1.5,
                                  dashArray: [5, 4],
                                ),
                              ]
                            : [],
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 28,
                            interval: math.max(1, (maxY / 4).ceilToDouble()),
                            getTitlesWidget: (val, _) => Text(
                              val.toInt().toString(),
                              style: AppTheme.tabularStyle.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            getTitlesWidget: (val, _) {
                              final idx = val.toInt();
                              if (idx < 0 ||
                                  idx >= series.length ||
                                  idx % labelStep != 0) {
                                return const SizedBox.shrink();
                              }
                              final label = series[idx].date.length >= 10
                                  ? series[idx].date.substring(5)
                                  : series[idx].date;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label,
                                  style: AppTheme.tabularStyle.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      barTouchData: BarTouchData(
                        touchCallback: (event, response) {
                          _scrubHaptics.handleTouch(
                            event: event,
                            touchedIndex: response?.spot?.touchedBarGroupIndex,
                          );
                        },
                        touchTooltipData: BarTouchTooltipData(
                          getTooltipColor: (_) => AppColors.textPrimary,
                          getTooltipItem: (group, _, rod, _) {
                            final point = series[group.x];
                            final tooltipText = hasWasteBreakdown &&
                                    (point.peeCount > 0 || point.poopCount > 0)
                                ? '${point.date}\n${l10n.wastePee}: ${point.peeCount} · ${l10n.wastePoop}: ${point.poopCount}'
                                : '${point.date}\n${l10n.visitsTooltip(rod.toY.toInt())}';
                            return BarTooltipItem(
                              tooltipText,
                              const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            );
                          },
                        ),
                      ),
                      barGroups: List.generate(series.length, (i) {
                        final point = series[i];
                        final rodWidth = series.length <= 10 ? 18.0 : 6.5;
                        if (hasWasteBreakdown) {
                          final pee = point.peeCount.toDouble();
                          final poop = point.poopCount.toDouble();
                          final stackedTotal = pee + poop;
                          if (stackedTotal > 0) {
                            return BarChartGroupData(
                              x: i,
                              barRods: [
                                BarChartRodData(
                                  toY: stackedTotal,
                                  width: rodWidth,
                                  color: AppColors.waterTeal,
                                  rodStackItems: [
                                    if (pee > 0)
                                      BarChartRodStackItem(
                                        0,
                                        pee,
                                        AppColors.waterTeal,
                                      ),
                                    if (poop > 0)
                                      BarChartRodStackItem(
                                        pee,
                                        stackedTotal,
                                        AppColors.amber,
                                      ),
                                  ],
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(6),
                                  ),
                                ),
                              ],
                            );
                          }
                          return BarChartGroupData(
                            x: i,
                            barRods: [
                              BarChartRodData(
                                toY: point.visitCount.toDouble(),
                                width: rodWidth,
                                color: AppColors.textTertiary
                                    .withValues(alpha: 0.35),
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(6),
                                ),
                              ),
                            ],
                          );
                        }

                        final count = point.visitCount;
                        final isToday = i == series.length - 1;
                        final isOutlier = baseline > 0 &&
                            (count >= baseline * 1.45 ||
                                (count == 0 && baseline >= 2.0) ||
                                (count - baseline).abs() >= 2.5);
                        final barColor = isToday
                            ? AppColors.sage
                            : (isOutlier
                                ? AppColors.apricot
                                : AppColors.sage.withValues(alpha: 0.34));

                        return BarChartGroupData(
                          x: i,
                          barRods: [
                            BarChartRodData(
                              toY: count.toDouble(),
                              width: rodWidth,
                              color: barColor,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                            ),
                          ],
                        );
                      }),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HydrationLineChartCard extends StatefulWidget {
  const _HydrationLineChartCard({
    required this.summary,
    required this.onExpand,
  });

  final CatSummary summary;
  final VoidCallback onExpand;

  @override
  State<_HydrationLineChartCard> createState() =>
      _HydrationLineChartCardState();
}

class _HydrationLineChartCardState extends State<_HydrationLineChartCard> {
  final _scrubHaptics = ChartScrubHapticTracker();

  List<double> _smoothSeries(List<double> raw) {
    if (raw.length <= 10) return raw;
    return List<double>.generate(raw.length, (i) {
      if (i == 0 || i == raw.length - 1) return raw[i];
      return raw[i - 1] * 0.25 + raw[i] * 0.50 + raw[i + 1] * 0.25;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final series = widget.summary.dailySeries;
    final hasWaterData = series.any((p) => p.totalWaterMl > 0);
    double maxVal = 50;
    for (final p in series) {
      maxVal = math.max(
        maxVal,
        hasWaterData ? math.max(p.totalWaterMl, p.totalOutputG) : p.totalOutputG,
      );
    }
    final maxY = ((maxVal * 1.2) / 50).ceil() * 50.0;
    final yInterval = math.max(50.0, (maxY / 4).roundToDouble());
    final labelStep = series.length <= 8 ? 1 : (series.length / 5).ceil();

    final smoothedWater =
        _smoothSeries(series.map((p) => p.totalWaterMl).toList());
    final smoothedOutput =
        _smoothSeries(series.map((p) => p.totalOutputG).toList());

    final waterSpots = <FlSpot>[];
    final outputSpots = <FlSpot>[];
    for (var i = 0; i < series.length; i++) {
      waterSpots.add(FlSpot(i.toDouble(), smoothedWater[i]));
      outputSpots.add(FlSpot(i.toDouble(), smoothedOutput[i]));
    }

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onExpand,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: hasWaterData
                        ? AppColors.waterTealSoft
                        : AppColors.sageSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    hasWaterData
                        ? Icons.water_drop_rounded
                        : Icons.scale_rounded,
                    size: 18,
                    color: hasWaterData
                        ? AppColors.waterTealDark
                        : AppColors.sageDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        hasWaterData
                            ? l10n.outputAndWaterIntake
                            : l10n.dailyOutputTitle,
                        style: AppTheme.displayFont(fontSize: 16.5),
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 12,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: hasWaterData
                            ? [
                                _LegendDot(
                                  color: AppColors.waterTeal,
                                  label: l10n.waterMl,
                                ),
                                _LegendDot(
                                  color: AppColors.apricot,
                                  label: l10n.outputG,
                                ),
                              ]
                            : [
                                _LegendDot(
                                  color: AppColors.sage,
                                  label: l10n.outputG,
                                ),
                                Text(
                                  l10n.phase2WaterNote,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textTertiary,
                                  ),
                                ),
                              ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _ExpandChartButton(
                  key: const ValueKey('expand_chart_hydrationOutput'),
                  tooltip: l10n.expandChart,
                  onTap: widget.onExpand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 205,
            child: series.isEmpty
                ? Center(
                    child: Text(
                      l10n.noHydrationData,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: math.max(0, series.length - 1).toDouble(),
                      minY: 0,
                      maxY: maxY,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: yInterval,
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: AppColors.gridLine,
                          strokeWidth: 1.1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 38,
                            interval: yInterval,
                            getTitlesWidget: (val, _) => Text(
                              val.toInt().toString(),
                              style: AppTheme.tabularStyle.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (val, _) {
                              if ((val - val.roundToDouble()).abs() > 0.01) {
                                return const SizedBox.shrink();
                              }
                              final idx = val.round();
                              if (idx < 0 ||
                                  idx >= series.length ||
                                  idx % labelStep != 0) {
                                return const SizedBox.shrink();
                              }
                              final label = series[idx].date.length >= 10
                                  ? series[idx].date.substring(5)
                                  : series[idx].date;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label,
                                  style: AppTheme.tabularStyle.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchCallback: (event, response) {
                          final spots = response?.lineBarSpots;
                          _scrubHaptics.handleTouch(
                            event: event,
                            touchedIndex: (spots != null && spots.isNotEmpty)
                                ? spots.first.x.round()
                                : null,
                          );
                        },
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => AppColors.textPrimary,
                          getTooltipItems: (spots) {
                            return spots.map((spot) {
                              final idx = math.max(
                                0,
                                math.min(series.length - 1, spot.x.round()),
                              );
                              final isWater = hasWaterData && spot.barIndex == 0;
                              final rawVal = isWater
                                  ? series[idx].totalWaterMl
                                  : series[idx].totalOutputG;
                              final unit = isWater ? l10n.mlUnit : l10n.gramUnit;
                              final prefix = isWater
                                  ? l10n.waterPrefix
                                  : l10n.outputPrefix;
                              return LineTooltipItem(
                                '$prefix: ${rawVal.toStringAsFixed(0)} $unit',
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [
                        if (hasWaterData)
                          LineChartBarData(
                            spots: waterSpots,
                            isCurved: true,
                            curveSmoothness: 0.38,
                            preventCurveOverShooting: true,
                            color: AppColors.waterTeal,
                            barWidth: 2.6,
                            dotData: FlDotData(show: series.length <= 10),
                            belowBarData: BarAreaData(
                              show: true,
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  AppColors.waterTeal.withValues(alpha: 0.16),
                                  AppColors.waterTeal.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        LineChartBarData(
                          spots: outputSpots,
                          isCurved: true,
                          curveSmoothness: 0.38,
                          preventCurveOverShooting: true,
                          color: hasWaterData ? AppColors.apricot : AppColors.sage,
                          barWidth: hasWaterData ? 2.1 : 2.6,
                          dotData: FlDotData(show: series.length <= 10),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                (hasWaterData
                                        ? AppColors.apricot
                                        : AppColors.sage)
                                    .withValues(alpha: 0.14),
                                (hasWaterData
                                        ? AppColors.apricot
                                        : AppColors.sage)
                                    .withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _HourlyActivityCard extends StatefulWidget {
  const _HourlyActivityCard({
    required this.hourlyActivity,
    required this.events,
    required this.onExpand,
  });

  final List<int> hourlyActivity;
  final List<TelemetryEvent> events;
  final VoidCallback onExpand;

  @override
  State<_HourlyActivityCard> createState() => _HourlyActivityCardState();
}

class _HourlyActivityCardState extends State<_HourlyActivityCard> {
  final _scrubHaptics = ChartScrubHapticTracker();
  int? _selectedHour;

  int _hourFromOffset(double dx, double width) {
    if (width <= 0) return 0;
    return ((dx / width) * 24).floor().clamp(0, 23);
  }

  bool _isNightHour(int hour) => hour < 6 || hour >= 22;

  String _hourLabel(int h) => h == 0
      ? '12a'
      : (h < 12 ? '${h}a' : (h == 12 ? '12p' : '${h - 12}p'));

  List<int> _effectiveHours() {
    final fromSummary = List<int>.generate(
      24,
      (i) => i < widget.hourlyActivity.length ? widget.hourlyActivity[i] : 0,
    );
    final summaryTotal = fromSummary.fold<int>(0, (a, b) => a + b);
    if (summaryTotal > 0) return fromSummary;

    final derived = List<int>.filled(24, 0);
    for (final ev in widget.events) {
      if (ev.eventType == 'litter_visit') {
        final h = ev.timestamp.toLocal().hour;
        if (h >= 0 && h < 24) {
          derived[h] += 1;
        }
      }
    }
    return derived;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hours = _effectiveHours();
    final total = hours.fold<int>(0, (a, b) => a + b);
    final nightTotal = <int>[
      for (var h = 0; h < 24; h++)
        if (_isNightHour(h)) hours[h],
    ].fold<int>(0, (a, b) => a + b);
    final nightShare = total > 0 ? nightTotal / total : 0.0;
    final maxHour = hours.fold<int>(1, (m, v) => math.max(m, v));
    final hasNightSpike = total > 0 &&
        (nightShare >= 0.30 ||
            hours
                .asMap()
                .entries
                .any((e) => _isNightHour(e.key) && e.value >= 3));

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onExpand,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.nightSlateSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.schedule_rounded,
                    size: 18,
                    color: AppColors.nightSlate,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.hourlyActivityTitle,
                        style: AppTheme.displayFont(fontSize: 16.5),
                      ),
                      Text(
                        total == 0
                            ? l10n.awaitingLitterTimestamps
                            : (hasNightSpike
                                ? l10n.elevatedNightActivity(
                                    (nightShare * 100).round(),
                                  )
                                : l10n.dayVsNightRhythm),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: hasNightSpike
                              ? AppColors.amberDark
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_selectedHour != null && total > 0) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.subtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${_hourLabel(_selectedHour!)} · ${hours[_selectedHour!]}',
                      style: AppTheme.tabularStyle.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                ],
                _ExpandChartButton(
                  key: const ValueKey('expand_chart_hourlyActivity'),
                  tooltip: l10n.expandChart,
                  onTap: widget.onExpand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              _LegendDot(color: AppColors.sage, label: l10n.dayRange),
              _LegendDot(color: AppColors.nightSlate, label: l10n.nightRange),
              _LegendDot(color: AppColors.amber, label: l10n.nightSpike),
            ],
          ),
          const SizedBox(height: 14),
          if (total == 0)
            Container(
              height: 84,
              width: double.infinity,
              decoration: BoxDecoration(
                color: AppColors.subtle.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.nights_stay_outlined,
                      size: 18,
                      color: AppColors.textTertiary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        l10n.noLitterVisitsWindow,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            SizedBox(
              height: 88,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onLongPressStart: (details) {
                      final h = _hourFromOffset(
                        details.localPosition.dx,
                        constraints.maxWidth,
                      );
                      _scrubHaptics.onCustomLongPressStart(h);
                      setState(() => _selectedHour = h);
                    },
                    onLongPressMoveUpdate: (details) {
                      final h = _hourFromOffset(
                        details.localPosition.dx,
                        constraints.maxWidth,
                      );
                      _scrubHaptics.onCustomScrubIndex(h);
                      if (_selectedHour != h) {
                        setState(() => _selectedHour = h);
                      }
                    },
                    onLongPressEnd: (_) => _scrubHaptics.onCustomEnd(),
                    onHorizontalDragStart: (details) {
                      final h = _hourFromOffset(
                        details.localPosition.dx,
                        constraints.maxWidth,
                      );
                      _scrubHaptics.onCustomScrubIndex(h);
                      if (_selectedHour != h) {
                        setState(() => _selectedHour = h);
                      }
                    },
                    onHorizontalDragUpdate: (details) {
                      final h = _hourFromOffset(
                        details.localPosition.dx,
                        constraints.maxWidth,
                      );
                      _scrubHaptics.onCustomScrubIndex(h);
                      if (_selectedHour != h) {
                        setState(() => _selectedHour = h);
                      }
                    },
                    onHorizontalDragEnd: (_) => _scrubHaptics.onCustomEnd(),
                    onHorizontalDragCancel: () => _scrubHaptics.onCustomEnd(),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(24, (h) {
                        final count = hours[h];
                        final night = _isNightHour(h);
                        final spike = night && count >= 3;
                        final selected = _selectedHour == h;
                        final color = spike
                            ? AppColors.amber
                            : (night ? AppColors.nightSlate : AppColors.sage);
                        final trackColor = night
                            ? AppColors.nightSlateSoft.withValues(alpha: 0.8)
                            : AppColors.subtle;
                        final fillH = count == 0
                            ? 0.0
                            : math.max(10.0, (count / maxHour) * 84.0);

                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              AppHaptics.selection();
                              setState(() {
                                _selectedHour = _selectedHour == h ? null : h;
                              });
                            },
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 1.5),
                              child: Container(
                                height: 88,
                                decoration: BoxDecoration(
                                  color: trackColor,
                                  borderRadius: BorderRadius.circular(999),
                                  border: selected
                                      ? Border.all(
                                          color: AppColors.textPrimary
                                              .withValues(alpha: 0.45),
                                          width: 1.2,
                                        )
                                      : null,
                                ),
                                alignment: Alignment.bottomCenter,
                                child: count > 0
                                    ? AnimatedContainer(
                                        duration:
                                            const Duration(milliseconds: 220),
                                        height: fillH,
                                        width: double.infinity,
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? color
                                              : color.withValues(alpha: 0.88),
                                          borderRadius:
                                              BorderRadius.circular(999),
                                        ),
                                      )
                                    : const SizedBox.shrink(),
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Expanded(
                flex: 6,
                child: _HourAxisTick('12a'),
              ),
              Expanded(
                flex: 6,
                child: _HourAxisTick('6a'),
              ),
              Expanded(
                flex: 6,
                child: _HourAxisTick('12p'),
              ),
              Expanded(
                flex: 6,
                child: _HourAxisTick('6p'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HourAxisTick extends StatelessWidget {
  const _HourAxisTick(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: AppTheme.tabularStyle.copyWith(
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _BodyWeightChartCard extends StatefulWidget {
  const _BodyWeightChartCard({
    required this.summary,
    required this.onExpand,
  });

  final CatSummary summary;
  final VoidCallback onExpand;

  @override
  State<_BodyWeightChartCard> createState() => _BodyWeightChartCardState();
}

class _BodyWeightChartCardState extends State<_BodyWeightChartCard> {
  final _scrubHaptics = ChartScrubHapticTracker();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final series = widget.summary.dailySeries;
    final spots = <FlSpot>[];
    double minW = double.infinity;
    double maxW = double.negativeInfinity;

    for (var i = 0; i < series.length; i++) {
      final g = series[i].avgCatWeightG;
      if (g != null && g > 0) {
        final kg = g / 1000.0;
        spots.add(FlSpot(i.toDouble(), kg));
        minW = math.min(minW, kg);
        maxW = math.max(maxW, kg);
      }
    }

    final latestKg = widget.summary.latestWeightKg;
    final trendLabel = widget.summary.weightTrendLabel;
    final isDown = trendLabel == 'Trending down';
    final labelStep = series.length <= 8 ? 1 : (series.length / 5).ceil();

    final minY = spots.isEmpty ? 3.5 : ((minW - 0.15) * 10).floor() / 10.0;
    final maxY = spots.isEmpty ? 5.5 : ((maxW + 0.15) * 10).ceil() / 10.0;
    final ySpan = math.max(0.4, maxY - minY);
    final yInterval = ySpan / 3.0;
    final lineColor = isDown ? AppColors.amber : AppColors.sage;

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onExpand,
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.apricotSoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.monitor_weight_outlined,
                    size: 18,
                    color: AppColors.apricotDark,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.bodyWeightTrend,
                        style: AppTheme.displayFont(fontSize: 16.5),
                      ),
                      Text(
                        latestKg != null
                            ? '${latestKg.toStringAsFixed(2)} kg · ${l10n.weightTrendText(trendLabel)}'
                            : l10n.smartScaleWeighIns,
                        style: AppTheme.tabularStyle.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isDown
                              ? AppColors.amberDark
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _ExpandChartButton(
                  key: const ValueKey('expand_chart_bodyWeight'),
                  tooltip: l10n.expandChart,
                  onTap: widget.onExpand,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 155,
            child: spots.isEmpty
                ? Center(
                    child: Text(
                      l10n.noWeightData,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : LineChart(
                    LineChartData(
                      minX: 0,
                      maxX: math.max(0, series.length - 1).toDouble(),
                      minY: minY,
                      maxY: maxY,
                      borderData: FlBorderData(show: false),
                      gridData: FlGridData(
                        show: true,
                        drawVerticalLine: false,
                        horizontalInterval: yInterval,
                        getDrawingHorizontalLine: (_) => const FlLine(
                          color: AppColors.gridLine,
                          strokeWidth: 1.1,
                        ),
                      ),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        rightTitles: const AxisTitles(
                          sideTitles: SideTitles(showTitles: false),
                        ),
                        leftTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 38,
                            interval: yInterval,
                            getTitlesWidget: (val, _) => Text(
                              val.toStringAsFixed(1),
                              style: AppTheme.tabularStyle.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ),
                        ),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            interval: 1,
                            getTitlesWidget: (val, _) {
                              if ((val - val.roundToDouble()).abs() > 0.01) {
                                return const SizedBox.shrink();
                              }
                              final idx = val.round();
                              if (idx < 0 ||
                                  idx >= series.length ||
                                  idx % labelStep != 0) {
                                return const SizedBox.shrink();
                              }
                              final label = series[idx].date.length >= 10
                                  ? series[idx].date.substring(5)
                                  : series[idx].date;
                              return Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  label,
                                  style: AppTheme.tabularStyle.copyWith(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchCallback: (event, response) {
                          final touched = response?.lineBarSpots;
                          _scrubHaptics.handleTouch(
                            event: event,
                            touchedIndex:
                                (touched != null && touched.isNotEmpty)
                                    ? touched.first.x.round()
                                    : null,
                          );
                        },
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => AppColors.textPrimary,
                          getTooltipItems: (touched) {
                            return touched.map((spot) {
                              return LineTooltipItem(
                                '${spot.y.toStringAsFixed(2)} kg',
                                const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              );
                            }).toList();
                          },
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: spots,
                          isCurved: true,
                          curveSmoothness: 0.32,
                          preventCurveOverShooting: true,
                          color: lineColor,
                          barWidth: 2.6,
                          dotData: FlDotData(show: spots.length <= 12),
                          belowBarData: BarAreaData(
                            show: true,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                lineColor.withValues(alpha: 0.16),
                                lineColor.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _RecentActivityCard extends StatelessWidget {
  const _RecentActivityCard({required this.events});

  final List<TelemetryEvent> events;

  String _dateHeader(
    DateTime localTs,
    DateTime nowLocal,
    AppLocalizations l10n,
  ) {
    final today = DateTime(nowLocal.year, nowLocal.month, nowLocal.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final day = DateTime(localTs.year, localTs.month, localTs.day);
    if (day == today) return l10n.today;
    if (day == yesterday) return l10n.yesterday;
    return DateFormat('MMM d').format(localTs);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final healthEvents =
        events.where((e) => e.eventType != 'heartbeat').toList();
    final latest20 = healthEvents.reversed.take(20).toList();
    final nowLocal = DateTime.now();

    final grouped = <({String header, List<TelemetryEvent> items})>[];
    for (final ev in latest20) {
      final header = _dateHeader(ev.timestamp.toLocal(), nowLocal, l10n);
      if (grouped.isEmpty || grouped.last.header != header) {
        grouped.add((header: header, items: [ev]));
      } else {
        grouped.last.items.add(ev);
      }
    }

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.recentActivity,
                style: AppTheme.displayFont(fontSize: 16.5),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.subtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.eventsCount(healthEvents.length),
                  style: AppTheme.tabularStyle.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (latest20.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                l10n.noActivityLast30d,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var gIdx = 0; gIdx < grouped.length; gIdx++) ...[
                  if (gIdx > 0) const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      grouped[gIdx].header,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.2,
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ),
                  for (var i = 0; i < grouped[gIdx].items.length; i++) ...[
                    if (i > 0) const Divider(),
                    _ActivityRow(event: grouped[gIdx].items[i]),
                  ],
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _ActivityRow extends StatelessWidget {
  const _ActivityRow({required this.event});

  final TelemetryEvent event;

  (Color, Color) _wastePillColors(String? wasteType) => switch (wasteType) {
        'poop' => (AppColors.amberSoft, AppColors.amberDark),
        'both' => (AppColors.violetSoft, AppColors.violetDark),
        'none' => (AppColors.subtle, AppColors.textSecondary),
        _ => (AppColors.waterTealSoft, AppColors.waterTealDark),
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeStr = DateFormat('HH:mm').format(event.timestamp.toLocal());

    final IconData icon;
    final Color badgeBg;
    final Color badgeFg;
    final String typeLabel;
    final String detailText;
    String? wasteTag;
    Color? wasteBg;
    Color? wasteFg;
    String? idTag;

    if (event.eventType == 'litter_visit') {
      icon = Icons.pets_rounded;
      badgeBg = AppColors.sageSoft;
      badgeFg = AppColors.sageDark;
      typeLabel = l10n.litterVisitLabel;
      final dur = event.durationSec != null
          ? '${event.durationSec}${l10n.secUnit}'
          : '—';
      final out = event.deltaWeightG != null
          ? '${event.deltaWeightG!.toStringAsFixed(1)}${l10n.gramUnit}'
          : '—';
      detailText = '$dur · $out';
      if (event.wasteType != null) {
        wasteTag = l10n.wasteTypeLabel(event.wasteType);
        final colors = _wastePillColors(event.wasteType);
        wasteBg = colors.$1;
        wasteFg = colors.$2;
      }
      idTag = l10n.idMethodLabel(event.identificationMethod);
    } else {
      icon = Icons.water_drop_rounded;
      badgeBg = AppColors.waterTealSoft;
      badgeFg = AppColors.waterTealDark;
      typeLabel = l10n.waterIntakeLabel;
      detailText = event.waterMl != null
          ? '${event.waterMl!.toStringAsFixed(1)} ${l10n.mlUnit}'
          : '—';
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: badgeBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: badgeFg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      typeLabel,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (wasteTag != null && wasteBg != null && wasteFg != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: wasteBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          wasteTag,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: wasteFg,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  idTag != null ? '$timeStr · $idTag' : timeStr,
                  style: AppTheme.tabularStyle.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            detailText,
            style: AppTheme.tabularStyle.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}
