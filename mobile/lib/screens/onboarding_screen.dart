import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';
import '../models/health_models.dart';
import '../services/app_haptics.dart';
import '../state/health_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/avatar_customizer.dart';
import '../widgets/cute_components.dart';

class _StagedCatDraft {
  const _StagedCatDraft({
    required this.name,
    required this.avatar,
    this.breed,
    this.ageYears,
    this.weightKg,
    this.notes = const {},
  });

  final String name;
  final CatAvatarConfig avatar;
  final String? breed;
  final double? ageYears;
  final double? weightKg;
  final Set<String> notes;
}

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.controller,
    required this.onComplete,
  });

  final HealthController controller;
  final VoidCallback onComplete;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  int _step = 0; // 0 = Cat & Avatar, 1 = All Set

  // Step 1 state
  final _catFormKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _ageCtrl = TextEditingController();
  final _weightCtrl = TextEditingController();
  final _breedCtrl = TextEditingController();
  CatAvatarConfig _currentAvatar = CatAvatarConfig.defaultMochi;
  final Set<String> _selectedNotes = {};
  final List<_StagedCatDraft> _stagedCats = [];
  bool _isSavingCats = false;

  // Step 2 state
  String _registeredPrimaryName = 'Mochi';
  CatAvatarConfig _registeredPrimaryAvatar = CatAvatarConfig.defaultMochi;
  List<({String name, CatAvatarConfig avatar})> _registeredSummaryCats = [];

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ageCtrl.dispose();
    _weightCtrl.dispose();
    _breedCtrl.dispose();
    super.dispose();
  }

  Future<void> _skipToDemo() async {
    AppHaptics.light();
    await widget.controller.completeOnboarding();
    widget.onComplete();
  }

  _StagedCatDraft? _buildDraftFromForm({required bool validate}) {
    final rawName = _nameCtrl.text.trim();
    if (validate && !_catFormKey.currentState!.validate()) {
      return null;
    }
    if (rawName.isEmpty) return null;

    return _StagedCatDraft(
      name: rawName,
      avatar: _currentAvatar,
      breed: _breedCtrl.text.trim().isEmpty ? null : _breedCtrl.text.trim(),
      ageYears: double.tryParse(_ageCtrl.text.trim()),
      weightKg: double.tryParse(_weightCtrl.text.trim()),
      notes: Set<String>.from(_selectedNotes),
    );
  }

  void _resetCatForm() {
    _catFormKey.currentState?.reset();
    _nameCtrl.clear();
    _ageCtrl.clear();
    _weightCtrl.clear();
    _breedCtrl.clear();
    _selectedNotes.clear();
    _currentAvatar = CatAvatarConfig.random();
  }

  void _addAnotherCat() {
    final draft = _buildDraftFromForm(validate: true);
    if (draft == null) {
      AppHaptics.warning();
      return;
    }
    AppHaptics.light();
    setState(() {
      _stagedCats.add(draft);
      _resetCatForm();
    });
  }

  Future<void> _saveCatsAndContinue() async {
    final drafts = List<_StagedCatDraft>.from(_stagedCats);
    final currentDraft = _buildDraftFromForm(validate: drafts.isEmpty);
    if (drafts.isEmpty && currentDraft == null) {
      AppHaptics.warning();
      return;
    }
    if (currentDraft != null) {
      drafts.add(currentDraft);
    }

    setState(() => _isSavingCats = true);
    try {
      final existingCats = widget.controller.cats;
      final savedIds = <String>[];
      final summaryList = <({String name, CatAvatarConfig avatar})>[];

      for (final draft in drafts) {
        final match = existingCats.cast<CatItem?>().firstWhere(
              (c) =>
                  c != null &&
                  c.name.trim().toLowerCase() == draft.name.toLowerCase(),
              orElse: () => null,
            );

        String catId;
        String finalName;
        if (match != null) {
          catId = match.id;
          finalName = match.name;
        } else {
          final created = await widget.controller.addCat(
            CatCreateInput(
              name: draft.name,
              breed: draft.breed,
              ageYears: draft.ageYears,
              baselineWeightG:
                  draft.weightKg != null ? draft.weightKg! * 1000.0 : null,
              medicalNotes:
                  draft.notes.isEmpty ? null : draft.notes.join(' · '),
            ),
          );
          catId = created.id;
          finalName = created.name;
        }

        await widget.controller.saveCatAvatar(catId, draft.avatar);
        savedIds.add(catId);
        summaryList.add((name: finalName, avatar: draft.avatar));
      }

      await widget.controller.selectCat(savedIds.first);

      AppHaptics.success();
      if (!mounted) return;
      setState(() {
        _registeredPrimaryName = summaryList.first.name;
        _registeredPrimaryAvatar = summaryList.first.avatar;
        _registeredSummaryCats = summaryList;
        _isSavingCats = false;
        _step = 1;
      });
    } catch (e) {
      AppHaptics.error();
      if (!mounted) return;
      setState(() => _isSavingCats = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save cat profile: $e')),
      );
    }
  }

  Future<void> _finishOnboarding() async {
    await widget.controller.completeOnboarding();
    await widget.controller.refresh(notifyNew: false);
    AppHaptics.success();
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final l10n = AppLocalizations.forCode(widget.controller.localeCode);
        return AppLocalizationsScope(
          localizations: l10n,
          child: Scaffold(
            body: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 14, 6),
                    child: Row(
                      children: [
                        if (_step > 0)
                          IconButton(
                            onPressed: () {
                              AppHaptics.light();
                              setState(() => _step--);
                            },
                            icon: const Icon(Icons.arrow_back_rounded),
                            color: AppColors.textSecondary,
                            tooltip: l10n.backTooltip,
                          )
                        else
                          const SizedBox(width: 12),
                        Expanded(
                          child: _SegmentedProgressBar(
                            currentStep: _step,
                            totalSteps: 2,
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _skipToDemo,
                          child: Text(
                            l10n.skipToDemo,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_step == 0) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            l10n.onboardingTitle,
                            style: AppTheme.displayFont(
                              fontSize: 21,
                              height: 1.12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l10n.onboardingSubtitle,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          if (_stagedCats.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              height: 44,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                itemCount: _stagedCats.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: 8),
                                itemBuilder: (context, idx) {
                                  final draft = _stagedCats[idx];
                                  return Container(
                                    padding:
                                        const EdgeInsets.fromLTRB(8, 4, 8, 4),
                                    decoration: BoxDecoration(
                                      color: AppColors.sageSoft,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: AppColors.sage,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        CatMascot(
                                          status: 'NORMAL',
                                          avatar: draft.avatar,
                                          variant: CatMascotVariant.portrait,
                                          size: 28,
                                          showStatusBadge: false,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          draft.name,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.sageDark,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () {
                                            AppHaptics.light();
                                            setState(
                                              () => _stagedCats.removeAt(idx),
                                            );
                                          },
                                          child: const Icon(
                                            Icons.close_rounded,
                                            size: 16,
                                            color: AppColors.sageDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          CatAvatarPreviewStage(
                            avatar: _currentAvatar,
                            compact: true,
                            mascotSize: 88,
                            onRandomize: () => setState(
                              () => _currentAvatar = CatAvatarConfig.random(),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
                        child: _buildStep1ScrollableOptions(l10n),
                      ),
                    ),
                  ] else
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                        child: _buildStep2AllSet(l10n),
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

  Widget _buildStep1ScrollableOptions(AppLocalizations l10n) {
    final quickNotes = l10n.quickNotesList;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChunkyCard(
          padding: const EdgeInsets.all(16),
          child: CatAvatarEditor(
            avatar: _currentAvatar,
            showPreview: false,
            onChanged: (next) => setState(() => _currentAvatar = next),
          ),
        ),
        const SizedBox(height: 14),
        ChunkyCard(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _catFormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.catNameRequired,
                    hintText: l10n.catNameHint,
                  ),
                  validator: (v) {
                    if (_stagedCats.isEmpty &&
                        (v == null || v.trim().isEmpty)) {
                      return l10n.enterYourCatNameError;
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ageCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: l10n.ageYrsLabel,
                          hintText: '4.0',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _weightCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: InputDecoration(
                          labelText: l10n.weightKgLabel,
                          hintText: '4.35',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _breedCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.breedOptionalLabel,
                    hintText: 'Domestic Shorthair',
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.quickNotesLabel,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: quickNotes.map((note) {
                    final active = _selectedNotes.contains(note);
                    return GestureDetector(
                      onTap: () {
                        AppHaptics.selection();
                        setState(() {
                          if (active) {
                            _selectedNotes.remove(note);
                          } else {
                            _selectedNotes.add(note);
                          }
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color:
                              active ? AppColors.apricotSoft : AppColors.card,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: active
                                ? AppColors.apricot
                                : AppColors.border,
                            width: active ? 1.5 : 1,
                          ),
                        ),
                        child: Text(
                          note,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: active
                                ? AppColors.apricotDark
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        ChunkyButton(
          label: l10n.addAnotherCat,
          compact: true,
          backgroundColor: AppColors.card,
          borderColor: AppColors.border,
          foregroundColor: AppColors.textPrimary,
          onPressed: _isSavingCats ? null : _addAnotherCat,
        ),
        const SizedBox(height: 10),
        ChunkyButton(
          label: _isSavingCats ? l10n.saving : l10n.continueBtn,
          icon: Icons.arrow_forward_rounded,
          isLoading: _isSavingCats,
          haptic: AppHapticType.medium,
          onPressed: _isSavingCats ? null : _saveCatsAndContinue,
        ),
      ],
    );
  }

  Widget _buildStep2AllSet(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Center(
          child: CatMascot(
            status: 'NORMAL',
            avatar: _registeredPrimaryAvatar,
            variant: CatMascotVariant.seated,
            size: 120,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          l10n.allSetTitle,
          textAlign: TextAlign.center,
          style: AppTheme.displayFont(fontSize: 26),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.allSetSubtitle(_registeredPrimaryName),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 18),
        ChunkyCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.registeredCats,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _registeredSummaryCats.map((item) {
                  return Container(
                    padding: const EdgeInsets.fromLTRB(8, 5, 12, 5),
                    decoration: BoxDecoration(
                      color: AppColors.subtle,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CatMascot(
                          status: 'NORMAL',
                          avatar: item.avatar,
                          variant: CatMascotVariant.portrait,
                          size: 28,
                          showStatusBadge: false,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        ChunkyCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(
            children: [
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                activeTrackColor: AppColors.sage,
                title: Text(
                  l10n.healthAlertsShort,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  l10n.healthAlertsShortSub,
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
                  l10n.dailyActivityShort,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                subtitle: Text(
                  l10n.dailyActivityShortSub,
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
            ],
          ),
        ),
        const SizedBox(height: 20),
        ChunkyButton(
          label: l10n.startMonitoring,
          icon: Icons.rocket_launch_rounded,
          haptic: AppHapticType.medium,
          onPressed: _finishOnboarding,
        ),
      ],
    );
  }
}

class _SegmentedProgressBar extends StatelessWidget {
  const _SegmentedProgressBar({
    required this.currentStep,
    required this.totalSteps,
  });

  final int currentStep;
  final int totalSteps;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(totalSteps, (idx) {
        final filled = idx <= currentStep;
        return Expanded(
          child: Container(
            height: 10,
            margin: EdgeInsets.only(right: idx < totalSteps - 1 ? 6 : 0),
            decoration: BoxDecoration(
              color: filled ? AppColors.sage : AppColors.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        );
      }),
    );
  }
}
