import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';
import '../services/app_haptics.dart';
import '../theme/app_theme.dart';
import 'cute_components.dart';

class CatAvatarPreviewStage extends StatelessWidget {
  const CatAvatarPreviewStage({
    super.key,
    required this.avatar,
    required this.onRandomize,
    this.mascotSize = 104,
    this.compact = false,
  });

  final CatAvatarConfig avatar;
  final VoidCallback onRandomize;
  final double mascotSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        vertical: compact ? 10 : 14,
        horizontal: 14,
      ),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFE9F4EC),
            Color(0xFFFAF6EE),
            Color(0xFFFDF2E7),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border, width: 1),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                l10n.avatarPreview,
                style: AppTheme.displayFont(fontSize: 15),
              ),
              InkWell(
                onTap: () {
                  AppHaptics.selection();
                  onRandomize();
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border, width: 1),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.shadow,
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.casino_rounded,
                        size: 16,
                        color: AppColors.apricotDark,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        l10n.randomize,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 2 : 6),
          CatMascot(
            status: 'NORMAL',
            avatar: avatar,
            variant: CatMascotVariant.seated,
            size: mascotSize,
            animate: true,
            showStatusBadge: false,
            showOpenEyes: true,
          ),
        ],
      ),
    );
  }
}

class CatAvatarEditor extends StatelessWidget {
  const CatAvatarEditor({
    super.key,
    required this.avatar,
    required this.onChanged,
    this.showPreview = true,
  });

  final CatAvatarConfig avatar;
  final ValueChanged<CatAvatarConfig> onChanged;
  final bool showPreview;

  static IconData _patternIcon(CatPattern pattern) => switch (pattern) {
        CatPattern.tabby => Icons.waves_rounded,
        CatPattern.solid => Icons.circle_rounded,
        CatPattern.bicolor => Icons.contrast_rounded,
        CatPattern.spotted => Icons.grain_rounded,
      };

  static IconData _accessoryIcon(CatAccessory accessory) => switch (accessory) {
        CatAccessory.none => Icons.block_rounded,
        CatAccessory.bellCollar => Icons.notifications_active_rounded,
        CatAccessory.bowTie => Icons.celebration_rounded,
        CatAccessory.crown => Icons.workspace_premium_rounded,
        CatAccessory.bandana => Icons.style_rounded,
      };

  static Color _accessoryAccent(CatAccessory accessory) => switch (accessory) {
        CatAccessory.none => AppColors.textSecondary,
        CatAccessory.bellCollar => AppColors.coral,
        CatAccessory.bowTie => const Color(0xFFDD7B8F),
        CatAccessory.crown => AppColors.amberDark,
        CatAccessory.bandana => AppColors.waterTeal,
      };

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showPreview) ...[
          CatAvatarPreviewStage(
            avatar: avatar,
            onRandomize: () => onChanged(CatAvatarConfig.random()),
            mascotSize: 110,
          ),
          const SizedBox(height: 14),
        ],
        _SectionLabel(l10n.coatColor),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: CatCoat.values.map((coat) {
            final selected = avatar.coat == coat;
            return _ColorSwatchTile(
              label: l10n.coatLabel(coat),
              swatchColor: coat.primaryColor,
              accentStripe: coat.stripeColor,
              selected: selected,
              onTap: () {
                AppHaptics.selection();
                onChanged(avatar.copyWith(coat: coat));
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _SectionLabel(l10n.patternLabel),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: CatPattern.values.map((pattern) {
            final selected = avatar.pattern == pattern;
            return _IconTile(
              label: l10n.patternName(pattern),
              icon: _patternIcon(pattern),
              accentColor: AppColors.sageDark,
              selected: selected,
              onTap: () {
                AppHaptics.selection();
                onChanged(avatar.copyWith(pattern: pattern));
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _SectionLabel(l10n.eyeColor),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: CatEyeColor.values.map((eye) {
            final selected = avatar.eyeColor == eye;
            return _EyeSwatchTile(
              label: l10n.eyeColorName(eye),
              irisColor: eye.color,
              selected: selected,
              onTap: () {
                AppHaptics.selection();
                onChanged(avatar.copyWith(eyeColor: eye));
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        _SectionLabel(l10n.accessoryLabel),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: CatAccessory.values.map((acc) {
            final selected = avatar.accessory == acc;
            return _IconTile(
              label: l10n.accessoryName(acc),
              icon: _accessoryIcon(acc),
              accentColor: _accessoryAccent(acc),
              selected: selected,
              onTap: () {
                AppHaptics.selection();
                onChanged(avatar.copyWith(accessory: acc));
              },
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textSecondary,
      ),
    );
  }
}

class _ColorSwatchTile extends StatelessWidget {
  const _ColorSwatchTile({
    required this.label,
    required this.swatchColor,
    required this.accentStripe,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color swatchColor;
  final Color accentStripe;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 78,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.sageSoft : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.sage : AppColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [swatchColor, accentStripe],
                      stops: const [0.65, 1.0],
                    ),
                    shape: BoxShape.circle,
                    border:
                        Border.all(color: AppColors.catOutline, width: 1.4),
                  ),
                ),
                if (selected)
                  Positioned(
                    right: -4,
                    bottom: -2,
                    child: Container(
                      width: 15,
                      height: 15,
                      decoration: const BoxDecoration(
                        color: AppColors.sage,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.sageDark : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EyeSwatchTile extends StatelessWidget {
  const _EyeSwatchTile({
    required this.label,
    required this.irisColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color irisColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 74,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.sageSoft : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.sage : AppColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: irisColor,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.catOutline, width: 1.4),
              ),
              child: Center(
                child: Stack(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: const BoxDecoration(
                        color: Color(0xFF231D1A),
                        shape: BoxShape.circle,
                      ),
                    ),
                    Positioned(
                      left: 1,
                      top: 1,
                      child: Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.sageDark : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconTile extends StatelessWidget {
  const _IconTile({
    required this.label,
    required this.icon,
    required this.accentColor,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.sageSoft : AppColors.card,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.sage : AppColors.border,
            width: selected ? 1.6 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppColors.sageDark : accentColor,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: selected ? AppColors.sageDark : AppColors.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
