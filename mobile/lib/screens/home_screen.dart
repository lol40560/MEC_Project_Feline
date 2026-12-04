import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';
import '../models/health_models.dart';
import '../services/app_haptics.dart';
import '../state/health_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/cute_components.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    this.onOpenSettings,
  });

  final HealthController controller;
  final VoidCallback? onOpenSettings;

  Future<void> _openVetPdf(BuildContext context, AppLocalizations l10n) async {
    AppHaptics.light();
    final uri = controller.vetReportUri(days: 30);
    if (uri == null) return;
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok) {
      AppHaptics.error();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.pdfOpenError(uri.toString()))),
        );
      }
    }
  }

  Future<void> _handleScoop(BuildContext context, AppLocalizations l10n) async {
    AppHaptics.medium();
    try {
      await controller.scoopLitterBox();
      AppHaptics.success();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.scoopSuccessSnackbar)),
        );
      }
    } catch (e) {
      AppHaptics.error();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.scoopErrorSnackbar(e.toString()))),
        );
      }
    }
  }

  int _computeNormalStreakDays(CatSummary? summary) {
    if (summary == null || summary.currentStatus != 'NORMAL') return 0;
    var streak = 0;
    for (var i = summary.dailySeries.length - 1; i >= 0; i--) {
      if (summary.dailySeries[i].visitCount > 0) {
        streak++;
      } else if (streak > 0) {
        break;
      }
    }
    return streak == 0 ? 1 : streak;
  }

  String _relativeSync(DateTime? dt, AppLocalizations l10n) {
    if (dt == null) return l10n.awaitingSync;
    final diff = DateTime.now().toUtc().difference(dt.toUtc());
    if (diff.inMinutes < 1) return l10n.justNow;
    if (diff.inMinutes < 60) return l10n.minsAgo(diff.inMinutes);
    if (diff.inHours < 48) return l10n.hoursAgo(diff.inHours);
    return l10n.daysAgo(diff.inDays);
  }

  void _showSensorDiagnosticsSheet(
    BuildContext context,
    DeviceHealth dev,
    BoxFreshness freshness,
    List<TelemetryEvent> events,
    AppLocalizations l10n,
  ) {
    final heartbeats =
        events.where((e) => e.eventType == 'heartbeat').toList();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: AppColors.sageSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.sensors_rounded,
                        color: AppColors.sageDark,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.esp32Diagnostics,
                            style: AppTheme.displayFont(fontSize: 18),
                          ),
                          Text(
                            l10n.nodeOnline(dev.id),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.sageDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        AppHaptics.light();
                        Navigator.pop(sheetCtx);
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ChunkyCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      _DiagRow(label: l10n.deviceIdLabel, value: dev.id),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.batteryLabel,
                        value: dev.batteryPct != null
                            ? '${dev.batteryPct}%'
                            : '—',
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.wifiSignalLabel,
                        value: dev.rssiDbm != null ? '${dev.rssiDbm} dBm' : '—',
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.firmwareLabel,
                        value: dev.firmwareVersion ?? '0.1.0',
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.loadCellLabel,
                        value: l10n.loadCellStatus,
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: 'SGP40 / BME680',
                        value:
                            'VOC ${freshness.vocIndex} · ${freshness.humidityPct.toStringAsFixed(1)}% RH',
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.heartbeats30d,
                        value: l10n.loggedCount(heartbeats.length),
                      ),
                      const Divider(height: 16),
                      _DiagRow(
                        label: l10n.lastSyncLabel,
                        value: _relativeSync(dev.lastSeenAt, l10n),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(controller.localeCode);
        final summary = controller.summary;
        final selectedCat = controller.cats.cast<CatItem?>().firstWhere(
              (c) => c?.id == controller.selectedCatId,
              orElse: () => null,
            );

        return AppLocalizationsScope(
          localizations: l10n,
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 14,
              toolbarHeight: 60,
              title: _CatSelectorPill(
                cats: controller.cats,
                selectedCat: selectedCat,
                avatarForCat: controller.avatarForCat,
                onSelect: controller.selectCat,
              ),
              actions: [
                if (summary != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _StreakPill(
                      status: summary.currentStatus,
                      streakDays: _computeNormalStreakDays(summary),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.only(right: 14),
                  child: _SecondaryActionPill(
                    label: l10n.vetPdf,
                    icon: Icons.picture_as_pdf_outlined,
                    onPressed: controller.selectedCatId == null
                        ? null
                        : () => _openVetPdf(context, l10n),
                  ),
                ),
              ],
            ),
            body: RefreshIndicator(
              color: AppColors.sage,
              onRefresh: () {
                AppHaptics.light();
                return controller.refresh();
              },
              child: _buildBody(context, summary, l10n),
            ),
          ),
        );
      },
    );
  }

  Widget _buildBody(
    BuildContext context,
    CatSummary? summary,
    AppLocalizations l10n,
  ) {
    if (controller.isLoading && summary == null) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.sage),
      );
    }

    if (controller.errorMessage != null && summary == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          ChunkyCard(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.serverUnreachable,
                  style: AppTheme.displayFont(fontSize: 19),
                ),
                const SizedBox(height: 8),
                Text(
                  controller.errorMessage!,
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                ChunkyButton(
                  label: l10n.tryAgain,
                  icon: Icons.refresh_rounded,
                  onPressed: () => controller.refresh(),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (summary == null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          ChunkyCard(
            padding: const EdgeInsets.all(22),
            child: Text(
              l10n.noCatsYet,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ],
      );
    }

    final recent = summary.recent3d;
    final base = summary.baseline7d;
    final streakDays = _computeNormalStreakDays(summary);
    final tailSeries = summary.dailySeries.length > 7
        ? summary.dailySeries.sublist(summary.dailySeries.length - 7)
        : summary.dailySeries;

    final peeSpark =
        tailSeries.map((d) => d.peeCount.toDouble()).toList();
    final poopSpark =
        tailSeries.map((d) => d.poopCount.toDouble()).toList();
    final durationSpark = tailSeries
        .map((d) => d.avgDurationSec)
        .whereType<double>()
        .toList();
    final outputSpark = tailSeries.map((d) => d.totalOutputG).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        _HabitatHeroStage(
          summary: summary,
          avatar: controller.avatarForCat(summary.cat.id),
        ),
        if (controller.unassignedEvents.isNotEmpty &&
            controller.cats.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...controller.unassignedEvents.take(2).map(
                (event) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _UnassignedVisitCard(
                    event: event,
                    cats: controller.cats,
                    avatarForCat: controller.avatarForCat,
                    isAssigning: controller.assigningEventId == event.eventId,
                    onAssignCat: (cat) async {
                      AppHaptics.selection();
                      try {
                        await controller.assignUnassignedEvent(
                          event.eventId,
                          cat.id,
                        );
                        AppHaptics.success();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                l10n.assignedVisitSnackbar(cat.name),
                              ),
                            ),
                          );
                        }
                      } catch (e) {
                        AppHaptics.error();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(l10n.assignErrorSnackbar('$e')),
                            ),
                          );
                        }
                      }
                    },
                  ),
                ),
              ),
        ],
        if (summary.activeAlerts.isNotEmpty) ...[
          const SizedBox(height: 14),
          ...summary.activeAlerts.map(
            (alert) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _ActiveAlertCard(
                alert: alert,
                isAcknowledging: controller.acknowledgingAlertId == alert.id,
                onAcknowledge: () async {
                  await controller.acknowledgeAlert(alert.id);
                  if (controller.errorMessage == null) {
                    AppHaptics.success();
                  } else {
                    AppHaptics.error();
                  }
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        _BodyWeightTrendPill(summary: summary),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricTile(
                  label: l10n.peePerDay,
                  icon: Icons.water_drop_rounded,
                  iconBg: AppColors.waterTealSoft,
                  iconColor: AppColors.waterTealDark,
                  accentColor: AppColors.waterTeal,
                  valueText: recent.pee != null
                      ? recent.pee!.toStringAsFixed(1)
                      : '—',
                  unit: l10n.perDay,
                  baselineText: l10n.vsAvg(
                    '${base.meanDailyPee.toStringAsFixed(1)}${l10n.perDay}',
                  ),
                  recentValue: recent.pee,
                  baselineValue: base.meanDailyPee,
                  sparkValues: peeSpark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricTile(
                  label: l10n.poopPerDay,
                  icon: Icons.pets_rounded,
                  iconBg: AppColors.amberSoft,
                  iconColor: AppColors.amberDark,
                  accentColor: AppColors.amber,
                  valueText: recent.poop != null
                      ? recent.poop!.toStringAsFixed(1)
                      : '—',
                  unit: l10n.perDay,
                  baselineText: l10n.vsAvg(
                    '${base.meanDailyPoop.toStringAsFixed(1)}${l10n.perDay}',
                  ),
                  recentValue: recent.poop,
                  baselineValue: base.meanDailyPoop,
                  sparkValues: poopSpark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _MetricTile(
                  label: l10n.avgDuration,
                  icon: Icons.hourglass_bottom_rounded,
                  iconBg: AppColors.violetSoft,
                  iconColor: AppColors.violetDark,
                  accentColor: AppColors.violet,
                  valueText: recent.durationSec != null
                      ? recent.durationSec!.round().toString()
                      : '—',
                  unit: l10n.secUnit,
                  baselineText: base.avgDurationSec != null
                      ? l10n.vsAvg(
                          '${base.avgDurationSec!.round()}${l10n.secUnit}',
                        )
                      : l10n.vsAvg('—'),
                  recentValue: recent.durationSec,
                  baselineValue: base.avgDurationSec,
                  sparkValues: durationSpark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MetricTile(
                  label: l10n.dailyOutput,
                  icon: Icons.scale_rounded,
                  iconBg: AppColors.sageSoft,
                  iconColor: AppColors.sageDark,
                  accentColor: AppColors.sage,
                  valueText: recent.outputG != null
                      ? recent.outputG!.round().toString()
                      : '—',
                  unit: l10n.gramUnit,
                  baselineText: l10n.vsAvg(
                    '${base.meanDailyOutputG.round()}${l10n.gramUnit}',
                  ),
                  recentValue: recent.outputG,
                  baselineValue: base.meanDailyOutputG,
                  sparkValues: outputSpark,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _BoxFreshnessCard(
          freshness: summary.boxFreshness,
          device: summary.device,
          isScooping: controller.isScooping,
          isScoopQuestDone: controller.completedQuestIds.contains('scoop'),
          onSensorTap: () {
            if (summary.device != null) {
              AppHaptics.light();
              _showSensorDiagnosticsSheet(
                context,
                summary.device!,
                summary.boxFreshness,
                controller.events,
                l10n,
              );
            } else {
              onOpenSettings?.call();
            }
          },
          onScoop: () => _handleScoop(context, l10n),
        ),
        const SizedBox(height: 14),
        _DailyCareQuestsCard(
          catName: summary.cat.name,
          streakDays: streakDays,
          completedIds: controller.completedQuestIds,
          onToggle: (questId) {
            if (questId == 'scoop' &&
                !controller.completedQuestIds.contains('scoop')) {
              _handleScoop(context, l10n);
            } else {
              controller.toggleQuest(questId);
            }
          },
        ),
      ],
    );
  }
}

class _SecondaryActionPill extends StatelessWidget {
  const _SecondaryActionPill({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final disabled = onPressed == null;
    return Material(
      color: disabled ? AppColors.subtle : AppColors.card,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border, width: 1),
            boxShadow: disabled
                ? null
                : const [
                    BoxShadow(
                      color: AppColors.shadow,
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: disabled ? AppColors.textTertiary : AppColors.sageDark,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color:
                      disabled ? AppColors.textTertiary : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CatSelectorPill extends StatelessWidget {
  const _CatSelectorPill({
    required this.cats,
    required this.selectedCat,
    required this.avatarForCat,
    required this.onSelect,
  });

  final List<CatItem> cats;
  final CatItem? selectedCat;
  final CatAvatarConfig Function(String?) avatarForCat;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final name = selectedCat?.name ?? 'FelineGuard';

    if (cats.isEmpty) {
      return Text(
        'FelineGuard',
        style: AppTheme.displayFont(fontSize: 20),
      );
    }

    return PopupMenuButton<String>(
      onSelected: (catId) {
        if (catId != selectedCat?.id) {
          AppHaptics.selection();
        }
        onSelect(catId);
      },
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border, width: 1),
      ),
      itemBuilder: (context) {
        return cats.map((cat) {
          return PopupMenuItem<String>(
            value: cat.id,
            child: Row(
              children: [
                CatMascot(
                  status: cat.currentStatus,
                  avatar: avatarForCat(cat.id),
                  variant: CatMascotVariant.portrait,
                  size: 26,
                  showStatusBadge: false,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    cat.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (cat.id == selectedCat?.id)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: AppColors.sage,
                  ),
              ],
            ),
          );
        }).toList();
      },
      child: Container(
        padding: const EdgeInsets.fromLTRB(5, 4, 8, 4),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border, width: 1),
          boxShadow: const [
            BoxShadow(
              color: AppColors.shadow,
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 26,
              decoration: const BoxDecoration(
                color: AppColors.subtle,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: CatMascot(
                  status: selectedCat?.currentStatus ?? 'NORMAL',
                  avatar: avatarForCat(selectedCat?.id),
                  variant: CatMascotVariant.portrait,
                  size: 22,
                  showStatusBadge: false,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 17,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _StreakPill extends StatelessWidget {
  const _StreakPill({required this.status, required this.streakDays});

  final String status;
  final int streakDays;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isNormal = status == 'NORMAL';
    final isCritical = status == 'CRITICAL';
    final bg = isNormal
        ? AppColors.apricotSoft
        : (isCritical ? AppColors.coralSoft : AppColors.amberSoft);
    final fg = isNormal
        ? AppColors.apricotDark
        : (isCritical ? AppColors.coralDark : AppColors.amberDark);
    final label = isNormal ? l10n.streakDays(streakDays) : l10n.checkBadge;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isNormal
                ? Icons.local_fire_department_rounded
                : Icons.notifications_active_rounded,
            size: 15,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: AppTheme.tabularStyle.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _HabitatHeroStage extends StatefulWidget {
  const _HabitatHeroStage({
    required this.summary,
    required this.avatar,
  });

  final CatSummary summary;
  final CatAvatarConfig avatar;

  @override
  State<_HabitatHeroStage> createState() => _HabitatHeroStageState();
}

class _HabitatHeroStageState extends State<_HabitatHeroStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _bubbleController;

  @override
  void initState() {
    super.initState();
    _bubbleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );
  }

  @override
  void dispose() {
    _bubbleController.dispose();
    super.dispose();
  }

  void _triggerPurrBubble() {
    _bubbleController.forward(from: 0);
  }

  CatMood _deriveMood(CatSummary summary) {
    if (summary.currentStatus == 'CRITICAL') return CatMood.careNeeded;
    if (summary.currentStatus == 'WARNING') return CatMood.watch;

    if (summary.boxFreshness.freshnessScore < 65 ||
        summary.boxFreshness.vocIndex >= 180) {
      return CatMood.sniffFreshness;
    }

    final recentWater = summary.recent3d.waterMl;
    final baseWater = summary.baseline7d.meanDailyWaterMl;
    if (recentWater != null &&
        recentWater > 0 &&
        baseWater > 0 &&
        ((recentWater - baseWater) / baseWater) <= -0.10) {
      return CatMood.curiousWater;
    }

    return CatMood.thriving;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final summary = widget.summary;
    final status = summary.currentStatus;
    final catName = summary.cat.name;
    final mood = _deriveMood(summary);

    final List<Color> skyColors;
    final Color hillColor;
    final Color pillBg;
    final Color pillFg;
    final String pillText;

    switch (status) {
      case 'CRITICAL':
        skyColors = const [
          Color(0xFFFBE6E4),
          Color(0xFFFDF2F0),
          AppColors.background,
        ];
        hillColor = const Color(0xFFF6D5D2);
        pillBg = AppColors.coralSoft;
        pillFg = AppColors.coralDark;
        pillText = l10n.urgentCheck;
        break;
      case 'WARNING':
        skyColors = const [
          Color(0xFFFBF0DA),
          Color(0xFFFDF6EA),
          AppColors.background,
        ];
        hillColor = const Color(0xFFF6E2BE);
        pillBg = AppColors.amberSoft;
        pillFg = AppColors.amberDark;
        pillText = l10n.keepWatch;
        break;
      default:
        skyColors = const [
          Color(0xFFE7F3EA),
          Color(0xFFF3F8F2),
          AppColors.background,
        ];
        hillColor = const Color(0xFFD9ECDD);
        pillBg = Colors.white.withValues(alpha: 0.85);
        pillFg = AppColors.sageDark;
        pillText = l10n.allGood;
    }

    final headline = l10n.heroHeadline(status, catName);
    final subtitle = l10n.heroSubtitle(status);
    final purrMessage = l10n.purrMessage(status, catName);

    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0.0, 0.58, 1.0],
          colors: skyColors,
        ),
        borderRadius: BorderRadius.circular(28),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _MeadowBackdropPainter(hillColor: hillColor),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 11,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: pillBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: pillFg,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              pillText,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w800,
                                color: pillFg,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (mood == CatMood.curiousWater)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.waterTealSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.water_drop_rounded,
                                size: 13,
                                color: AppColors.waterTealDark,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                l10n.hydrationDip,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.waterTealDark,
                                ),
                              ),
                            ],
                          ),
                        )
                      else if (mood == CatMood.sniffFreshness)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.amberSoft,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.air_rounded,
                                size: 13,
                                color: AppColors.amberDark,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                l10n.boxNeedsScoop,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.amberDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            AnimatedBuilder(
                              animation: _bubbleController,
                              builder: (context, _) {
                                final t = _bubbleController.value;
                                final visible =
                                    _bubbleController.isAnimating || t > 0;
                                double opacity = 0.0;
                                if (visible && t < 1.0) {
                                  if (t < 0.15) {
                                    opacity = t / 0.15;
                                  } else if (t > 0.78) {
                                    opacity = (1.0 - t) / 0.22;
                                  } else {
                                    opacity = 1.0;
                                  }
                                }
                                if (opacity <= 0.01) {
                                  return const SizedBox(height: 26);
                                }
                                return SizedBox(
                                  height: 26,
                                  child: Opacity(
                                    opacity: opacity.clamp(0.0, 1.0),
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 11,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          boxShadow: const [
                                            BoxShadow(
                                              color: AppColors.shadow,
                                              blurRadius: 8,
                                              offset: Offset(0, 2),
                                            ),
                                          ],
                                        ),
                                        child: Text(
                                          purrMessage,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: AppTheme.displayFont(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                            CatMascot(
                              key: const ValueKey('hero_cat_mascot'),
                              status: status,
                              mood: mood,
                              variant: CatMascotVariant.seated,
                              avatar: widget.avatar,
                              size: 112,
                              animate: true,
                              interactive: true,
                              showStatusBadge: false,
                              showOpenEyes: false,
                              onPet: _triggerPurrBubble,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              l10n.tapToPet,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      WellnessScoreRing(
                        score: summary.wellnessScore,
                        status: status,
                        size: 98,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    headline,
                    style: AppTheme.displayFont(
                      fontSize: 21,
                      height: 1.18,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: AppTheme.displayFont(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeadowBackdropPainter extends CustomPainter {
  _MeadowBackdropPainter({required this.hillColor});

  final Color hillColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(
      Offset(size.width * 0.18, size.height * 0.22),
      size.width * 0.16,
      Paint()..color = Colors.white.withValues(alpha: 0.45),
    );

    final hillPath = Path()
      ..moveTo(0, size.height * 0.68)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.54,
        size.width * 0.58,
        size.height * 0.65,
      )
      ..quadraticBezierTo(
        size.width * 0.82,
        size.height * 0.72,
        size.width,
        size.height * 0.60,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(
      hillPath,
      Paint()..color = hillColor.withValues(alpha: 0.30),
    );
  }

  @override
  bool shouldRepaint(covariant _MeadowBackdropPainter oldDelegate) =>
      oldDelegate.hillColor != hillColor;
}

class _DiagRow extends StatelessWidget {
  const _DiagRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: AppTheme.tabularStyle.copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _BodyWeightTrendPill extends StatelessWidget {
  const _BodyWeightTrendPill({required this.summary});

  final CatSummary summary;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = l10n.weightPillSummary(
      summary.latestWeightKg,
      summary.weightTrendLabel,
    );

    return ChunkyCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      borderRadius: 16,
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.apricotSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.monitor_weight_outlined,
              size: 16,
              color: AppColors.apricotDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppTheme.tabularStyle.copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const Icon(
            Icons.verified_rounded,
            size: 17,
            color: AppColors.sage,
          ),
        ],
      ),
    );
  }
}

class _BoxFreshnessCard extends StatefulWidget {
  const _BoxFreshnessCard({
    required this.freshness,
    required this.device,
    required this.isScooping,
    required this.isScoopQuestDone,
    required this.onSensorTap,
    required this.onScoop,
  });

  final BoxFreshness freshness;
  final DeviceHealth? device;
  final bool isScooping;
  final bool isScoopQuestDone;
  final VoidCallback onSensorTap;
  final Future<void> Function() onScoop;

  @override
  State<_BoxFreshnessCard> createState() => _BoxFreshnessCardState();
}

class _BoxFreshnessCardState extends State<_BoxFreshnessCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _celebrateController;

  @override
  void initState() {
    super.initState();
    _celebrateController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
  }

  @override
  void dispose() {
    _celebrateController.dispose();
    super.dispose();
  }

  Color _barColor(int score) {
    if (score >= 70) return AppColors.sage;
    if (score >= 40) return AppColors.amber;
    return AppColors.coral;
  }

  Color _badgeFg(int score) {
    if (score >= 70) return AppColors.sageDark;
    if (score >= 40) return AppColors.amberDark;
    return AppColors.coralDark;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final f = widget.freshness;
    final dev = widget.device;
    final barColor = _barColor(f.freshnessScore);
    final fgColor = _badgeFg(f.freshnessScore);
    final sensorLabel = dev != null
        ? (dev.batteryPct != null
            ? l10n.sensorOnlineBattery(dev.batteryPct!)
            : l10n.sensorOnline)
        : l10n.pairSensor;

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: barColor.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.air_rounded,
                  size: 18,
                  color: fgColor,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            l10n.litterBoxFreshness,
                            style: AppTheme.displayFont(fontSize: 16.5),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AnimatedBuilder(
                          animation: _celebrateController,
                          builder: (context, _) {
                            final showSpark =
                                _celebrateController.isAnimating ||
                                    (_celebrateController.value > 0 &&
                                        _celebrateController.value < 1);
                            if (showSpark) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.sageSoft,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  l10n.cleanSparkle,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.sageDark,
                                  ),
                                ),
                              );
                            }
                            return Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.subtle,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                'VOC ${f.vocIndex}',
                                style: AppTheme.tabularStyle.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    InkWell(
                      onTap: widget.onSensorTap,
                      borderRadius: BorderRadius.circular(999),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: dev != null
                                    ? AppColors.sage
                                    : AppColors.amber,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                sensorLabel,
                                overflow: TextOverflow.ellipsis,
                                style: AppTheme.tabularStyle.copyWith(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: dev != null
                                      ? AppColors.textSecondary
                                      : AppColors.amberDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 2),
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 14,
                              color: AppColors.textTertiary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(
                begin: 0,
                end: (f.freshnessScore / 100.0).clamp(0.0, 1.0),
              ),
              duration: const Duration(milliseconds: 500),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return LinearProgressIndicator(
                  value: value,
                  minHeight: 10,
                  backgroundColor: AppColors.subtle,
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Text(
            l10n.freshnessSummary(
              f.freshnessScore,
              f.visitsSinceScoop,
              f.humidityPct.round(),
            ),
            style: AppTheme.tabularStyle.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          ChunkyButton(
            label: widget.isScooping ? l10n.recordingScoop : l10n.iScooped,
            icon: widget.isScoopQuestDone
                ? Icons.check_circle_rounded
                : Icons.cleaning_services_rounded,
            compact: true,
            backgroundColor:
                widget.isScoopQuestDone ? AppColors.sageSoft : AppColors.sage,
            foregroundColor:
                widget.isScoopQuestDone ? AppColors.sageDark : Colors.white,
            borderColor: widget.isScoopQuestDone
                ? AppColors.sage.withValues(alpha: 0.35)
                : null,
            isLoading: widget.isScooping,
            haptic: AppHapticType.none,
            onPressed: widget.isScooping
                ? null
                : () async {
                    await widget.onScoop();
                    if (mounted) {
                      _celebrateController.forward(from: 0);
                    }
                  },
          ),
        ],
      ),
    );
  }
}

class _DailyCareQuestsCard extends StatelessWidget {
  const _DailyCareQuestsCard({
    required this.catName,
    required this.streakDays,
    required this.completedIds,
    required this.onToggle,
  });

  final String catName;
  final int streakDays;
  final Set<String> completedIds;
  final ValueChanged<String> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final quests = [
      (
        id: 'scoop',
        label: l10n.questScoop,
        icon: Icons.cleaning_services_rounded,
      ),
      (
        id: 'water',
        label: l10n.questWater,
        icon: Icons.water_drop_rounded,
      ),
      (
        id: 'mood',
        label: l10n.questMood,
        icon: Icons.favorite_rounded,
      ),
    ];

    final doneCount =
        quests.where((q) => completedIds.contains(q.id)).length;
    final allDone = doneCount == quests.length;

    return ChunkyCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.apricotSoft,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.local_fire_department_rounded,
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
                      l10n.dailyCareQuests,
                      style: AppTheme.displayFont(fontSize: 16.5),
                    ),
                    Text(
                      l10n.careStreak(catName, math.max(1, streakDays)),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: allDone ? AppColors.sageSoft : AppColors.apricotSoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  l10n.questsDoneToday(doneCount, quests.length, allDone),
                  style: AppTheme.tabularStyle.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: allDone ? AppColors.sageDark : AppColors.apricotDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: doneCount / quests.length,
              minHeight: 7,
              backgroundColor: AppColors.subtle,
              valueColor: AlwaysStoppedAnimation<Color>(
                allDone ? AppColors.sage : AppColors.apricot,
              ),
            ),
          ),
          const SizedBox(height: 10),
          ...quests.map((q) {
            final checked = completedIds.contains(q.id);
            return InkWell(
              onTap: () {
                if (q.id == 'scoop' && !checked) {
                  onToggle(q.id);
                  return;
                }
                if (!checked && doneCount + 1 == quests.length) {
                  AppHaptics.success();
                } else {
                  AppHaptics.selection();
                }
                onToggle(q.id);
              },
              borderRadius: BorderRadius.circular(12),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        color: checked ? AppColors.sage : AppColors.card,
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: checked ? AppColors.sage : AppColors.border,
                          width: 1.8,
                        ),
                      ),
                      child: checked
                          ? const Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: Colors.white,
                            )
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Icon(
                      q.icon,
                      size: 16,
                      color: checked
                          ? AppColors.sageDark
                          : AppColors.textSecondary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q.label,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          decoration: checked
                              ? TextDecoration.lineThrough
                              : TextDecoration.none,
                          color: checked
                              ? AppColors.textTertiary
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (q.id == 'scoop' && checked)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.sageSoft,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          l10n.syncedBadge,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.sageDark,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ActiveAlertCard extends StatelessWidget {
  const _ActiveAlertCard({
    required this.alert,
    required this.isAcknowledging,
    required this.onAcknowledge,
  });

  final AlertItem alert;
  final bool isAcknowledging;
  final VoidCallback onAcknowledge;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isCritical = alert.severity == 'CRITICAL';
    final bgColor = isCritical ? AppColors.coralSoft : AppColors.amberSoft;
    final accentColor = isCritical ? AppColors.coral : AppColors.amber;
    final darkColor = isCritical ? AppColors.coralDark : AppColors.amberDark;

    final timeStr =
        DateFormat('MM/dd HH:mm').format(alert.triggeredAt.toLocal());

    return ChunkyCard(
      backgroundColor: bgColor,
      borderColor: accentColor.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  alert.severity,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                timeStr,
                style: AppTheme.tabularStyle.copyWith(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: darkColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            alert.title,
            style: AppTheme.displayFont(fontSize: 17, height: 1.2),
          ),
          const SizedBox(height: 4),
          Text(
            alert.message,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              height: 1.4,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.9),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.whatToDoNow,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: darkColor,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  alert.recommendedAction,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.35,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          ChunkyButton(
            label: isAcknowledging ? l10n.saving : l10n.gotItAcknowledge,
            icon: Icons.check_circle_outline_rounded,
            backgroundColor: accentColor,
            isLoading: isAcknowledging,
            haptic: AppHapticType.medium,
            onPressed: isAcknowledging ? null : onAcknowledge,
          ),
        ],
      ),
    );
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.accentColor,
    required this.valueText,
    required this.unit,
    required this.baselineText,
    required this.recentValue,
    required this.baselineValue,
    required this.sparkValues,
  });

  final String label;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final Color accentColor;
  final String valueText;
  final String unit;
  final String baselineText;
  final double? recentValue;
  final double? baselineValue;
  final List<double> sparkValues;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String? deltaText;
    Color? deltaBg;
    Color? deltaFg;

    if (recentValue != null && baselineValue != null && baselineValue! > 0) {
      final pct = ((recentValue! - baselineValue!) / baselineValue!) * 100;
      final absPct = pct.abs();
      if (absPct < 8) {
        deltaText = l10n.onTrack;
        deltaBg = AppColors.sageSoft;
        deltaFg = AppColors.sageDark;
      } else {
        final arrow = pct > 0 ? '↑' : '↓';
        deltaText = '$arrow ${absPct.round()}%';
        if (absPct < 25) {
          deltaBg = AppColors.amberSoft;
          deltaFg = AppColors.amberDark;
        } else {
          deltaBg = AppColors.coralSoft;
          deltaFg = AppColors.coralDark;
        }
      }
    }

    return ChunkyCard(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconColor),
              ),
              if (deltaText != null) ...[
                const SizedBox(width: 6),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: deltaBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      deltaText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.tabularStyle.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: deltaFg,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: Text(
                  valueText,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.displayFont(
                    fontSize: 25,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: AppColors.textPrimary,
                    height: 1.05,
                  ).merge(AppTheme.tabularStyle),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                unit,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          MiniSparkline(
            values: sparkValues,
            baseline: baselineValue,
            color: accentColor,
            height: 26,
          ),
          const SizedBox(height: 6),
          Text(
            baselineText,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.tabularStyle.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppColors.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnassignedVisitCard extends StatelessWidget {
  const _UnassignedVisitCard({
    required this.event,
    required this.cats,
    required this.avatarForCat,
    required this.isAssigning,
    required this.onAssignCat,
  });

  final TelemetryEvent event;
  final List<CatItem> cats;
  final CatAvatarConfig Function(String?) avatarForCat;
  final bool isAssigning;
  final ValueChanged<CatItem> onAssignCat;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final timeStr = DateFormat.jm().format(event.timestamp.toLocal());
    final wasteStr = l10n.wasteTypeLabel(event.wasteType);
    final outputPart = (event.deltaWeightG ?? 0) > 0
        ? ' · ${event.deltaWeightG!.round()}${l10n.gramUnit}'
        : '';
    final confPct = event.identificationConfidence != null
        ? ' · ${l10n.matchConfidence((event.identificationConfidence! * 100).round())}'
        : '';

    return ChunkyCard(
      key: ValueKey('unassigned_visit_card_${event.eventId}'),
      backgroundColor: AppColors.apricotSoft,
      borderColor: AppColors.apricot.withValues(alpha: 0.4),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.85),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.help_outline_rounded,
                  size: 19,
                  color: AppColors.apricotDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.whoUsedLitterBox,
                      style: AppTheme.displayFont(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$timeStr · $wasteStr$outputPart$confPct',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (isAssigning)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.apricotDark,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: cats.map((cat) {
              return Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                child: InkWell(
                  key: ValueKey('assign_cat_chip_${cat.id}'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: isAssigning ? null : () => onAssignCat(cat),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(8, 6, 12, 6),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.apricot.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CatMascot(
                          status: cat.currentStatus,
                          avatar: avatarForCat(cat.id),
                          variant: CatMascotVariant.portrait,
                          size: 22,
                          showStatusBadge: false,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          cat.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
