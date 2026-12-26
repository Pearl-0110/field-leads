import 'package:flutter/material.dart';

/// Every colour in the app comes from here.
/// Use in widgets: final c = context.colors;
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.background,
    required this.surface,
    required this.border,
    required this.text,
    required this.textMuted,
    required this.primary,
    required this.banner,
    required this.onBanner,
    required this.warningBg,
    required this.warning,
    required this.dangerBg,
    required this.danger,
    required this.successBg,
    required this.success,
  });

  final Color background, surface, border, text, textMuted, primary, banner, onBanner;
  final Color warningBg, warning, dangerBg, danger, successBg, success;

  static const light = AppColors(
    background: Color(0xFFF5F2ED),
    surface: Color(0xFFFFFFFF),
    border: Color(0xFFDDD8D0),
    text: Color(0xFF1F1B18),
    textMuted: Color(0xFF5F5850),
    primary: Color(0xFF953500),
    banner: Color(0xFF1F1B18),
    onBanner: Color(0xFFF7F3EE),
    warningBg: Color(0xFFFFF1C7),
    warning: Color(0xFF7C3A06),
    dangerBg: Color(0xFFFFDAD7),
    danger: Color(0xFF93000F),
    successBg: Color(0xFFDCFCE7),
    success: Color(0xFF14592D),
  );

  static const dark = AppColors(
    background: Color(0xFF141210),
    surface: Color(0xFF1F1C19),
    border: Color(0xFF3A3530),
    text: Color(0xFFF2EDE7),
    textMuted: Color(0xFFB5ADA4),
    primary: Color(0xFFFFB68E),
    banner: Color(0xFF2C2824),
    onBanner: Color(0xFFF7F3EE),
    warningBg: Color(0xFF453000),
    warning: Color(0xFFFFD978),
    dangerBg: Color(0xFF5C1A18),
    danger: Color(0xFFFFB4AB),
    successBg: Color(0xFF0F3D22),
    success: Color(0xFF8CE5AC),
  );

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) => t < 0.5 ? this : (other ?? this);
}

extension AppColorsContext on BuildContext {
  AppColors get colors => Theme.of(this).extension<AppColors>()!;
}
