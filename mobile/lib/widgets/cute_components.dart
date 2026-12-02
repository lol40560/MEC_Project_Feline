import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/cat_avatar.dart';
import '../services/app_haptics.dart';
import '../theme/app_theme.dart';

enum CatMood {
  thriving,
  curiousWater,
  sniffFreshness,
  watch,
  careNeeded,
}

enum CatMascotVariant {
  seated,
  portrait,
}

class ChunkyCard extends StatelessWidget {
  const ChunkyCard({
    super.key,
    required this.child,
    this.backgroundColor = AppColors.card,
    this.borderColor = AppColors.border,
    this.lipColor,
    this.padding = const EdgeInsets.all(18),
    this.borderRadius = 22,
    this.showBorder = true,
    this.showShadow = true,
  });

  final Widget child;
  final Color backgroundColor;
  final Color borderColor;
  final Color? lipColor;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final bool showBorder;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(borderRadius),
        border: showBorder ? Border.all(color: borderColor, width: 1) : null,
        boxShadow: showShadow
            ? const [
                BoxShadow(
                  color: AppColors.shadow,
                  blurRadius: 18,
                  offset: Offset(0, 6),
                ),
                BoxShadow(
                  color: Color(0x083D3126),
                  blurRadius: 4,
                  offset: Offset(0, 1),
                ),
              ]
            : null,
      ),
      padding: padding,
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}

class ChunkyButton extends StatefulWidget {
  const ChunkyButton({
    super.key,
    required this.label,
    this.subtitle,
    this.icon,
    this.onPressed,
    this.backgroundColor = AppColors.sage,
    this.lipColor,
    this.foregroundColor = Colors.white,
    this.borderColor,
    this.isLoading = false,
    this.compact = false,
    this.fullWidth = true,
    this.haptic = AppHapticType.light,
  });

  final String label;
  final String? subtitle;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color backgroundColor;
  final Color? lipColor;
  final Color foregroundColor;
  final Color? borderColor;
  final bool isLoading;
  final bool compact;
  final bool fullWidth;
  final AppHapticType haptic;

  @override
  State<ChunkyButton> createState() => _ChunkyButtonState();
}

class _ChunkyButtonState extends State<ChunkyButton> {
  bool _pressed = false;

  bool get _disabled => widget.onPressed == null || widget.isLoading;

  void _setPressed(bool value) {
    if (_disabled || _pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveBg =
        _disabled ? AppColors.subtle : widget.backgroundColor;
    final effectiveFg =
        _disabled ? AppColors.textTertiary : widget.foregroundColor;
    final hasBorder = widget.borderColor != null;
    final pad = widget.compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
        : const EdgeInsets.symmetric(horizontal: 18, vertical: 14);

    return Semantics(
      button: true,
      enabled: !_disabled,
      label: widget.label,
      child: GestureDetector(
        onTapDown: (_) => _setPressed(true),
        onTapUp: (_) => _setPressed(false),
        onTapCancel: () => _setPressed(false),
        onTap: _disabled
            ? null
            : () {
                AppHaptics.trigger(widget.haptic);
                widget.onPressed?.call();
              },
        child: AnimatedScale(
          scale: _pressed ? 0.975 : 1.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: widget.fullWidth ? double.infinity : null,
            padding: pad,
            decoration: BoxDecoration(
              color: effectiveBg,
              borderRadius: BorderRadius.circular(widget.compact ? 14 : 16),
              border: hasBorder
                  ? Border.all(
                      color: _disabled
                          ? AppColors.border
                          : widget.borderColor!,
                      width: 1.2,
                    )
                  : null,
              boxShadow: _disabled
                  ? null
                  : [
                      BoxShadow(
                        color: hasBorder
                            ? AppColors.shadow
                            : effectiveBg.withValues(alpha: 0.24),
                        blurRadius: hasBorder ? 10 : 14,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize:
                  widget.fullWidth ? MainAxisSize.max : MainAxisSize.min,
              mainAxisAlignment: widget.subtitle != null
                  ? MainAxisAlignment.start
                  : MainAxisAlignment.center,
              children: [
                if (widget.isLoading) ...[
                  SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: effectiveFg,
                    ),
                  ),
                  const SizedBox(width: 8),
                ] else if (widget.icon != null) ...[
                  Icon(
                    widget.icon,
                    size: widget.compact ? 16 : 19,
                    color: effectiveFg,
                  ),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: widget.subtitle == null
                      ? Text(
                          widget.label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: widget.compact ? 13 : 14.5,
                            fontWeight: FontWeight.w700,
                            color: effectiveFg,
                            letterSpacing: 0.1,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.label,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: effectiveFg,
                              ),
                            ),
                            Text(
                              widget.subtitle!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: effectiveFg.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class CatMascot extends StatefulWidget {
  const CatMascot({
    super.key,
    required this.status,
    this.avatar = CatAvatarConfig.defaultMochi,
    this.size = 86,
    this.showStatusBadge = true,
    this.showOpenEyes = false,
    this.animate = false,
    this.interactive = false,
    this.onPet,
    this.mood,
    this.variant,
  });

  final String status;
  final CatAvatarConfig avatar;
  final double size;
  final bool showStatusBadge;
  final bool showOpenEyes;
  final bool animate;
  final bool interactive;
  final VoidCallback? onPet;
  final CatMood? mood;
  final CatMascotVariant? variant;

  @override
  State<CatMascot> createState() => _CatMascotState();
}

class _CatMascotState extends State<CatMascot> with TickerProviderStateMixin {
  late final AnimationController _idleController;
  late final AnimationController _petController;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    );
    _petController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.animate) {
      _idleController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant CatMascot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate != oldWidget.animate) {
      if (widget.animate) {
        _idleController.repeat();
      } else {
        _idleController.stop();
        _idleController.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _idleController.dispose();
    _petController.dispose();
    super.dispose();
  }

  void _handlePet() {
    if (!widget.interactive) return;
    AppHaptics.light();
    _petController.forward(from: 0);
    widget.onPet?.call();
  }

  CatMood get _effectiveMood {
    if (widget.mood != null) return widget.mood!;
    return switch (widget.status) {
      'CRITICAL' => CatMood.careNeeded,
      'WARNING' => CatMood.watch,
      _ => CatMood.thriving,
    };
  }

  CatMascotVariant get _effectiveVariant {
    if (widget.variant != null) return widget.variant!;
    return widget.size < 46
        ? CatMascotVariant.portrait
        : CatMascotVariant.seated;
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final shouldAnimateIdle = widget.animate && !reduceMotion;
    final effectiveVariant = _effectiveVariant;
    final effectiveMood = _effectiveMood;

    Widget mascotWidget = AnimatedBuilder(
      animation: Listenable.merge([_idleController, _petController]),
      builder: (context, _) {
        final idleT = shouldAnimateIdle ? _idleController.value : 0.0;
        final breathScaleY = shouldAnimateIdle
            ? 1.0 + math.sin(idleT * 2 * math.pi) * 0.016
            : 1.0;
        final bobY = shouldAnimateIdle && effectiveVariant == CatMascotVariant.portrait
            ? math.sin(idleT * 2 * math.pi) * 1.5
            : 0.0;
        final tailPhase =
            shouldAnimateIdle ? math.sin(idleT * 2 * math.pi) : 0.0;
        final isBlinking =
            shouldAnimateIdle && idleT >= 0.91 && idleT <= 0.955;

        final petT = _petController.value;
        final petActive =
            _petController.isAnimating || (petT > 0 && petT < 1);
        final squish = petActive && !reduceMotion
            ? math.sin(petT * math.pi * 2.4) * (1.0 - petT) * 0.14
            : 0.0;
        final scaleX = 1.0 + squish;
        final scaleY = breathScaleY * (1.0 - squish * 0.85);
        final jumpY = petActive && !reduceMotion
            ? -math.sin(petT * math.pi).clamp(0.0, 1.0) * widget.size * 0.055
            : 0.0;

        return SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (effectiveVariant == CatMascotVariant.seated)
                Positioned.fill(
                  child: CustomPaint(
                    painter: _CushionGroundPainter(
                      mood: effectiveMood,
                    ),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, bobY + jumpY),
                child: Transform.scale(
                  alignment: effectiveVariant == CatMascotVariant.seated
                      ? const Alignment(0, 0.78)
                      : Alignment.center,
                  scaleX: scaleX,
                  scaleY: scaleY,
                  child: SizedBox(
                    width: widget.size,
                    height: widget.size,
                    child: CustomPaint(
                      painter: _CatMascotPainter(
                        status: widget.status,
                        mood: effectiveMood,
                        variant: effectiveVariant,
                        avatar: widget.avatar,
                        showStatusBadge: widget.showStatusBadge,
                        showOpenEyes: widget.showOpenEyes,
                        isBlinking: isBlinking,
                        isPetting: petActive,
                        tailPhase: tailPhase,
                      ),
                    ),
                  ),
                ),
              ),
              if (petActive)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _PetBurstPainter(progress: petT),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );

    if (widget.interactive) {
      mascotWidget = Semantics(
        button: true,
        label: AppLocalizations.of(context).petMochiSemantics,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _handlePet,
          child: mascotWidget,
        ),
      );
    }

    return mascotWidget;
  }
}

class _CushionGroundPainter extends CustomPainter {
  _CushionGroundPainter({required this.mood});

  final CatMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width / 2;
    final groundCenter = Offset(cx, s * 0.875);

    final cushionColor = switch (mood) {
      CatMood.careNeeded => const Color(0xFFF6E3DF),
      CatMood.watch => const Color(0xFFF6ECD8),
      _ => AppColors.catCushion,
    };

    // Subtle sunlit soft shadow oval
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx, s * 0.885),
        width: s * 0.74,
        height: s * 0.145,
      ),
      Paint()..color = AppColors.catOutline.withValues(alpha: 0.07),
    );

    // Cozy pastel cushion / sunlit floor spot
    canvas.drawOval(
      Rect.fromCenter(
        center: groundCenter,
        width: s * 0.70,
        height: s * 0.135,
      ),
      Paint()..color = cushionColor,
    );

    // Gentle sunlit inner highlight
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - s * 0.04, s * 0.865),
        width: s * 0.48,
        height: s * 0.065,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.42),
    );
  }

  @override
  bool shouldRepaint(covariant _CushionGroundPainter oldDelegate) =>
      oldDelegate.mood != mood;
}

class _PetBurstPainter extends CustomPainter {
  _PetBurstPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final alpha = (1.0 - progress).clamp(0.0, 1.0);
    final cx = size.width / 2;
    final cy = size.height * 0.28;

    final particles = [
      (dx: -0.34, dy: -0.45, isHeart: true, scale: 1.05),
      (dx: 0.35, dy: -0.52, isHeart: true, scale: 0.88),
      (dx: -0.08, dy: -0.66, isHeart: true, scale: 0.76),
      (dx: 0.16, dy: -0.60, isHeart: false, scale: 0.95),
    ];

    for (final p in particles) {
      final px = cx + size.width * p.dx * (0.45 + 0.65 * progress);
      final py = cy + size.height * p.dy * progress;
      if (p.isHeart) {
        final r = size.width * 0.078 * p.scale;
        final paint = Paint()
          ..color = AppColors.coral.withValues(alpha: alpha * 0.85);
        final heart = Path()
          ..moveTo(px, py + r * 0.65)
          ..cubicTo(
            px - r * 1.25,
            py - r * 0.1,
            px - r * 0.55,
            py - r * 0.95,
            px,
            py - r * 0.3,
          )
          ..cubicTo(
            px + r * 0.55,
            py - r * 0.95,
            px + r * 1.25,
            py - r * 0.1,
            px,
            py + r * 0.65,
          )
          ..close();
        canvas.drawPath(heart, paint);
      } else {
        final r = size.width * 0.055 * p.scale;
        final sparklePaint = Paint()
          ..color = AppColors.apricot.withValues(alpha: alpha * 0.9)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round;
        canvas.drawLine(
          Offset(px - r, py),
          Offset(px + r, py),
          sparklePaint,
        );
        canvas.drawLine(
          Offset(px, py - r),
          Offset(px, py + r),
          sparklePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PetBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _CatMascotPainter extends CustomPainter {
  _CatMascotPainter({
    required this.status,
    required this.mood,
    required this.variant,
    required this.avatar,
    required this.showStatusBadge,
    required this.showOpenEyes,
    this.isBlinking = false,
    this.isPetting = false,
    this.tailPhase = 0.0,
  });

  final String status;
  final CatMood mood;
  final CatMascotVariant variant;
  final CatAvatarConfig avatar;
  final bool showStatusBadge;
  final bool showOpenEyes;
  final bool isBlinking;
  final bool isPetting;
  final double tailPhase;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height);
    final cx = size.width / 2;

    if (variant == CatMascotVariant.portrait) {
      _paintPortrait(canvas, s, cx, size.height * 0.57);
    } else {
      _paintSeated(canvas, s, cx);
    }

    if (showStatusBadge) {
      _paintStatusBadge(canvas, s);
    }
  }

  void _paintSeated(Canvas canvas, double s, double cx) {
    final strokeW = (s * 0.020).clamp(1.0, 2.0);
    final outlineColor = avatar.coat.outlineColor;
    final outlinePaint = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // 1. Curled tail wrapping forward on right side
    final tailSwing = tailPhase * s * 0.026;
    final tailPath = Path()
      ..moveTo(cx + s * 0.14, s * 0.78)
      ..cubicTo(
        cx + s * 0.34,
        s * 0.79,
        cx + s * 0.40,
        s * 0.67 + tailSwing * 0.5,
        cx + s * 0.34,
        s * 0.56 + tailSwing,
      )
      ..cubicTo(
        cx + s * 0.31,
        s * 0.51 + tailSwing,
        cx + s * 0.26,
        s * 0.53 + tailSwing,
        cx + s * 0.27,
        s * 0.59 + tailSwing * 0.8,
      )
      ..cubicTo(
        cx + s * 0.30,
        s * 0.67 + tailSwing * 0.4,
        cx + s * 0.24,
        s * 0.73,
        cx + s * 0.13,
        s * 0.73,
      )
      ..close();

    canvas.drawPath(
      tailPath,
      Paint()
        ..color = avatar.coat == CatCoat.calico
            ? const Color(0xFF4B4540)
            : avatar.coat.shadeColor,
    );
    if (avatar.pattern == CatPattern.tabby) {
      canvas.save();
      canvas.clipPath(tailPath);
      final bandPaint = Paint()
        ..color = avatar.coat.stripeColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, s * 0.024)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx + s * 0.26, s * 0.62 + tailSwing * 0.6),
        Offset(cx + s * 0.38, s * 0.60 + tailSwing * 0.6),
        bandPaint,
      );
      canvas.drawLine(
        Offset(cx + s * 0.27, s * 0.68 + tailSwing * 0.4),
        Offset(cx + s * 0.39, s * 0.67 + tailSwing * 0.4),
        bandPaint,
      );
      canvas.restore();
    }
    canvas.drawPath(tailPath, outlinePaint);

    // 2. Plump seated body
    final bodyPath = Path()
      ..moveTo(cx - s * 0.14, s * 0.51)
      ..cubicTo(
        cx - s * 0.25,
        s * 0.62,
        cx - s * 0.24,
        s * 0.84,
        cx - s * 0.13,
        s * 0.86,
      )
      ..quadraticBezierTo(cx, s * 0.885, cx + s * 0.13, s * 0.86)
      ..cubicTo(
        cx + s * 0.24,
        s * 0.84,
        cx + s * 0.25,
        s * 0.62,
        cx + s * 0.14,
        s * 0.51,
      )
      ..close();

    final bodyRect = Rect.fromLTRB(
      cx - s * 0.25,
      s * 0.50,
      cx + s * 0.25,
      s * 0.88,
    );
    final bodyGradientPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [avatar.coat.primaryColor, avatar.coat.shadeColor],
      ).createShader(bodyRect);

    canvas.save();
    canvas.clipPath(bodyPath);
    canvas.drawRect(bodyRect, bodyGradientPaint);

    // Body coat pattern
    if (avatar.pattern == CatPattern.tabby) {
      final sideStripe = Paint()
        ..color = avatar.coat.stripeColor.withValues(alpha: 0.65)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, s * 0.022)
        ..strokeCap = StrokeCap.round;
      for (final yOff in [0.64, 0.71, 0.78]) {
        canvas.drawLine(
          Offset(cx - s * 0.24, s * yOff),
          Offset(cx - s * 0.14, s * (yOff + 0.015)),
          sideStripe,
        );
        canvas.drawLine(
          Offset(cx + s * 0.24, s * yOff),
          Offset(cx + s * 0.14, s * (yOff + 0.015)),
          sideStripe,
        );
      }
    } else if (avatar.pattern == CatPattern.spotted ||
        avatar.coat == CatCoat.calico) {
      final patchA = Paint()
        ..color = avatar.coat == CatCoat.calico
            ? const Color(0xFFE88D4F).withValues(alpha: 0.88)
            : avatar.coat.stripeColor.withValues(alpha: 0.55);
      final patchB = Paint()
        ..color = avatar.coat == CatCoat.calico
            ? const Color(0xFF4B4540).withValues(alpha: 0.85)
            : avatar.coat.stripeColor.withValues(alpha: 0.45);
      canvas.drawCircle(Offset(cx - s * 0.16, s * 0.72), s * 0.085, patchA);
      canvas.drawCircle(Offset(cx + s * 0.16, s * 0.66), s * 0.075, patchB);
    }

    // Soft lineless cream chest / belly oval
    if (avatar.pattern != CatPattern.solid || avatar.coat == CatCoat.tuxedo) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, s * 0.71),
          width: s * 0.23,
          height: s * 0.26,
        ),
        Paint()..color = avatar.coat.bellyColor,
      );
    }
    canvas.restore();
    canvas.drawPath(bodyPath, outlinePaint);

    // 3. Two tucked front paws resting cleanly on cushion
    final pawFillColor =
        avatar.pattern == CatPattern.bicolor || avatar.coat == CatCoat.tuxedo
            ? avatar.coat.bellyColor
            : avatar.coat.primaryColor;
    final pawPaint = Paint()..color = pawFillColor;
    final pawPadPaint = Paint()
      ..color = outlineColor.withValues(alpha: 0.45)
      ..strokeWidth = math.max(0.9, strokeW * 0.65)
      ..strokeCap = StrokeCap.round;

    for (final side in [-1.0, 1.0]) {
      final pawRect = Rect.fromCenter(
        center: Offset(cx + side * s * 0.088, s * 0.842),
        width: s * 0.115,
        height: s * 0.076,
      );
      canvas.drawOval(pawRect, pawPaint);
      canvas.drawOval(pawRect, outlinePaint);
      // Tiny toe divider ticks
      canvas.drawLine(
        Offset(pawRect.center.dx - s * 0.015, pawRect.bottom - s * 0.022),
        Offset(pawRect.center.dx - s * 0.015, pawRect.bottom - s * 0.004),
        pawPadPaint,
      );
      canvas.drawLine(
        Offset(pawRect.center.dx + s * 0.015, pawRect.bottom - s * 0.022),
        Offset(pawRect.center.dx + s * 0.015, pawRect.bottom - s * 0.004),
        pawPadPaint,
      );
    }

    // 4. Neck accessory (collar / bowTie / bandana) sits between body & head
    _paintNeckAccessory(canvas, s, cx, s * 0.545, strokeW);

    // 5. Rounded head with fluffy cheek tufts
    _paintHeadAndFace(
      canvas: canvas,
      s: s,
      cx: cx,
      cy: s * 0.375,
      headScale: 0.82,
      strokeW: strokeW,
      outlinePaint: outlinePaint,
    );

    // 6. Curious water drop prop when curiousWater mood is active
    if (mood == CatMood.curiousWater && !isPetting) {
      _paintCuriousWaterDrop(canvas, cx + s * 0.355, s * 0.365, s * 0.068);
    } else if (mood == CatMood.sniffFreshness && !isPetting) {
      _paintScentWisp(canvas, cx - s * 0.33, s * 0.38, s * 0.06);
    }
  }

  void _paintPortrait(Canvas canvas, double s, double cx, double cy) {
    final strokeW = (s * 0.028).clamp(1.0, 1.8);
    final outlinePaint = Paint()
      ..color = avatar.coat.outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeW
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    _paintHeadAndFace(
      canvas: canvas,
      s: s,
      cx: cx,
      cy: cy,
      headScale: 1.0,
      strokeW: strokeW,
      outlinePaint: outlinePaint,
    );
  }

  void _paintHeadAndFace({
    required Canvas canvas,
    required double s,
    required double cx,
    required double cy,
    required double headScale,
    required double strokeW,
    required Paint outlinePaint,
  }) {
    final hs = s * headScale;
    final outlineColor = avatar.coat.outlineColor;
    final coatPaint = Paint()..color = avatar.coat.primaryColor;
    final innerEarPaint = Paint()..color = AppColors.catPink;
    final muzzlePaint = Paint()..color = avatar.coat.bellyColor;
    final blushPaint = Paint()
      ..color = AppColors.catBlush.withValues(alpha: isPetting ? 0.82 : 0.58);
    final stripePaint = Paint()
      ..color = avatar.coat.stripeColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.1, strokeW * 0.92)
      ..strokeCap = StrokeCap.round;

    // Ears (rounded organic triangles)
    for (final side in [-1.0, 1.0]) {
      final ear = Path()
        ..moveTo(cx + side * hs * 0.28, cy - hs * 0.11)
        ..quadraticBezierTo(
          cx + side * hs * 0.32,
          cy - hs * 0.39,
          cx + side * hs * 0.23,
          cy - hs * 0.40,
        )
        ..quadraticBezierTo(
          cx + side * hs * 0.12,
          cy - hs * 0.38,
          cx + side * hs * 0.07,
          cy - hs * 0.25,
        )
        ..close();

      final earFill = side > 0 && avatar.coat == CatCoat.calico
          ? (Paint()..color = const Color(0xFF4B4540))
          : coatPaint;
      canvas.drawPath(ear, earFill);
      canvas.drawPath(ear, outlinePaint);

      final innerEar = Path()
        ..moveTo(cx + side * hs * 0.235, cy - hs * 0.17)
        ..quadraticBezierTo(
          cx + side * hs * 0.245,
          cy - hs * 0.31,
          cx + side * hs * 0.20,
          cy - hs * 0.32,
        )
        ..quadraticBezierTo(
          cx + side * hs * 0.14,
          cy - hs * 0.29,
          cx + side * hs * 0.11,
          cy - hs * 0.22,
        )
        ..close();
      canvas.drawPath(innerEar, innerEarPaint);
    }

    // Fluffy organic head silhouette with subtle outward cheek tufts
    final headPath = Path()
      ..moveTo(cx, cy - hs * 0.27)
      // Top-left forehead to temple
      ..cubicTo(
        cx - hs * 0.19,
        cy - hs * 0.27,
        cx - hs * 0.31,
        cy - hs * 0.17,
        cx - hs * 0.33,
        cy - hs * 0.03,
      )
      // Left cheek tuft
      ..quadraticBezierTo(
        cx - hs * 0.38,
        cy + hs * 0.02,
        cx - hs * 0.33,
        cy + hs * 0.07,
      )
      ..quadraticBezierTo(
        cx - hs * 0.36,
        cy + hs * 0.11,
        cx - hs * 0.30,
        cy + hs * 0.15,
      )
      // Chin curve
      ..cubicTo(
        cx - hs * 0.22,
        cy + hs * 0.26,
        cx + hs * 0.22,
        cy + hs * 0.26,
        cx + hs * 0.30,
        cy + hs * 0.15,
      )
      // Right cheek tuft
      ..quadraticBezierTo(
        cx + hs * 0.36,
        cy + hs * 0.11,
        cx + hs * 0.33,
        cy + hs * 0.07,
      )
      ..quadraticBezierTo(
        cx + hs * 0.38,
        cy + hs * 0.02,
        cx + hs * 0.33,
        cy - hs * 0.03,
      )
      // Right temple back to crown
      ..cubicTo(
        cx + hs * 0.31,
        cy - hs * 0.17,
        cx + hs * 0.19,
        cy - hs * 0.27,
        cx,
        cy - hs * 0.27,
      )
      ..close();

    final headBounds = Rect.fromCenter(
      center: Offset(cx, cy),
      width: hs * 0.78,
      height: hs * 0.56,
    );

    canvas.save();
    canvas.clipPath(headPath);
    canvas.drawRect(
      headBounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [avatar.coat.primaryColor, avatar.coat.shadeColor],
          stops: const [0.55, 1.0],
        ).createShader(headBounds),
    );

    // Coat Pattern
    if (avatar.pattern == CatPattern.tabby) {
      canvas.drawLine(
        Offset(cx, cy - hs * 0.26),
        Offset(cx, cy - hs * 0.15),
        stripePaint,
      );
      canvas.drawLine(
        Offset(cx - hs * 0.075, cy - hs * 0.24),
        Offset(cx - hs * 0.055, cy - hs * 0.165),
        stripePaint,
      );
      canvas.drawLine(
        Offset(cx + hs * 0.075, cy - hs * 0.24),
        Offset(cx + hs * 0.055, cy - hs * 0.165),
        stripePaint,
      );
      canvas.drawLine(
        Offset(cx - hs * 0.33, cy - hs * 0.03),
        Offset(cx - hs * 0.23, cy - hs * 0.01),
        stripePaint,
      );
      canvas.drawLine(
        Offset(cx + hs * 0.33, cy - hs * 0.03),
        Offset(cx + hs * 0.23, cy - hs * 0.01),
        stripePaint,
      );
    } else if (avatar.pattern == CatPattern.bicolor ||
        avatar.coat == CatCoat.tuxedo) {
      final blaze = Path()
        ..moveTo(cx, cy - hs * 0.06)
        ..quadraticBezierTo(
          cx - hs * 0.14,
          cy + hs * 0.06,
          cx - hs * 0.33,
          cy + hs * 0.24,
        )
        ..lineTo(cx + hs * 0.33, cy + hs * 0.24)
        ..quadraticBezierTo(
          cx + hs * 0.14,
          cy + hs * 0.06,
          cx,
          cy - hs * 0.06,
        )
        ..close();
      canvas.drawPath(blaze, muzzlePaint);
    } else if (avatar.pattern == CatPattern.spotted ||
        avatar.coat == CatCoat.calico) {
      final patchA = Paint()
        ..color = avatar.coat == CatCoat.calico
            ? const Color(0xFFE88D4F).withValues(alpha: 0.9)
            : avatar.coat.stripeColor.withValues(alpha: 0.65);
      final patchB = Paint()
        ..color = avatar.coat == CatCoat.calico
            ? const Color(0xFF4B4540).withValues(alpha: 0.85)
            : avatar.coat.stripeColor.withValues(alpha: 0.50);
      canvas.drawCircle(
          Offset(cx - hs * 0.22, cy - hs * 0.15), hs * 0.13, patchA);
      canvas.drawCircle(
          Offset(cx + hs * 0.21, cy - hs * 0.13), hs * 0.12, patchB);
    }

    // Soft muzzle oval
    if (avatar.pattern != CatPattern.solid || avatar.coat == CatCoat.tuxedo) {
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(cx, cy + hs * 0.11),
          width: hs * 0.35,
          height: hs * 0.21,
        ),
        muzzlePaint,
      );
    }
    canvas.restore();

    // Soft warm-brown outline around head
    canvas.drawPath(headPath, outlinePaint);

    // Gentle blush cheeks
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - hs * 0.195, cy + hs * 0.065),
        width: hs * 0.115,
        height: hs * 0.065,
      ),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + hs * 0.195, cy + hs * 0.065),
        width: hs * 0.115,
        height: hs * 0.065,
      ),
      blushPaint,
    );

    // Eyes
    _paintEyes(canvas, hs, cx, cy, outlinePaint);

    // Tiny rounded nose + highlight
    final noseRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(cx, cy + hs * 0.055),
        width: hs * 0.064,
        height: hs * 0.044,
      ),
      Radius.circular(hs * 0.025),
    );
    canvas.drawRRect(noseRect, innerEarPaint);
    if (hs > 42) {
      canvas.drawCircle(
        Offset(cx - hs * 0.012, cy + hs * 0.046),
        hs * 0.009,
        Paint()..color = Colors.white.withValues(alpha: 0.75),
      );
    }

    // Wrinkled nose crease when sniffing freshness
    if (mood == CatMood.sniffFreshness && !isPetting) {
      final wrinklePaint = Paint()
        ..color = outlineColor.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, strokeW * 0.75)
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(cx, cy + hs * 0.02),
          width: hs * 0.08,
          height: hs * 0.035,
        ),
        0.15 * math.pi,
        0.7 * math.pi,
        false,
        wrinklePaint,
      );
    }

    // Mouth
    _paintMouth(canvas, hs, cx, cy, outlineColor, strokeW);

    // Delicate whiskers
    final whiskerPaint = Paint()
      ..color = outlineColor.withValues(alpha: 0.48)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.9, strokeW * 0.62)
      ..strokeCap = StrokeCap.round;

    for (final dy in [-0.015, 0.04, 0.095]) {
      canvas.drawLine(
        Offset(cx - hs * 0.24, cy + hs * (0.045 + dy * 0.55)),
        Offset(cx - hs * 0.39, cy + hs * (0.025 + dy)),
        whiskerPaint,
      );
      canvas.drawLine(
        Offset(cx + hs * 0.24, cy + hs * (0.045 + dy * 0.55)),
        Offset(cx + hs * 0.39, cy + hs * (0.025 + dy)),
        whiskerPaint,
      );
    }

    // Crown sits on top of the head in both variants; collar/bandana on portrait chin
    if (avatar.accessory == CatAccessory.crown) {
      final crownY = cy - hs * 0.265;
      final crown = Path()
        ..moveTo(cx - hs * 0.11, crownY)
        ..lineTo(cx - hs * 0.13, crownY - hs * 0.12)
        ..lineTo(cx - hs * 0.045, crownY - hs * 0.055)
        ..lineTo(cx, crownY - hs * 0.145)
        ..lineTo(cx + hs * 0.045, crownY - hs * 0.055)
        ..lineTo(cx + hs * 0.13, crownY - hs * 0.12)
        ..lineTo(cx + hs * 0.11, crownY)
        ..close();
      final crownStroke = Paint()
        ..color = AppColors.catOutline
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.0, strokeW * 0.78)
        ..strokeJoin = StrokeJoin.round;
      canvas.drawPath(crown, Paint()..color = const Color(0xFFF3C64E));
      canvas.drawPath(crown, crownStroke);
    } else if (variant == CatMascotVariant.portrait &&
        avatar.accessory != CatAccessory.none) {
      _paintNeckAccessory(canvas, hs, cx, cy + hs * 0.24, strokeW);
    }
  }

  void _paintEyes(
    Canvas canvas,
    double hs,
    double cx,
    double cy,
    Paint outlinePaint,
  ) {
    final darkCoatSolid =
        avatar.coat == CatCoat.tuxedo && avatar.pattern == CatPattern.solid;
    final eyeLineColor = darkCoatSolid ? Colors.white : outlinePaint.color;
    final eyeLinePaint = Paint()
      ..color = eyeLineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.2, outlinePaint.strokeWidth * 1.05)
      ..strokeCap = StrokeCap.round;

    final wantClosedPurr = isPetting ||
        isBlinking ||
        (mood == CatMood.thriving && !showOpenEyes);

    if (wantClosedPurr) {
      final leftEye = Path()
        ..moveTo(cx - hs * 0.185, cy - hs * 0.015)
        ..quadraticBezierTo(
          cx - hs * 0.135,
          cy - hs * 0.08,
          cx - hs * 0.085,
          cy - hs * 0.015,
        );
      final rightEye = Path()
        ..moveTo(cx + hs * 0.085, cy - hs * 0.015)
        ..quadraticBezierTo(
          cx + hs * 0.135,
          cy - hs * 0.08,
          cx + hs * 0.185,
          cy - hs * 0.015,
        );
      canvas.drawPath(leftEye, eyeLinePaint);
      canvas.drawPath(rightEye, eyeLinePaint);
      return;
    }

    if (mood == CatMood.sniffFreshness) {
      // Cute squinting (> <) arcs when VOC / freshness needs attention
      final leftSquint = Path()
        ..moveTo(cx - hs * 0.18, cy - hs * 0.055)
        ..lineTo(cx - hs * 0.10, cy - hs * 0.02)
        ..lineTo(cx - hs * 0.18, cy + hs * 0.01);
      final rightSquint = Path()
        ..moveTo(cx + hs * 0.18, cy - hs * 0.055)
        ..lineTo(cx + hs * 0.10, cy - hs * 0.02)
        ..lineTo(cx + hs * 0.18, cy + hs * 0.01);
      canvas.drawPath(leftSquint, eyeLinePaint);
      canvas.drawPath(rightSquint, eyeLinePaint);
      return;
    }

    final eyeR = mood == CatMood.careNeeded ? hs * 0.068 : hs * 0.061;
    final leftCenter = Offset(cx - hs * 0.135, cy - hs * 0.025);
    final rightCenter = Offset(cx + hs * 0.135, cy - hs * 0.025);
    final irisPaint = Paint()..color = avatar.eyeColor.color;
    final pupilPaint = Paint()..color = const Color(0xFF231D1A);
    final catchlightPaint = Paint()..color = Colors.white;
    final gazeShiftX = mood == CatMood.curiousWater ? eyeR * 0.18 : 0.0;

    for (final center in [leftCenter, rightCenter]) {
      canvas.drawCircle(center, eyeR, irisPaint);
      canvas.drawCircle(
        Offset(center.dx + gazeShiftX, center.dy),
        eyeR * 0.62,
        pupilPaint,
      );
      // Primary upper-left catchlight
      canvas.drawCircle(
        Offset(center.dx - eyeR * 0.25 + gazeShiftX * 0.4,
            center.dy - eyeR * 0.26),
        eyeR * 0.28,
        catchlightPaint,
      );
      // Tiny secondary lower-right catchlight
      canvas.drawCircle(
        Offset(center.dx + eyeR * 0.22, center.dy + eyeR * 0.24),
        eyeR * 0.13,
        catchlightPaint..color = Colors.white.withValues(alpha: 0.85),
      );
    }

    if (mood == CatMood.watch || mood == CatMood.careNeeded) {
      final browPaint = Paint()
        ..color = eyeLineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.1, outlinePaint.strokeWidth * 0.85)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(cx - hs * 0.19, cy - hs * 0.105),
        Offset(cx - hs * 0.085, cy - hs * 0.13),
        browPaint,
      );
      canvas.drawLine(
        Offset(cx + hs * 0.19, cy - hs * 0.105),
        Offset(cx + hs * 0.085, cy - hs * 0.13),
        browPaint,
      );
    }
  }

  void _paintMouth(
    Canvas canvas,
    double hs,
    double cx,
    double cy,
    Color outlineColor,
    double strokeW,
  ) {
    final mouthPaint = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, strokeW * 0.8)
      ..strokeCap = StrokeCap.round;

    if (isPetting || mood == CatMood.thriving) {
      final smile = Path()
        ..moveTo(cx - hs * 0.072, cy + hs * 0.112)
        ..quadraticBezierTo(
            cx - hs * 0.036, cy + hs * 0.15, cx, cy + hs * 0.105)
        ..quadraticBezierTo(
            cx + hs * 0.036, cy + hs * 0.15, cx + hs * 0.072, cy + hs * 0.112);
      canvas.drawPath(smile, mouthPaint);
    } else if (mood == CatMood.curiousWater) {
      // Gentle surprised 'o' / curious expression
      canvas.drawCircle(
        Offset(cx, cy + hs * 0.125),
        hs * 0.025,
        mouthPaint,
      );
    } else if (mood == CatMood.sniffFreshness) {
      final wavy = Path()
        ..moveTo(cx - hs * 0.065, cy + hs * 0.125)
        ..quadraticBezierTo(
            cx - hs * 0.03, cy + hs * 0.10, cx, cy + hs * 0.125)
        ..quadraticBezierTo(
            cx + hs * 0.03, cy + hs * 0.15, cx + hs * 0.065, cy + hs * 0.125);
      canvas.drawPath(wavy, mouthPaint);
    } else {
      final worryMouth = Path()
        ..moveTo(cx - hs * 0.062, cy + hs * 0.14)
        ..quadraticBezierTo(
            cx, cy + hs * 0.098, cx + hs * 0.062, cy + hs * 0.14);
      canvas.drawPath(worryMouth, mouthPaint);
    }
  }

  void _paintNeckAccessory(
    Canvas canvas,
    double s,
    double cx,
    double neckY,
    double strokeW,
  ) {
    final accOutline = Paint()
      ..color = AppColors.catOutline
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.0, strokeW * 0.78)
      ..strokeJoin = StrokeJoin.round;

    switch (avatar.accessory) {
      case CatAccessory.none:
      case CatAccessory.crown:
        return;
      case CatAccessory.bellCollar:
        final collarRect = RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, neckY),
            width: s * 0.32,
            height: s * 0.056,
          ),
          Radius.circular(s * 0.03),
        );
        canvas.drawRRect(collarRect, Paint()..color = AppColors.coral);
        canvas.drawRRect(collarRect, accOutline);
        final bellCenter = Offset(cx, neckY + s * 0.042);
        canvas.drawCircle(
          bellCenter,
          s * 0.046,
          Paint()..color = const Color(0xFFF3C64E),
        );
        canvas.drawCircle(bellCenter, s * 0.046, accOutline);
      case CatAccessory.bowTie:
        final bowFill = Paint()..color = const Color(0xFFDD7B8F);
        final leftWing = Path()
          ..moveTo(cx, neckY)
          ..lineTo(cx - s * 0.105, neckY - s * 0.048)
          ..lineTo(cx - s * 0.105, neckY + s * 0.048)
          ..close();
        final rightWing = Path()
          ..moveTo(cx, neckY)
          ..lineTo(cx + s * 0.105, neckY - s * 0.048)
          ..lineTo(cx + s * 0.105, neckY + s * 0.048)
          ..close();
        canvas.drawPath(leftWing, bowFill);
        canvas.drawPath(rightWing, bowFill);
        canvas.drawPath(leftWing, accOutline);
        canvas.drawPath(rightWing, accOutline);
        canvas.drawCircle(
          Offset(cx, neckY),
          s * 0.028,
          Paint()..color = const Color(0xFFE996A7),
        );
        canvas.drawCircle(Offset(cx, neckY), s * 0.028, accOutline);
      case CatAccessory.bandana:
        final topY = neckY - s * 0.015;
        final bandana = Path()
          ..moveTo(cx - s * 0.175, topY)
          ..lineTo(cx + s * 0.175, topY)
          ..lineTo(cx, topY + s * 0.13)
          ..close();
        canvas.drawPath(bandana, Paint()..color = AppColors.waterTeal);
        canvas.drawPath(bandana, accOutline);
    }
  }

  void _paintCuriousWaterDrop(Canvas canvas, double dx, double dy, double r) {
    final drop = Path()
      ..moveTo(dx, dy - r)
      ..quadraticBezierTo(dx + r * 1.15, dy + r * 0.25, dx, dy + r)
      ..quadraticBezierTo(dx - r * 1.15, dy + r * 0.25, dx, dy - r)
      ..close();
    canvas.drawPath(
      drop,
      Paint()..color = AppColors.waterTeal.withValues(alpha: 0.85),
    );
    canvas.drawPath(
      drop,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawCircle(
      Offset(dx - r * 0.22, dy + r * 0.2),
      r * 0.18,
      Paint()..color = Colors.white.withValues(alpha: 0.8),
    );
  }

  void _paintScentWisp(Canvas canvas, double x, double y, double r) {
    final wispPaint = Paint()
      ..color = AppColors.amber.withValues(alpha: 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    for (final offset in [0.0, r * 0.9]) {
      final p = Path()
        ..moveTo(x - offset, y + r)
        ..quadraticBezierTo(x - offset - r * 0.45, y + r * 0.3, x - offset, y)
        ..quadraticBezierTo(
            x - offset + r * 0.45, y - r * 0.4, x - offset, y - r * 0.9);
      canvas.drawPath(p, wispPaint);
    }
  }

  void _paintStatusBadge(Canvas canvas, double s) {
    final badgeCenter = Offset(s * 0.84, s * 0.18);
    final badgeR = s * 0.135;

    if (status == 'CRITICAL') {
      canvas.drawCircle(
        badgeCenter,
        badgeR,
        Paint()..color = AppColors.coral,
      );
      canvas.drawCircle(
        badgeCenter,
        badgeR,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.5, s * 0.025),
      );
      final crossPaint = Paint()
        ..color = Colors.white
        ..strokeWidth = math.max(1.8, s * 0.034)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(badgeCenter.dx - badgeR * 0.42, badgeCenter.dy),
        Offset(badgeCenter.dx + badgeR * 0.42, badgeCenter.dy),
        crossPaint,
      );
      canvas.drawLine(
        Offset(badgeCenter.dx, badgeCenter.dy - badgeR * 0.42),
        Offset(badgeCenter.dx, badgeCenter.dy + badgeR * 0.42),
        crossPaint,
      );
    } else if (status == 'WARNING') {
      final drop = Path()
        ..moveTo(badgeCenter.dx, badgeCenter.dy - badgeR * 0.92)
        ..quadraticBezierTo(
          badgeCenter.dx + badgeR * 0.92,
          badgeCenter.dy + badgeR * 0.15,
          badgeCenter.dx,
          badgeCenter.dy + badgeR * 0.88,
        )
        ..quadraticBezierTo(
          badgeCenter.dx - badgeR * 0.92,
          badgeCenter.dy + badgeR * 0.15,
          badgeCenter.dx,
          badgeCenter.dy - badgeR * 0.92,
        )
        ..close();
      canvas.drawPath(drop, Paint()..color = AppColors.waterTeal);
      canvas.drawPath(
        drop,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, s * 0.022),
      );
    } else {
      final hx = badgeCenter.dx;
      final hy = badgeCenter.dy;
      final hr = badgeR * 0.92;
      final heart = Path()
        ..moveTo(hx, hy + hr * 0.65)
        ..cubicTo(
          hx - hr * 1.25,
          hy - hr * 0.10,
          hx - hr * 0.55,
          hy - hr * 0.95,
          hx,
          hy - hr * 0.30,
        )
        ..cubicTo(
          hx + hr * 0.55,
          hy - hr * 0.95,
          hx + hr * 1.25,
          hy - hr * 0.10,
          hx,
          hy + hr * 0.65,
        )
        ..close();
      canvas.drawPath(heart, Paint()..color = AppColors.sage);
      canvas.drawPath(
        heart,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.4, s * 0.022),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CatMascotPainter oldDelegate) {
    return oldDelegate.status != status ||
        oldDelegate.mood != mood ||
        oldDelegate.variant != variant ||
        oldDelegate.avatar != avatar ||
        oldDelegate.showStatusBadge != showStatusBadge ||
        oldDelegate.showOpenEyes != showOpenEyes ||
        oldDelegate.isBlinking != isBlinking ||
        oldDelegate.isPetting != isPetting ||
        oldDelegate.tailPhase != tailPhase;
  }
}

class WellnessScoreRing extends StatelessWidget {
  const WellnessScoreRing({
    super.key,
    required this.score,
    required this.status,
    this.size = 98,
  });

  final int score;
  final String status;
  final double size;

  String _ratingLabel(AppLocalizations l10n) {
    if (status == 'CRITICAL' || score < 50) return l10n.ratingCareNeeded;
    if (status == 'WARNING' || score < 80) return l10n.ratingWatch;
    if (score >= 90) return l10n.ratingThriving;
    return l10n.ratingSteady;
  }

  Color get _ringColor {
    if (status == 'CRITICAL' || score < 50) return AppColors.coral;
    if (status == 'WARNING' || score < 80) return AppColors.amber;
    return AppColors.sage;
  }

  Color get _labelColor {
    if (status == 'CRITICAL' || score < 50) return AppColors.coralDark;
    if (status == 'WARNING' || score < 80) return AppColors.amberDark;
    return AppColors.sageDark;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final clamped = score.clamp(0, 100);
    final ringColor = _ringColor;
    final labelColor = _labelColor;
    final label = _ratingLabel(l10n);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return Semantics(
      label: 'Wellness score $clamped out of 100, $label',
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0.0, end: clamped / 100.0),
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) {
          return SizedBox(
            width: size,
            height: size,
            child: CustomPaint(
              painter: _WellnessRingPainter(
                progress: value,
                color: ringColor,
                trackColor: AppColors.subtle,
              ),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: size * 0.12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(value * 100).round()}',
                        style: AppTheme.displayFont(
                          fontSize: size * 0.29,
                          color: AppColors.textPrimary,
                          height: 1.0,
                        ).merge(AppTheme.tabularStyle),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: size * 0.115,
                            fontWeight: FontWeight.w800,
                            color: labelColor,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WellnessRingPainter extends CustomPainter {
  _WellnessRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  final double progress;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = size.width * 0.105;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - strokeWidth) / 2;

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.88)
        ..style = PaintingStyle.fill,
    );

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth,
    );

    final sweepAngle = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweepAngle > 0.01) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweepAngle,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _WellnessRingPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.color != color;
  }
}

class MiniSparkline extends StatelessWidget {
  const MiniSparkline({
    super.key,
    required this.values,
    required this.color,
    this.baseline,
    this.height = 28,
  });

  final List<double> values;
  final Color color;
  final double? baseline;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _MiniSparklinePainter(
          values: values,
          color: color,
          baseline: baseline,
        ),
      ),
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  _MiniSparklinePainter({
    required this.values,
    required this.color,
    this.baseline,
  });

  final List<double> values;
  final Color color;
  final double? baseline;

  @override
  void paint(Canvas canvas, Size size) {
    final padV = 4.0;
    final usableH = math.max(4.0, size.height - padV * 2);

    final all = <double>[
      ...values,
      if (baseline != null && baseline! > 0) baseline!,
    ];

    if (all.isEmpty) {
      final y = size.height / 2;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = AppColors.border
          ..strokeWidth = 1.5
          ..strokeCap = StrokeCap.round,
      );
      return;
    }

    var minV = all.reduce(math.min);
    var maxV = all.reduce(math.max);
    if ((maxV - minV).abs() < 0.001) {
      minV -= 1;
      maxV += 1;
    } else {
      final margin = (maxV - minV) * 0.15;
      minV -= margin;
      maxV += margin;
    }

    double yFor(double v) {
      final norm = ((v - minV) / (maxV - minV)).clamp(0.0, 1.0);
      return padV + usableH * (1.0 - norm);
    }

    // Optional subtle dashed baseline
    if (baseline != null && baseline! > 0) {
      final by = yFor(baseline!);
      final dashPaint = Paint()
        ..color = AppColors.textTertiary.withValues(alpha: 0.45)
        ..strokeWidth = 1.1;
      const dashW = 4.0;
      const gapW = 3.5;
      var x = 0.0;
      while (x < size.width) {
        canvas.drawLine(
          Offset(x, by),
          Offset(math.min(size.width, x + dashW), by),
          dashPaint,
        );
        x += dashW + gapW;
      }
    }

    if (values.isEmpty) return;

    if (values.length == 1) {
      final y = yFor(values.first);
      final pt = Offset(size.width * 0.5, y);
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = color.withValues(alpha: 0.35)
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round,
      );
      canvas.drawCircle(pt, 4.2, Paint()..color = Colors.white);
      canvas.drawCircle(pt, 3.0, Paint()..color = color);
      return;
    }

    final pts = List<Offset>.generate(values.length, (i) {
      final x = (i / (values.length - 1)) * size.width;
      return Offset(x, yFor(values[i]));
    });

    final linePath = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (var i = 0; i < pts.length - 1; i++) {
      final p0 = pts[i];
      final p1 = pts[i + 1];
      final midX = (p0.dx + p1.dx) / 2;
      linePath.cubicTo(midX, p0.dy, midX, p1.dy, p1.dx, p1.dy);
    }

    final fillPath = Path.from(linePath)
      ..lineTo(pts.last.dx, size.height)
      ..lineTo(pts.first.dx, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            color.withValues(alpha: 0.20),
            color.withValues(alpha: 0.0),
          ],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    canvas.drawPath(
      linePath,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Highlight latest point
    canvas.drawCircle(pts.last, 4.0, Paint()..color = Colors.white);
    canvas.drawCircle(pts.last, 2.7, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.color != color ||
        oldDelegate.baseline != baseline;
  }
}
