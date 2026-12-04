import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/health_models.dart';
import '../services/app_haptics.dart';
import '../state/health_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_customizer.dart';
import '../widgets/cute_components.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.controller,
    this.onReplayOnboarding,
  });

  final HealthController controller;
  final VoidCallback? onReplayOnboarding;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _catFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  late final TextEditingController _urlCtrl;
  final _pairDeviceCtrl = TextEditingController(text: 'litter-box-001a');

  bool _showAddCatForm = false;
  bool _isSavingCat = false;
  bool _isTestingUrl = false;
  bool _isSavingUrl = false;
  bool _isPairingDevice = false;
  String? _loadingScenario;
  String? _simulatingType;

  @override
  void initState() {
    super.initState();
    _urlCtrl = TextEditingController(text: widget.controller.baseUrl);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _breedCtrl.dispose();
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    _urlCtrl.dispose();
    _pairDeviceCtrl.dispose();
    super.dispose();
  }

  Future<void> _triggerScenario(String scenario, String label) async {
    setState(() => _loadingScenario = scenario);
    try {
      final result = await widget.controller.loadDemoScenario(scenario);
      if (scenario == 'healthy') {
        AppHaptics.success();
      } else {
        AppHaptics.warning();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Loaded $label (${result.eventsLoaded} events, ${result.currentStatus})',
          ),
        ),
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load $label: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _loadingScenario = null);
      }
    }
  }

  Future<void> _simulateEvent(String eventType, String label) async {
    setState(() => _simulatingType = eventType);
    try {
      final res = await widget.controller.simulateLiveEvent(eventType);
      AppHaptics.success();
      if (!mounted) return;
      final detail = eventType == 'litter_visit'
          ? '${res.event.durationSec ?? 0}s · ${res.event.deltaWeightG?.toStringAsFixed(1) ?? '0'}g'
          : '${res.event.waterMl?.toStringAsFixed(0) ?? '0'} mL';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Simulated $label ($detail)')),
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not simulate $label: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _simulatingType = null);
      }
    }
  }

  Future<void> _simulateAmbiguousVisit(AppLocalizations l10n) async {
    setState(() => _simulatingType = 'ambiguous');
    try {
      await widget.controller.simulateAmbiguousVisit();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.ambiguousVisitCreatedSnackbar)),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not simulate ambiguous visit: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _simulatingType = null);
      }
    }
  }

  Future<void> _submitCat(AppLocalizations l10n) async {
    if (!_catFormKey.currentState!.validate()) {
      AppHaptics.warning();
      return;
    }
    setState(() => _isSavingCat = true);

    try {
      final created = await widget.controller.addCat(
        CatCreateInput(
          name: _nameCtrl.text.trim(),
          breed: _breedCtrl.text.trim(),
          ageYears: double.tryParse(_ageCtrl.text.trim()),
          baselineWeightG: double.tryParse(_weightCtrl.text.trim()),
          medicalNotes: _notesCtrl.text.trim(),
        ),
      );
      AppHaptics.success();
      _catFormKey.currentState!.reset();
      _nameCtrl.clear();
      _breedCtrl.clear();
      _ageCtrl.clear();
      _weightCtrl.clear();
      _notesCtrl.clear();
      if (!mounted) return;
      setState(() => _showAddCatForm = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.addedCatSnackbar(created.name, created.id))),
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add cat: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingCat = false);
      }
    }
  }

  Future<void> _testConnection() async {
    setState(() => _isTestingUrl = true);
    try {
      final ok = await widget.controller.testConnection(_urlCtrl.text);
      if (ok) {
        AppHaptics.success();
      } else {
        AppHaptics.warning();
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? 'Connected to ${_urlCtrl.text.trim()} (/health OK)'
                : 'Server responded unexpectedly',
          ),
        ),
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Connection failed: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isTestingUrl = false);
      }
    }
  }

  Future<void> _saveUrl() async {
    setState(() => _isSavingUrl = true);
    try {
      final saved = await widget.controller.updateBaseUrl(_urlCtrl.text);
      _urlCtrl.text = saved;
      AppHaptics.success();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backend URL saved: $saved')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingUrl = false);
      }
    }
  }

  Future<void> _openAvatarEditor(AppLocalizations l10n) async {
    final catId = widget.controller.selectedCatId;
    if (catId == null) return;
    AppHaptics.light();
    final catName = widget.controller.summary?.cat.name ?? 'Cat';
    var draft = widget.controller.avatarForCat(catId);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetCtx) {
        return AppLocalizationsScope(
          localizations: l10n,
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              l10n.customizeCat(catName),
                              style: AppTheme.displayFont(fontSize: 20),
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
                        const SizedBox(height: 8),
                        CatAvatarEditor(
                          avatar: draft,
                          onChanged: (next) =>
                              setSheetState(() => draft = next),
                        ),
                        const SizedBox(height: 16),
                        ChunkyButton(
                          label: l10n.saveAvatar,
                          icon: Icons.check_rounded,
                          haptic: AppHapticType.medium,
                          onPressed: () async {
                            await widget.controller.saveCatAvatar(catId, draft);
                            AppHaptics.success();
                            if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _pairOptionalDevice() async {
    final deviceId = _pairDeviceCtrl.text.trim();
    if (deviceId.isEmpty) {
      AppHaptics.warning();
      return;
    }
    setState(() => _isPairingDevice = true);
    try {
      await widget.controller.pairDevice(
        deviceId: deviceId,
        catId: widget.controller.selectedCatId,
      );
      AppHaptics.success();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Paired sensor $deviceId')),
      );
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not pair sensor: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPairingDevice = false);
      }
    }
  }

  Future<void> _resetUrl() async {
    setState(() => _isSavingUrl = true);
    try {
      final def = await widget.controller.resetBaseUrl();
      _urlCtrl.text = def;
      AppHaptics.success();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reset to default URL: $def')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSavingUrl = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(widget.controller.localeCode);
        final busyDemo = _loadingScenario != null || _simulatingType != null;
        final currentCatId = widget.controller.selectedCatId;
        final currentCatName = widget.controller.summary?.cat.name ?? 'Mochi';
        final dev = widget.controller.summary?.device;
        final heartbeats = widget.controller.events
            .where((e) => e.eventType == 'heartbeat')
            .toList()
            .reversed
            .take(10)
            .toList();

        return AppLocalizationsScope(
          localizations: l10n,
          child: Scaffold(
            appBar: AppBar(
              titleSpacing: 16,
              title: Text(
                l10n.navSettings,
                style: AppTheme.displayFont(fontSize: 21),
              ),
            ),
            body: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                // 1. My Cats & Avatars
                ChunkyCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Text(
                              l10n.myCatsAndAvatars,
                              style: AppTheme.displayFont(fontSize: 17),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              AppHaptics.selection();
                              setState(
                                () => _showAddCatForm = !_showAddCatForm,
                              );
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.sageDark,
                            ),
                            icon: Icon(
                              _showAddCatForm
                                  ? Icons.expand_less_rounded
                                  : Icons.add_rounded,
                              size: 18,
                            ),
                            label: Text(
                              _showAddCatForm ? l10n.hideForm : l10n.addCat,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            width: 66,
                            height: 66,
                            decoration: BoxDecoration(
                              color: AppColors.sageSoft.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: Center(
                              child: CatMascot(
                                status:
                                    widget.controller.summary?.currentStatus ??
                                        'NORMAL',
                                avatar:
                                    widget.controller.avatarForCat(currentCatId),
                                variant: CatMascotVariant.seated,
                                size: 62,
                                showStatusBadge: false,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  l10n.catProfileTitle(currentCatName),
                                  style: AppTheme.displayFont(fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  l10n.catProfileSubtitle,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: ChunkyButton(
                              label: l10n.editAvatar,
                              icon: Icons.palette_outlined,
                              compact: true,
                              backgroundColor: AppColors.sage,
                              onPressed: currentCatId == null
                                  ? null
                                  : () => _openAvatarEditor(l10n),
                            ),
                          ),
                          if (widget.onReplayOnboarding != null) ...[
                            const SizedBox(width: 10),
                            Expanded(
                              child: ChunkyButton(
                                label: l10n.replaySetup,
                                icon: Icons.restart_alt_rounded,
                                compact: true,
                                backgroundColor: AppColors.card,
                                borderColor: AppColors.border,
                                foregroundColor: AppColors.textPrimary,
                                onPressed: widget.onReplayOnboarding,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (_showAddCatForm) ...[
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 12),
                        Form(
                          key: _catFormKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                l10n.addCatProfile,
                                style: AppTheme.displayFont(fontSize: 15.5),
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _nameCtrl,
                                decoration: InputDecoration(
                                  labelText: l10n.catNameRequired,
                                  hintText: 'e.g. Yuzu',
                                ),
                                validator: (v) {
                                  if (v == null || v.trim().isEmpty) {
                                    return l10n.enterCatNameError;
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _breedCtrl,
                                      decoration: InputDecoration(
                                        labelText: l10n.breedLabel,
                                        hintText: 'Shorthair',
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: TextFormField(
                                      controller: _ageCtrl,
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: InputDecoration(
                                        labelText: l10n.ageYrsLabel,
                                        hintText: '5.5',
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _weightCtrl,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                  labelText: l10n.baselineWeightGLabel,
                                  hintText: '4600',
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextFormField(
                                controller: _notesCtrl,
                                maxLines: 2,
                                decoration: InputDecoration(
                                  labelText: l10n.medicalNotesLabel,
                                ),
                              ),
                              const SizedBox(height: 14),
                              ChunkyButton(
                                label: _isSavingCat
                                    ? l10n.saving
                                    : l10n.saveCatProfile,
                                icon: Icons.add_circle_outline_rounded,
                                isLoading: _isSavingCat,
                                haptic: AppHapticType.medium,
                                onPressed:
                                    _isSavingCat ? null : () => _submitCat(l10n),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 2. Notifications
                ChunkyCard(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.notificationsTitle,
                        style: AppTheme.displayFont(fontSize: 17),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        l10n.notificationsSubtitle,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.sage,
                        title: Text(
                          l10n.healthDangerAlerts,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          l10n.healthDangerAlertsSub,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        value: widget.controller.healthAlertsEnabled,
                        onChanged: (enabled) {
                          AppHaptics.selection();
                          widget.controller.setHealthAlertsEnabled(enabled);
                        },
                      ),
                      const Divider(),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.sage,
                        title: Text(
                          l10n.petActivityUpdates,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          l10n.petActivityUpdatesSub(currentCatName),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        value: widget.controller.petActivityEnabled,
                        onChanged: (enabled) {
                          AppHaptics.selection();
                          widget.controller.setPetActivityEnabled(enabled);
                        },
                      ),
                      const Divider(),
                      SwitchListTile.adaptive(
                        key: const ValueKey('haptics_toggle'),
                        contentPadding: EdgeInsets.zero,
                        activeTrackColor: AppColors.sage,
                        title: Text(
                          l10n.hapticFeedbackTitle,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          l10n.hapticFeedbackSub,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        value: widget.controller.hapticsEnabled,
                        onChanged: (enabled) async {
                          await widget.controller.setHapticsEnabled(enabled);
                          if (enabled) {
                            AppHaptics.selection();
                          }
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 3. Language selector (consumer-facing, live-switching)
                ChunkyCard(
                  key: const ValueKey('language_settings_card'),
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.apricotSoft,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.translate_rounded,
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
                                  l10n.languageTitle,
                                  style: AppTheme.displayFont(fontSize: 17),
                                ),
                                Text(
                                  l10n.languageSubtitle,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: AppLocalizations.supportedCodes.map((code) {
                          final selected =
                              widget.controller.localeCode == code;
                          final nativeName =
                              AppLocalizations.nativeLanguageName(code);
                          return GestureDetector(
                            key: ValueKey('lang_option_$code'),
                            onTap: () {
                              if (selected) return;
                              AppHaptics.selection();
                              widget.controller.setLocaleCode(code);
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 140),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.sageSoft
                                    : AppColors.background,
                                borderRadius: BorderRadius.circular(13),
                                border: Border.all(
                                  color: selected
                                      ? AppColors.sage
                                      : AppColors.border,
                                  width: selected ? 1.6 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (selected) ...[
                                    const Icon(
                                      Icons.check_circle_rounded,
                                      size: 15,
                                      color: AppColors.sageDark,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    nativeName,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: selected
                                          ? AppColors.sageDark
                                          : AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 4. Smart Litter Box
                ChunkyCard(
                  padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: dev != null
                                        ? AppColors.sageSoft
                                        : AppColors.subtle,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    Icons.home_outlined,
                                    size: 18,
                                    color: dev != null
                                        ? AppColors.sageDark
                                        : AppColors.textSecondary,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Flexible(
                                  child: Text(
                                    l10n.smartLitterBox,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTheme.displayFont(fontSize: 17),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: dev != null
                                  ? AppColors.sageSoft
                                  : AppColors.subtle,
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
                                    color: dev != null
                                        ? AppColors.sage
                                        : AppColors.textTertiary,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  dev != null
                                      ? l10n.onlineBadge
                                      : l10n.notPairedBadge,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: dev != null
                                        ? AppColors.sageDark
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        dev != null
                            ? l10n.sensorConnectedSub(currentCatName)
                            : l10n.sensorUnpairedSub(currentCatName),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Theme(
                        data: Theme.of(context).copyWith(
                          dividerColor: Colors.transparent,
                        ),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: const EdgeInsets.only(bottom: 10),
                          onExpansionChanged: (_) => AppHaptics.selection(),
                          title: Text(
                            l10n.deviceDetails,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            dev != null
                                ? l10n.deviceDetailsPairedSub(dev.id)
                                : l10n.deviceDetailsUnpairedSub,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textTertiary,
                            ),
                          ),
                          children: [
                            const Divider(),
                            const SizedBox(height: 10),
                            if (dev != null) ...[
                              _DeviceSpecRow(
                                label: l10n.controllerLabel,
                                value: 'ESP32',
                              ),
                              const SizedBox(height: 6),
                              _DeviceSpecRow(
                                label: l10n.sensorsLabel,
                                value: 'HX711 load cell + SGP40/BME680',
                              ),
                              const SizedBox(height: 6),
                              _DeviceSpecRow(
                                label: l10n.deviceIdLabel,
                                value: dev.id,
                              ),
                              const SizedBox(height: 6),
                              _DeviceSpecRow(
                                label: l10n.batteryWifiLabel,
                                value:
                                    '${dev.batteryPct != null ? '${dev.batteryPct}%' : '—'} · ${dev.rssiDbm != null ? '${dev.rssiDbm} dBm' : '—'}',
                              ),
                              const SizedBox(height: 6),
                              _DeviceSpecRow(
                                label: l10n.firmwareLabel,
                                value: dev.firmwareVersion ?? '0.1.0',
                              ),
                              const SizedBox(height: 12),
                            ],
                            TextField(
                              controller: _pairDeviceCtrl,
                              decoration: InputDecoration(
                                labelText: l10n.deviceIdLabel,
                                hintText: 'litter-box-001a',
                              ),
                            ),
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: ChunkyButton(
                                label: _isPairingDevice
                                    ? l10n.pairing
                                    : l10n.pairSensorBtn,
                                icon: Icons.sensors_rounded,
                                compact: true,
                                fullWidth: false,
                                backgroundColor: AppColors.card,
                                borderColor: AppColors.border,
                                foregroundColor: AppColors.textPrimary,
                                isLoading: _isPairingDevice,
                                onPressed: _isPairingDevice
                                    ? null
                                    : _pairOptionalDevice,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // 5. Collapsible Pitch & Developer Tools
                ChunkyCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      tilePadding: const EdgeInsets.symmetric(horizontal: 4),
                      childrenPadding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                      onExpansionChanged: (_) => AppHaptics.selection(),
                      leading: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppColors.subtle,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.developer_mode_rounded,
                          size: 18,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      title: Text(
                        l10n.pitchDevTools,
                        style: AppTheme.displayFont(fontSize: 16),
                      ),
                      subtitle: Text(
                        l10n.pitchDevToolsSub,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      children: [
                        const Divider(),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.livePitchDemoMode,
                            style: AppTheme.displayFont(fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.livePitchDemoSub,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        ChunkyButton(
                          label: l10n.healthyBaseline,
                          subtitle: l10n.healthyBaselineSub,
                          icon: Icons.favorite_rounded,
                          backgroundColor: AppColors.sage,
                          isLoading: _loadingScenario == 'healthy',
                          onPressed: busyDemo
                              ? null
                              : () => _triggerScenario(
                                  'healthy', l10n.healthyBaseline),
                        ),
                        const SizedBox(height: 10),
                        ChunkyButton(
                          label: l10n.flutdRisk,
                          subtitle: l10n.flutdRiskSub,
                          icon: Icons.warning_amber_rounded,
                          backgroundColor: AppColors.coral,
                          isLoading: _loadingScenario == 'flutd',
                          onPressed: busyDemo
                              ? null
                              : () => _triggerScenario('flutd', l10n.flutdRisk),
                        ),
                        const SizedBox(height: 10),
                        ChunkyButton(
                          label: l10n.ckdTrend,
                          subtitle: l10n.ckdTrendSub,
                          icon: Icons.trending_up_rounded,
                          backgroundColor: AppColors.amber,
                          isLoading: _loadingScenario == 'ckd',
                          onPressed: busyDemo
                              ? null
                              : () => _triggerScenario('ckd', l10n.ckdTrend),
                        ),
                        const SizedBox(height: 14),
                        const Divider(),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.liveSensorTriggers,
                            style: AppTheme.displayFont(fontSize: 15),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: ChunkyButton(
                                label: l10n.simulateLitterVisit,
                                icon: Icons.pets_rounded,
                                compact: true,
                                backgroundColor: AppColors.sage,
                                isLoading: _simulatingType == 'litter_visit',
                                onPressed: busyDemo
                                    ? null
                                    : () => _simulateEvent(
                                        'litter_visit', l10n.litterVisitLabel),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ChunkyButton(
                                label: l10n.simulateWaterDrink,
                                icon: Icons.water_drop_rounded,
                                compact: true,
                                backgroundColor: AppColors.waterTeal,
                                isLoading: _simulatingType == 'water_intake',
                                onPressed: busyDemo
                                    ? null
                                    : () => _simulateEvent(
                                        'water_intake', l10n.waterIntakeLabel),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ChunkyButton(
                          key: const ValueKey('simulate_ambiguous_visit_btn'),
                          label: l10n.simulateAmbiguousVisit,
                          subtitle: l10n.simulateAmbiguousVisitSub,
                          icon: Icons.group_rounded,
                          backgroundColor: AppColors.apricot,
                          isLoading: _simulatingType == 'ambiguous',
                          onPressed: busyDemo
                              ? null
                              : () => _simulateAmbiguousVisit(l10n),
                        ),
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.sensorHeartbeatLogs,
                            style: AppTheme.displayFont(fontSize: 15),
                          ),
                        ),
                        const SizedBox(height: 6),
                        if (heartbeats.isEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              l10n.noHeartbeatsYet,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.subtle,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Column(
                              children: [
                                for (var i = 0; i < heartbeats.length; i++) ...[
                                  if (i > 0) const Divider(height: 12),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${heartbeats[i].deviceId} · online',
                                        style: const TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      Text(
                                        DateFormat('MM/dd HH:mm').format(
                                          heartbeats[i].timestamp.toLocal(),
                                        ),
                                        style: AppTheme.tabularStyle.copyWith(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        const SizedBox(height: 16),
                        const Divider(),
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.serverConnection,
                            style: AppTheme.displayFont(fontSize: 16),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.serverConnectionHint,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: _urlCtrl,
                          keyboardType: TextInputType.url,
                          autocorrect: false,
                          decoration: InputDecoration(
                            labelText: l10n.backendBaseUrl,
                            hintText: 'http://127.0.0.1:8000',
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            ChunkyButton(
                              label: _isTestingUrl
                                  ? l10n.testing
                                  : l10n.testConnection,
                              compact: true,
                              fullWidth: false,
                              backgroundColor: AppColors.card,
                              borderColor: AppColors.border,
                              foregroundColor: AppColors.textPrimary,
                              isLoading: _isTestingUrl,
                              onPressed: _isTestingUrl ? null : _testConnection,
                            ),
                            ChunkyButton(
                              label: _isSavingUrl ? l10n.saving : l10n.saveUrl,
                              compact: true,
                              fullWidth: false,
                              backgroundColor: AppColors.sage,
                              isLoading: _isSavingUrl,
                              onPressed: _isSavingUrl ? null : _saveUrl,
                            ),
                            TextButton(
                              onPressed: _isSavingUrl ? null : _resetUrl,
                              child: Text(
                                l10n.resetDefault,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DeviceSpecRow extends StatelessWidget {
  const _DeviceSpecRow({required this.label, required this.value});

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
            fontSize: 12.5,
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
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
