import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTextStyles {
  AppTextStyles._();

  static TextStyle _base(double size, FontWeight weight,
      {Color color = AppColors.onBackground, double? height, double? letterSpacing}) {
    return GoogleFonts.poppins(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: letterSpacing,
    );
  }

  static TextStyle get displayLarge   => _base(40, FontWeight.w700, height: 1.1);
  static TextStyle get displayMedium  => _base(32, FontWeight.w700, height: 1.15);
  static TextStyle get headingLarge   => _base(26, FontWeight.w700, height: 1.2);
  static TextStyle get headingMedium  => _base(22, FontWeight.w600, height: 1.25);
  static TextStyle get headingSmall   => _base(18, FontWeight.w600, height: 1.3);
  static TextStyle get titleLarge     => _base(16, FontWeight.w600);
  static TextStyle get titleMedium    => _base(14, FontWeight.w600);
  static TextStyle get bodyLarge      => _base(16, FontWeight.w400, color: AppColors.onSurface);
  static TextStyle get bodyMedium     => _base(14, FontWeight.w400, color: AppColors.onSurface);
  static TextStyle get bodySmall      => _base(12, FontWeight.w400, color: AppColors.muted);
  static TextStyle get caption        => _base(11, FontWeight.w400, color: AppColors.muted);
  static TextStyle get button         => _base(15, FontWeight.w600, letterSpacing: 0.2);
  static TextStyle get link           => _base(14, FontWeight.w500, color: AppColors.primary);
}
