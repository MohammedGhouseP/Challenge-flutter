import 'package:flutter/material.dart';

/// Color palette for the Challenge app. Dark theme only.
class AppColors {
  AppColors._();

  static const Color primary         = Color(0xFF7C3AED);
  static const Color secondary       = Color(0xFFF59E0B);
  static const Color background      = Color(0xFF0F0F0F);
  static const Color surface         = Color(0xFF1A1A1A);
  static const Color surfaceVariant  = Color(0xFF242424);
  static const Color onBackground    = Color(0xFFFFFFFF);
  static const Color onSurface       = Color(0xFFE5E5E5);
  static const Color muted           = Color(0xFF6B7280);
  static const Color error           = Color(0xFFEF4444);
  static const Color success         = Color(0xFF10B981);

  static const Color gradientStart   = Color(0xFF7C3AED);
  static const Color gradientEnd     = Color(0xFFC026D3);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [gradientStart, gradientEnd],
  );

  static const Color border          = Color(0xFF2A2A2A);
  static const Color divider         = Color(0xFF1F1F1F);
}
