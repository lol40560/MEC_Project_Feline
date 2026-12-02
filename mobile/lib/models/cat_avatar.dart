import 'dart:math' as math;

import 'package:flutter/material.dart';

enum CatCoat {
  orange,
  cream,
  tuxedo,
  calico,
  russianBlue,
  snow,
}

enum CatPattern {
  tabby,
  solid,
  bicolor,
  spotted,
}

enum CatEyeColor {
  amber,
  emerald,
  skyBlue,
  hazel,
}

enum CatAccessory {
  none,
  bellCollar,
  bowTie,
  crown,
  bandana,
}

extension CatCoatX on CatCoat {
  String get label => switch (this) {
        CatCoat.orange => 'Orange',
        CatCoat.cream => 'Cream',
        CatCoat.tuxedo => 'Tuxedo',
        CatCoat.calico => 'Calico',
        CatCoat.russianBlue => 'Slate Blue',
        CatCoat.snow => 'Snow',
      };

  Color get primaryColor => switch (this) {
        CatCoat.orange => const Color(0xFFEFA058),
        CatCoat.cream => const Color(0xFFF6DFB0),
        CatCoat.tuxedo => const Color(0xFF3B3633),
        CatCoat.calico => const Color(0xFFFDF9F2),
        CatCoat.russianBlue => const Color(0xFF7B8999),
        CatCoat.snow => const Color(0xFFF7F4EE),
      };

  Color get shadeColor => switch (this) {
        CatCoat.orange => const Color(0xFFE28B42),
        CatCoat.cream => const Color(0xFFEBCD92),
        CatCoat.tuxedo => const Color(0xFF2D2926),
        CatCoat.calico => const Color(0xFFF3EBDE),
        CatCoat.russianBlue => const Color(0xFF667484),
        CatCoat.snow => const Color(0xFFEBE5DA),
      };

  Color get bellyColor => switch (this) {
        CatCoat.snow => Colors.white,
        _ => const Color(0xFFFFF9F0),
      };

  Color get stripeColor => switch (this) {
        CatCoat.orange => const Color(0xFFCA7332),
        CatCoat.cream => const Color(0xFFD8AF68),
        CatCoat.tuxedo => const Color(0xFF57514D),
        CatCoat.calico => const Color(0xFFE88D4F),
        CatCoat.russianBlue => const Color(0xFF5D6B7A),
        CatCoat.snow => const Color(0xFFDBD4C9),
      };

  Color get outlineColor => switch (this) {
        CatCoat.tuxedo => const Color(0xFF2C2825),
        CatCoat.russianBlue => const Color(0xFF3E4854),
        _ => const Color(0xFF5C341E),
      };
}

extension CatPatternX on CatPattern {
  String get label => switch (this) {
        CatPattern.tabby => 'Tabby',
        CatPattern.solid => 'Solid',
        CatPattern.bicolor => 'Bicolor',
        CatPattern.spotted => 'Spotted',
      };
}

extension CatEyeColorX on CatEyeColor {
  String get label => switch (this) {
        CatEyeColor.amber => 'Amber',
        CatEyeColor.emerald => 'Emerald',
        CatEyeColor.skyBlue => 'Sky Blue',
        CatEyeColor.hazel => 'Hazel',
      };

  Color get color => switch (this) {
        CatEyeColor.amber => const Color(0xFFE59B38),
        CatEyeColor.emerald => const Color(0xFF4EA36D),
        CatEyeColor.skyBlue => const Color(0xFF5BA4C4),
        CatEyeColor.hazel => const Color(0xFF8AA14B),
      };
}

extension CatAccessoryX on CatAccessory {
  String get label => switch (this) {
        CatAccessory.none => 'None',
        CatAccessory.bellCollar => 'Bell Collar',
        CatAccessory.bowTie => 'Bow Tie',
        CatAccessory.crown => 'Crown',
        CatAccessory.bandana => 'Bandana',
      };
}

class CatAvatarConfig {
  const CatAvatarConfig({
    this.coat = CatCoat.orange,
    this.pattern = CatPattern.tabby,
    this.eyeColor = CatEyeColor.amber,
    this.accessory = CatAccessory.none,
  });

  static const CatAvatarConfig defaultMochi = CatAvatarConfig();

  final CatCoat coat;
  final CatPattern pattern;
  final CatEyeColor eyeColor;
  final CatAccessory accessory;

  CatAvatarConfig copyWith({
    CatCoat? coat,
    CatPattern? pattern,
    CatEyeColor? eyeColor,
    CatAccessory? accessory,
  }) {
    return CatAvatarConfig(
      coat: coat ?? this.coat,
      pattern: pattern ?? this.pattern,
      eyeColor: eyeColor ?? this.eyeColor,
      accessory: accessory ?? this.accessory,
    );
  }

  factory CatAvatarConfig.random([math.Random? rng]) {
    final r = rng ?? math.Random();
    return CatAvatarConfig(
      coat: CatCoat.values[r.nextInt(CatCoat.values.length)],
      pattern: CatPattern.values[r.nextInt(CatPattern.values.length)],
      eyeColor: CatEyeColor.values[r.nextInt(CatEyeColor.values.length)],
      accessory: CatAccessory.values[r.nextInt(CatAccessory.values.length)],
    );
  }

  Map<String, dynamic> toJson() => {
        'coat': coat.name,
        'pattern': pattern.name,
        'eyeColor': eyeColor.name,
        'accessory': accessory.name,
      };

  factory CatAvatarConfig.fromJson(Map<String, dynamic> json) {
    T parseEnum<T extends Enum>(List<T> values, String? raw, T fallback) {
      if (raw == null) return fallback;
      for (final v in values) {
        if (v.name == raw) return v;
      }
      return fallback;
    }

    return CatAvatarConfig(
      coat: parseEnum(CatCoat.values, json['coat'] as String?, CatCoat.orange),
      pattern: parseEnum(
          CatPattern.values, json['pattern'] as String?, CatPattern.tabby),
      eyeColor: parseEnum(
          CatEyeColor.values, json['eyeColor'] as String?, CatEyeColor.amber),
      accessory: parseEnum(
          CatAccessory.values, json['accessory'] as String?, CatAccessory.none),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is CatAvatarConfig &&
        other.coat == coat &&
        other.pattern == pattern &&
        other.eyeColor == eyeColor &&
        other.accessory == accessory;
  }

  @override
  int get hashCode => Object.hash(coat, pattern, eyeColor, accessory);
}
