import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/health_models.dart';
import '../services/app_haptics.dart';
import '../state/health_controller.dart';
import '../theme/app_theme.dart';
import 'cute_components.dart';

enum ExpandedChartKind {
  dailyVisits,
  hydrationOutput,
  hourlyActivity,
  bodyWeight,
}

Future<void> showExpandedChartModal({
  required BuildContext context,
  required HealthController controller,
  required ExpandedChartKind kind,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => ExpandedChartModal(
        controller: controller,
        kind: kind,
      ),
    ),
  );
}

class ExpandedChartModal extends StatefulWidget {
  const ExpandedChartModal({
    super.key,
    required this.controller,
    required this.kind,
  });

  final HealthController controller;
  final ExpandedChartKind kind;

  @override
  State<ExpandedChartModal> createState() => _ExpandedChartModalState();

  static List<int> _effectiveHourlyCounts(
    List<int> hourlyActivity,
    List<TelemetryEvent> events,
  ) {
    final fromSummary = List<int>.generate(
      24,
      (i) => i < hourlyActivity.length ? hourlyActivity[i] : 0,
    );
    final summaryTotal = fromSummary.fold<int>(0, (a, b) => a + b);
    if (summaryTotal > 0) return fromSummary;

    final derived = List<int>.filled(24, 0);
    for (final ev in events) {
      if (ev.eventType == 'litter_visit') {
        final h = ev.timestamp.toLocal().hour;
        if (h >= 0 && h < 24) derived[h] += 1;
      }
    }
    return derived;
  }
}

class _ExpandedChartModalState extends State<ExpandedChartModal> {
  final _scrubHaptics = ChartScrubHapticTracker();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(widget.controller.localeCode);
        final summary = widget.controller.summary;
        final events = widget.controller.events;

        final (IconData icon, Color iconBg, Color iconFg, String title, String subtitle) =
            _headerMeta(l10n, summary);

        return AppLocalizationsScope(
          localizations: l10n,
          child: Scaffold(
            backgroundColor: AppColors.background,
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: iconBg,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Icon(icon, size: 20, color: iconFg),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.displayFont(fontSize: 18),
                              ),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabularStyle.copyWith(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.kind != ExpandedChartKind.hourlyActivity) ...[
                          const SizedBox(width: 8),
                          _ModalRangeToggle(
                            selectedDays: widget.controller.chartDays,
                            onChanged: widget.controller.setChartDays,
                          ),
                        ],
                        const SizedBox(width: 4),
                        IconButton(
                          key: const ValueKey('close_expanded_chart'),
                          tooltip: l10n.closeLabel,
                          onPressed: () {
                            AppHaptics.light();
                            Navigator.of(context).pop();
                          },
                          icon: const Icon(
                            Icons.close_rounded,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: summary == null
                        ? Center(
                            child: Text(
                              l10n.selectCatForTrends,
                              style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final isLandscape =
                                  constraints.maxWidth > constraints.maxHeight;
                              final chartHeight = isLandscape
                                  ? math.max(190.0, constraints.maxHeight * 0.56)
                                  : math.max(260.0, constraints.maxHeight * 0.52);

                              return SingleChildScrollView(
                                padding:
                                    const EdgeInsets.fromLTRB(16, 4, 16, 20),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    ChunkyCard(
                                      padding: const EdgeInsets.fromLTRB(
                                          14, 16, 14, 14),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _buildLegend(l10n, summary),
                                          const SizedBox(height: 12),
                                          SizedBox(
                                            height: chartHeight,
                                            child: _buildChartBody(
                                              l10n,
                                              summary,
                                              events,
                                              constraints.maxWidth - 60,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    _SummaryStatsStrip(
                                      l10n: l10n,
                                      kind: widget.kind,
                                      summary: summary,
                                      events: events,
                                      wide: constraints.maxWidth >= 520,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  (IconData, Color, Color, String, String) _headerMeta(
    AppLocalizations l10n,
    CatSummary? summary,
  ) {
    final baseline = summary?.baseline7d;
    final hasWasteBreakdown = summary != null &&
        summary.dailySeries.any((d) => d.peeCount > 0 || d.poopCount > 0);
    final hasWaterData =
        summary != null && summary.dailySeries.any((d) => d.totalWaterMl > 0);
    return switch (widget.kind) {
      ExpandedChartKind.dailyVisits => (
          Icons.pets_rounded,
          AppColors.sageSoft,
          AppColors.sageDark,
          hasWasteBreakdown ? l10n.peeVsPoopTitle : l10n.dailyLitterVisits,
          l10n.dashedBaseline(
            (baseline?.meanDailyVisits ?? 0).toStringAsFixed(1),
          ),
        ),
      ExpandedChartKind.hydrationOutput => hasWaterData
          ? (
              Icons.water_drop_rounded,
              AppColors.waterTealSoft,
              AppColors.waterTealDark,
              l10n.outputAndWaterIntake,
              '${l10n.waterMl} · ${l10n.outputG}',
            )
          : (
              Icons.scale_rounded,
              AppColors.sageSoft,
              AppColors.sageDark,
              l10n.dailyOutputTitle,
              l10n.outputG,
            ),
      ExpandedChartKind.hourlyActivity => (
          Icons.schedule_rounded,
          AppColors.nightSlateSoft,
          AppColors.nightSlate,
          l10n.hourlyActivityTitle,
          l10n.dayVsNightRhythm,
        ),
      ExpandedChartKind.bodyWeight => (
          Icons.monitor_weight_outlined,
          AppColors.apricotSoft,
          AppColors.apricotDark,
          l10n.bodyWeightTrend,
          summary?.latestWeightKg != null
              ? '${summary!.latestWeightKg!.toStringAsFixed(2)} kg · ${l10n.weightTrendText(summary.weightTrendLabel)}'
              : l10n.smartScaleWeighIns,
        ),
    };
  }

  Widget _buildLegend(AppLocalizations l10n, CatSummary summary) {
    final hasWasteBreakdown =
        summary.dailySeries.any((d) => d.peeCount > 0 || d.poopCount > 0);
    final hasWaterData =
        summary.dailySeries.any((d) => d.totalWaterMl > 0);
    return switch (widget.kind) {
      ExpandedChartKind.dailyVisits => Wrap(
          spacing: 14,
          runSpacing: 4,
          children: hasWasteBreakdown
              ? [
                  _ModalLegendDot(
                    color: AppColors.waterTeal,
                    label: l10n.wastePee,
                  ),
                  _ModalLegendDot(
                    color: AppColors.amber,
                    label: l10n.wastePoop,
                  ),
                ]
              : [
                  _ModalLegendDot(
                    color: AppColors.sage.withValues(alpha: 0.36),
                    label: l10n.typical,
                  ),
                  _ModalLegendDot(color: AppColors.sage, label: l10n.today),
                  _ModalLegendDot(color: AppColors.apricot, label: l10n.outlier),
                ],
        ),
      ExpandedChartKind.hydrationOutput => Wrap(
          spacing: 14,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: hasWaterData
              ? [
                  _ModalLegendDot(
                    color: AppColors.waterTeal,
                    label: l10n.waterMl,
                  ),
                  _ModalLegendDot(
                    color: AppColors.apricot,
                    label: l10n.outputG,
                  ),
                ]
              : [
                  _ModalLegendDot(
                    color: AppColors.sage,
                    label: l10n.outputG,
                  ),
                  Text(
                    l10n.phase2WaterNote,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
        ),
      ExpandedChartKind.hourlyActivity => Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _ModalLegendDot(color: AppColors.sage, label: l10n.dayRange),
            _ModalLegendDot(color: AppColors.nightSlate, label: l10n.nightRange),
            _ModalLegendDot(color: AppColors.amber, label: l10n.nightSpike),
          ],
        ),
      ExpandedChartKind.bodyWeight => Wrap(
          spacing: 14,
          runSpacing: 4,
          children: [
            _ModalLegendDot(
              color: AppColors.sage,
              label: l10n.bodyWeightTrend,
            ),
          ],
        ),
    };
  }

  Widget _buildChartBody(
    AppLocalizations l10n,
    CatSummary summary,
    List<TelemetryEvent> events,
    double availableWidth,
  ) {
    final safeWidth = math.max(260.0, availableWidth);
    switch (widget.kind) {
      case ExpandedChartKind.dailyVisits:
        return _buildExpandedVisitsBarChart(l10n, summary, safeWidth);
      case ExpandedChartKind.hydrationOutput:
        return _buildExpandedHydrationLineChart(l10n, summary, safeWidth);
      case ExpandedChartKind.hourlyActivity:
        return _buildExpandedHourlyChart(l10n, summary, events, safeWidth);
      case ExpandedChartKind.bodyWeight:
        return _buildExpandedWeightLineChart(l10n, summary, safeWidth);
    }
  }

  Widget _buildExpandedVisitsBarChart(
    AppLocalizations l10n,
    CatSummary summary,
    double availableWidth,
  ) {
    final series = summary.dailySeries;
    if (series.isEmpty) {
      return Center(
        child: Text(
          l10n.noDailyVisitData,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    final hasWasteBreakdown =
        series.any((d) => d.peeCount > 0 || d.poopCount > 0);
    final baseline = summary.baseline7d.meanDailyVisits;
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
    final labelStep = series.length <= 10 ? 1 : 3;
    final chartWidth = series.length > 10
        ? math.max(availableWidth, series.length * 24.0)
        : availableWidth;

    final chart = SizedBox(
      width: chartWidth,
      child: BarChart(
        BarChartData(
          maxY: maxY,
          minY: 0,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: math.max(1, (maxY / 4).ceilToDouble()),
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
                      color: AppColors.textTertiary.withValues(alpha: 0.8),
                      strokeWidth: 1.6,
                      dashArray: [6, 4],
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
                reservedSize: 30,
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
                reservedSize: 26,
                getTitlesWidget: (val, _) {
                  final idx = val.toInt();
                  if (idx < 0 || idx >= series.length || idx % labelStep != 0) {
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
            final rodWidth = series.length <= 10 ? 22.0 : 12.0;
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
                          BarChartRodStackItem(0, pee, AppColors.waterTeal),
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
                    color: AppColors.textTertiary.withValues(alpha: 0.35),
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
                    : AppColors.sage.withValues(alpha: 0.36));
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
    );

    if (series.length > 10) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: chart,
      );
    }
    return chart;
  }

  Widget _buildExpandedHydrationLineChart(
    AppLocalizations l10n,
    CatSummary summary,
    double availableWidth,
  ) {
    final series = summary.dailySeries;
    if (series.isEmpty) {
      return Center(
        child: Text(
          l10n.noHydrationData,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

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
    final labelStep = series.length <= 10 ? 1 : 3;
    final chartWidth = series.length > 10
        ? math.max(availableWidth, series.length * 24.0)
        : availableWidth;

    final waterSpots = List<FlSpot>.generate(
      series.length,
      (i) => FlSpot(i.toDouble(), series[i].totalWaterMl),
    );
    final outputSpots = List<FlSpot>.generate(
      series.length,
      (i) => FlSpot(i.toDouble(), series[i].totalOutputG),
    );

    final chart = SizedBox(
      width: chartWidth,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: LineChart(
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
                  reservedSize: 40,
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
                  reservedSize: 26,
                  interval: 1,
                  getTitlesWidget: (val, _) {
                    if ((val - val.roundToDouble()).abs() > 0.01) {
                      return const SizedBox.shrink();
                    }
                    final idx = val.round();
                    if (idx < 0 || idx >= series.length || idx % labelStep != 0) {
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
                    final prefix =
                        isWater ? l10n.waterPrefix : l10n.outputPrefix;
                    return LineTooltipItem(
                      '${series[idx].date}\n$prefix: ${rawVal.toStringAsFixed(0)} $unit',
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
                  curveSmoothness: 0.34,
                  preventCurveOverShooting: true,
                  color: AppColors.waterTeal,
                  barWidth: 2.8,
                  dotData: const FlDotData(show: true),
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
                curveSmoothness: 0.34,
                preventCurveOverShooting: true,
                color: hasWaterData ? AppColors.apricot : AppColors.sage,
                barWidth: hasWaterData ? 2.3 : 2.8,
                dotData: const FlDotData(show: true),
                belowBarData: BarAreaData(
                  show: true,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      (hasWaterData ? AppColors.apricot : AppColors.sage)
                          .withValues(alpha: 0.14),
                      (hasWaterData ? AppColors.apricot : AppColors.sage)
                          .withValues(alpha: 0.0),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (series.length > 10) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: chart,
      );
    }
    return chart;
  }

  Widget _buildExpandedHourlyChart(
    AppLocalizations l10n,
    CatSummary summary,
    List<TelemetryEvent> events,
    double availableWidth,
  ) {
    final hours = ExpandedChartModal._effectiveHourlyCounts(
      summary.hourlyActivity,
      events,
    );
    final total = hours.fold<int>(0, (a, b) => a + b);
    if (total == 0) {
      return Center(
        child: Text(
          l10n.noLitterVisitsWindow,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    final maxHour = hours.fold<int>(1, (m, v) => math.max(m, v));
    final maxY = (maxHour + 1).toDouble();

    return SizedBox(
      width: availableWidth,
      child: BarChart(
        BarChartData(
          minY: 0,
          maxY: maxY,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: math.max(1, (maxY / 4).ceilToDouble()),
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
                interval: 1,
                getTitlesWidget: (val, _) {
                  if ((val - val.roundToDouble()).abs() > 0.01) {
                    return const SizedBox.shrink();
                  }
                  final h = val.round();
                  if (h % 3 != 0) return const SizedBox.shrink();
                  final lbl = h == 0
                      ? '12a'
                      : (h < 12 ? '${h}a' : (h == 12 ? '12p' : '${h - 12}p'));
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      lbl,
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
                final h = group.x;
                final hrStr = h == 0
                    ? '12a'
                    : (h < 12 ? '${h}a' : (h == 12 ? '12p' : '${h - 12}p'));
                return BarTooltipItem(
                  '$hrStr\n${l10n.visitsTooltip(rod.toY.toInt())}',
                  const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ),
          barGroups: List.generate(24, (h) {
            final count = hours[h];
            final night = h < 6 || h >= 22;
            final spike = night && count >= 3;
            final color = spike
                ? AppColors.amber
                : (night ? AppColors.nightSlate : AppColors.sage);
            return BarChartGroupData(
              x: h,
              barRods: [
                BarChartRodData(
                  toY: count.toDouble(),
                  width: 9,
                  color: color,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(999),
                  ),
                  backDrawRodData: BackgroundBarChartRodData(
                    show: true,
                    toY: maxY,
                    color: night
                        ? AppColors.nightSlateSoft.withValues(alpha: 0.7)
                        : AppColors.subtle,
                  ),
                ),
              ],
            );
          }),
        ),
      ),
    );
  }

  Widget _buildExpandedWeightLineChart(
    AppLocalizations l10n,
    CatSummary summary,
    double availableWidth,
  ) {
    final series = summary.dailySeries;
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

    if (spots.isEmpty) {
      return Center(
        child: Text(
          l10n.noWeightData,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
      );
    }

    final isDown = summary.weightTrendLabel == 'Trending down';
    final lineColor = isDown ? AppColors.amber : AppColors.sage;
    final minY = ((minW - 0.15) * 10).floor() / 10.0;
    final maxY = ((maxW + 0.15) * 10).ceil() / 10.0;
    final ySpan = math.max(0.4, maxY - minY);
    final yInterval = ySpan / 4.0;
    final labelStep = series.length <= 10 ? 1 : 3;
    final chartWidth = series.length > 10
        ? math.max(availableWidth, series.length * 24.0)
        : availableWidth;

    final chart = SizedBox(
      width: chartWidth,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: LineChart(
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
                  reservedSize: 40,
                  interval: yInterval,
                  getTitlesWidget: (val, _) => Text(
                    val.toStringAsFixed(2),
                    style: AppTheme.tabularStyle.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textTertiary,
                    ),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 26,
                  interval: 1,
                  getTitlesWidget: (val, _) {
                    if ((val - val.roundToDouble()).abs() > 0.01) {
                      return const SizedBox.shrink();
                    }
                    final idx = val.round();
                    if (idx < 0 || idx >= series.length || idx % labelStep != 0) {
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
                  touchedIndex: (touched != null && touched.isNotEmpty)
                      ? touched.first.x.round()
                      : null,
                );
              },
              touchTooltipData: LineTouchTooltipData(
                getTooltipColor: (_) => AppColors.textPrimary,
                getTooltipItems: (touched) {
                  return touched.map((spot) {
                    final idx = math.max(
                      0,
                      math.min(series.length - 1, spot.x.round()),
                    );
                    return LineTooltipItem(
                      '${series[idx].date}\n${spot.y.toStringAsFixed(2)} kg',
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
                curveSmoothness: 0.3,
                preventCurveOverShooting: true,
                color: lineColor,
                barWidth: 2.8,
                dotData: const FlDotData(show: true),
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
    );

    if (series.length > 10) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: chart,
      );
    }
    return chart;
  }
}

class _SummaryStatsStrip extends StatelessWidget {
  const _SummaryStatsStrip({
    required this.l10n,
    required this.kind,
    required this.summary,
    required this.events,
    required this.wide,
  });

  final AppLocalizations l10n;
  final ExpandedChartKind kind;
  final CatSummary summary;
  final List<TelemetryEvent> events;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final stats = _computeStats();

    return ChunkyCard(
      padding: const EdgeInsets.all(14),
      child: wide
          ? Row(
              children: [
                for (var i = 0; i < stats.length; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: _StatCell(stat: stats[i])),
                ],
              ],
            )
          : Column(
              children: [
                Row(
                  children: [
                    Expanded(child: _StatCell(stat: stats[0])),
                    const SizedBox(width: 10),
                    Expanded(child: _StatCell(stat: stats[1])),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: _StatCell(stat: stats[2])),
                    const SizedBox(width: 10),
                    Expanded(child: _StatCell(stat: stats[3])),
                  ],
                ),
              ],
            ),
    );
  }

  List<({String label, String value, String? subValue})> _computeStats() {
    final series = summary.dailySeries;
    final base = summary.baseline7d;

    switch (kind) {
      case ExpandedChartKind.dailyVisits:
        final hasWasteBreakdown =
            series.any((d) => d.peeCount > 0 || d.poopCount > 0);
        final wasteBaselineSub = hasWasteBreakdown
            ? '${l10n.wastePee} ${base.meanDailyPee.toStringAsFixed(1)} · ${l10n.wastePoop} ${base.meanDailyPoop.toStringAsFixed(1)}'
            : null;
        if (series.isEmpty) {
          return [
            (label: l10n.statMin, value: '—', subValue: null),
            (label: l10n.statAverage, value: '—', subValue: null),
            (label: l10n.statMax, value: '—', subValue: null),
            (
              label: l10n.statBaseline7d,
              value: base.meanDailyVisits.toStringAsFixed(1),
              subValue: wasteBaselineSub,
            ),
          ];
        }
        final vals = series.map((d) => d.visitCount).toList();
        final minV = vals.reduce(math.min);
        final maxV = vals.reduce(math.max);
        final avgV = vals.fold<int>(0, (a, b) => a + b) / vals.length;
        return [
          (label: l10n.statMin, value: '$minV', subValue: null),
          (label: l10n.statAverage, value: avgV.toStringAsFixed(1), subValue: null),
          (label: l10n.statMax, value: '$maxV', subValue: null),
          (
            label: l10n.statBaseline7d,
            value: base.meanDailyVisits.toStringAsFixed(1),
            subValue: wasteBaselineSub,
          ),
        ];

      case ExpandedChartKind.hydrationOutput:
        final hasWaterData =
            series.any((d) => d.totalWaterMl > 0) || base.meanDailyWaterMl > 0;
        if (series.isEmpty) {
          return [
            (label: l10n.statMin, value: '—', subValue: null),
            (label: l10n.statAverage, value: '—', subValue: null),
            (label: l10n.statMax, value: '—', subValue: null),
            hasWaterData
                ? (
                    label: l10n.statBaseline7d,
                    value: '${base.meanDailyWaterMl.round()} ${l10n.mlUnit}',
                    subValue:
                        '${base.meanDailyOutputG.round()} ${l10n.gramUnit}',
                  )
                : (
                    label: l10n.statBaseline7d,
                    value: '${base.meanDailyOutputG.round()} ${l10n.gramUnit}',
                    subValue: null,
                  ),
          ];
        }
        final waters = series.map((d) => d.totalWaterMl).toList();
        final outputs = series.map((d) => d.totalOutputG).toList();
        final minW = waters.reduce(math.min);
        final maxW = waters.reduce(math.max);
        final avgW = waters.fold<double>(0, (a, b) => a + b) / waters.length;
        final minO = outputs.reduce(math.min);
        final maxO = outputs.reduce(math.max);
        final avgO = outputs.fold<double>(0, (a, b) => a + b) / outputs.length;
        if (!hasWaterData) {
          return [
            (
              label: l10n.statMin,
              value: '${minO.round()} ${l10n.gramUnit}',
              subValue: null,
            ),
            (
              label: l10n.statAverage,
              value: '${avgO.round()} ${l10n.gramUnit}',
              subValue: null,
            ),
            (
              label: l10n.statMax,
              value: '${maxO.round()} ${l10n.gramUnit}',
              subValue: null,
            ),
            (
              label: l10n.statBaseline7d,
              value: '${base.meanDailyOutputG.round()} ${l10n.gramUnit}',
              subValue: null,
            ),
          ];
        }
        return [
          (
            label: l10n.statMin,
            value: '${minW.round()} ${l10n.mlUnit}',
            subValue: '${minO.round()} ${l10n.gramUnit}',
          ),
          (
            label: l10n.statAverage,
            value: '${avgW.round()} ${l10n.mlUnit}',
            subValue: '${avgO.round()} ${l10n.gramUnit}',
          ),
          (
            label: l10n.statMax,
            value: '${maxW.round()} ${l10n.mlUnit}',
            subValue: '${maxO.round()} ${l10n.gramUnit}',
          ),
          (
            label: l10n.statBaseline7d,
            value: '${base.meanDailyWaterMl.round()} ${l10n.mlUnit}',
            subValue: '${base.meanDailyOutputG.round()} ${l10n.gramUnit}',
          ),
        ];

      case ExpandedChartKind.hourlyActivity:
        final hours = ExpandedChartModal._effectiveHourlyCounts(
          summary.hourlyActivity,
          events,
        );
        final minH = hours.reduce(math.min);
        final maxH = hours.reduce(math.max);
        final avgH = hours.fold<int>(0, (a, b) => a + b) / 24.0;
        return [
          (label: l10n.statMin, value: '$minH', subValue: null),
          (label: l10n.statAverage, value: avgH.toStringAsFixed(1), subValue: null),
          (label: l10n.statMax, value: '$maxH', subValue: null),
          (
            label: l10n.statBaseline7d,
            value: base.meanDailyVisits.toStringAsFixed(1),
            subValue: null,
          ),
        ];

      case ExpandedChartKind.bodyWeight:
        final weightsKg = series
            .map((d) => d.avgCatWeightG)
            .whereType<double>()
            .where((w) => w > 0)
            .map((w) => w / 1000.0)
            .toList();
        final baseKg = summary.cat.baselineWeightG != null
            ? '${(summary.cat.baselineWeightG! / 1000.0).toStringAsFixed(2)} kg'
            : (summary.latestWeightKg != null
                ? '${summary.latestWeightKg!.toStringAsFixed(2)} kg'
                : '—');
        if (weightsKg.isEmpty) {
          return [
            (label: l10n.statMin, value: '—', subValue: null),
            (label: l10n.statAverage, value: '—', subValue: null),
            (label: l10n.statMax, value: '—', subValue: null),
            (label: l10n.statBaseline7d, value: baseKg, subValue: null),
          ];
        }
        final minKg = weightsKg.reduce(math.min);
        final maxKg = weightsKg.reduce(math.max);
        final avgKg =
            weightsKg.fold<double>(0, (a, b) => a + b) / weightsKg.length;
        return [
          (
            label: l10n.statMin,
            value: '${minKg.toStringAsFixed(2)} kg',
            subValue: null,
          ),
          (
            label: l10n.statAverage,
            value: '${avgKg.toStringAsFixed(2)} kg',
            subValue: null,
          ),
          (
            label: l10n.statMax,
            value: '${maxKg.toStringAsFixed(2)} kg',
            subValue: null,
          ),
          (label: l10n.statBaseline7d, value: baseKg, subValue: null),
        ];
    }
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.stat});

  final ({String label, String value, String? subValue}) stat;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.subtle,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            stat.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            stat.value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.displayFont(
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ).merge(AppTheme.tabularStyle),
          ),
          if (stat.subValue != null) ...[
            const SizedBox(height: 1),
            Text(
              stat.subValue!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTheme.tabularStyle.copyWith(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: AppColors.apricotDark,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModalRangeToggle extends StatelessWidget {
  const _ModalRangeToggle({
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
        borderRadius: BorderRadius.circular(12),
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
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: active ? AppColors.card : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                boxShadow: active
                    ? const [
                        BoxShadow(
                          color: AppColors.shadow,
                          blurRadius: 4,
                          offset: Offset(0, 1),
                        ),
                      ]
                    : null,
              ),
              child: Text(
                '${days}D',
                style: TextStyle(
                  fontSize: 11.5,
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

class _ModalLegendDot extends StatelessWidget {
  const _ModalLegendDot({required this.color, required this.label});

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
