import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Centralized dark visual system for DareDrop.
class AppColors {
  AppColors._();

  static const Color backgroundPrimary = Color(0xFF0A0A0A);
  static const Color backgroundSecondary = Color(0xFF111111);
  static const Color backgroundTertiary = Color(0xFF1A1A1A);
  static const Color surfaceElevated = Color(0xFF242424);
  static const Color borderSubtle = Color(0xFF2A2A2A);
  static const Color borderDefault = Color(0xFF383838);

  static const Color textPrimary = Color(0xFFF5F5F5);
  static const Color textSecondary = Color(0xFFA0A0A0);
  static const Color textTertiary = Color(0xFF606060);
  static const Color textDisabled = Color(0xFF404040);

  static const Color brandPrimary = Color(0xFF7C3AED);
  static const Color brandLight = Color(0xFF9D5FF0);
  static const Color brandSurface = Color(0xFF1E1040);

  static const Color accentGreen = Color(0xFF22C55E);
  static const Color accentBlue = Color(0xFF3B82F6);
  static const Color accentRed = Color(0xFFEF4444);
  static const Color accentAmber = Color(0xFFF59E0B);
  static const Color accentGold = Color(0xFFFBBF24);
  static const Color likeActive = Color(0xFFFF3B5C);
  static const Color notificationUnread = Color(0xFF0F0A1E);

  static const Color overlayLight = Color(0x1AFFFFFF);
  static const Color overlayDark = Color(0xB3000000);
  static const Color scrim = Color(0xCC000000);

  static const Color transparent = Color(0x00000000);
  static const Color white = Color(0xFFFFFFFF);
  static const Color black = Color(0xFF000000);
  static const Color white10 = Color(0x1AFFFFFF);
  static const Color white12 = Color(0x1FFFFFFF);
  static const Color white24 = Color(0x3DFFFFFF);
  static const Color white30 = Color(0x4DFFFFFF);
  static const Color white38 = Color(0x61FFFFFF);
  static const Color white54 = Color(0x8AFFFFFF);
  static const Color white60 = Color(0x99FFFFFF);
  static const Color white70 = Color(0xB3FFFFFF);
  static const Color black12 = Color(0x1F000000);
  static const Color black26 = Color(0x42000000);
  static const Color black38 = Color(0x61000000);
  static const Color black45 = Color(0x73000000);
  static const Color black54 = Color(0x8A000000);
  static const Color black87 = Color(0xDD000000);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [brandPrimary, brandLight],
  );

  static const LinearGradient surfaceGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [backgroundSecondary, backgroundPrimary],
  );

  static const LinearGradient mediaOverlayGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [transparent, overlayDark],
  );

  // Compatibility aliases for existing imports while this file remains the
  // single source of truth.
  static const Color primary = brandPrimary;
  static const Color secondary = accentAmber;
  static const Color background = backgroundPrimary;
  static const Color surface = backgroundTertiary;
  static const Color surfaceVariant = surfaceElevated;
  static const Color onBackground = textPrimary;
  static const Color onSurface = textSecondary;
  static const Color muted = textSecondary;
  static const Color error = accentRed;
  static const Color success = accentGreen;
  static const Color warning = accentAmber;
  static const Color border = borderSubtle;
  static const Color divider = borderSubtle;
  static const Color gradientStart = brandPrimary;
  static const Color gradientEnd = brandLight;
  static const Color orange = accentAmber;
  static const Color amber = accentGold;
  static const Color green = accentGreen;
  static const Color lightGreen = accentGreen;
}

class AppTextStyles {
  AppTextStyles._();

  static TextStyle _base(
    double size,
    FontWeight weight, {
    Color color = AppColors.textPrimary,
    double height = 1.35,
  }) {
    return GoogleFonts.inter(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: height,
      letterSpacing: 0,
    );
  }

  static TextStyle get displayLarge => _base(32, FontWeight.w700, height: 1.2);
  static TextStyle get displayMedium =>
      _base(24, FontWeight.w700, height: 1.25);
  static TextStyle get headingLarge => _base(22, FontWeight.w700, height: 1.25);
  static TextStyle get headingMedium => _base(20, FontWeight.w600, height: 1.3);
  static TextStyle get headingSmall => _base(18, FontWeight.w600, height: 1.35);
  static TextStyle get titleLarge => _base(20, FontWeight.w600, height: 1.3);
  static TextStyle get titleMedium => _base(17, FontWeight.w600, height: 1.35);
  static TextStyle get titleSmall => _base(15, FontWeight.w600, height: 1.4);
  static TextStyle get bodyLarge =>
      _base(15, FontWeight.w400, color: AppColors.textPrimary, height: 1.5);
  static TextStyle get bodyMedium =>
      _base(14, FontWeight.w400, color: AppColors.textPrimary, height: 1.5);
  static TextStyle get bodySmall =>
      _base(13, FontWeight.w400, color: AppColors.textSecondary, height: 1.5);
  static TextStyle get labelLarge => _base(13, FontWeight.w500, height: 1.4);
  static TextStyle get labelMedium =>
      _base(12, FontWeight.w500, color: AppColors.textSecondary, height: 1.4);
  static TextStyle get labelSmall =>
      _base(11, FontWeight.w500, color: AppColors.textTertiary, height: 1.3);
  static TextStyle get caption =>
      _base(11, FontWeight.w400, color: AppColors.textTertiary, height: 1.4);
  static TextStyle get button =>
      labelLarge.copyWith(fontWeight: FontWeight.w600);
  static TextStyle get link =>
      _base(14, FontWeight.w500, color: AppColors.brandLight, height: 1.4);
}

class AppSpacing {
  AppSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double twoXl = 24;
  static const double threeXl = 32;
  static const double fourXl = 48;
  static const double xxl = twoXl;
  static const double xxxl = threeXl;

  static const EdgeInsets screen =
      EdgeInsets.symmetric(horizontal: lg, vertical: md);
  static const EdgeInsets card =
      EdgeInsets.symmetric(horizontal: lg, vertical: md);
  static const EdgeInsets chip =
      EdgeInsets.symmetric(horizontal: md, vertical: sm);
}

class AppRadii {
  AppRadii._();

  static const double sm = 6;
  static const double md = 10;
  static const double lg = 14;
  static const double xl = 20;
  static const double fullValue = 999;
  static const double xs = sm;
  static const double pillValue = fullValue;

  static const BorderRadius small = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius medium = BorderRadius.all(Radius.circular(md));
  static const BorderRadius large = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius extraLarge = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius full = BorderRadius.all(Radius.circular(fullValue));
  static const BorderRadius pill = full;
}

class AppShadows {
  AppShadows._();

  // Layered, low-opacity shadows read as "lifted" rather than "drop-shadowed"
  // — a soft ambient pass plus a tighter key shadow for definition.
  static List<BoxShadow> get card => [
        BoxShadow(
          color: AppColors.black.withValues(alpha: 0.18),
          blurRadius: 16,
          offset: const Offset(0, 6),
        ),
        BoxShadow(
          color: AppColors.black.withValues(alpha: 0.12),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ];

  static List<BoxShadow> get modal => [
        BoxShadow(
          color: AppColors.black.withValues(alpha: 0.45),
          blurRadius: 32,
          offset: const Offset(0, 12),
        ),
        BoxShadow(
          color: AppColors.black.withValues(alpha: 0.25),
          blurRadius: 8,
          offset: const Offset(0, 2),
        ),
      ];

  // Restrained accent glow — present enough to feel premium, not neon.
  static List<BoxShadow> get glow => [
        BoxShadow(
          color: AppColors.brandPrimary.withValues(alpha: 0.28),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

  static List<BoxShadow> get subtle => card;
}

class AppIconSizes {
  AppIconSizes._();

  static const double xs = 16;
  static const double sm = 20;
  static const double md = 24;
  static const double lg = 28;
  static const double xl = 32;
  static const double appBar = 22;
  static const double navCreate = 22;
  static const double navInactive = 24;
  static const double navActive = 26;
}

class AppTheme {
  AppTheme._();

  static ThemeData get darkTheme {
    final textTheme = TextTheme(
      displayLarge: AppTextStyles.displayLarge,
      displayMedium: AppTextStyles.displayMedium,
      headlineLarge: AppTextStyles.headingLarge,
      headlineMedium: AppTextStyles.headingMedium,
      headlineSmall: AppTextStyles.headingSmall,
      titleLarge: AppTextStyles.titleLarge,
      titleMedium: AppTextStyles.titleMedium,
      titleSmall: AppTextStyles.titleSmall,
      bodyLarge: AppTextStyles.bodyLarge,
      bodyMedium: AppTextStyles.bodyMedium,
      bodySmall: AppTextStyles.bodySmall,
      labelLarge: AppTextStyles.labelLarge,
      labelMedium: AppTextStyles.labelMedium,
      labelSmall: AppTextStyles.labelSmall,
    );

    final base = ThemeData.dark(useMaterial3: true);
    return base.copyWith(
      scaffoldBackgroundColor: AppColors.backgroundPrimary,
      colorScheme: const ColorScheme.dark(
        brightness: Brightness.dark,
        primary: AppColors.brandPrimary,
        secondary: AppColors.accentAmber,
        surface: AppColors.backgroundTertiary,
        error: AppColors.accentRed,
        onPrimary: AppColors.white,
        onSecondary: AppColors.white,
        onSurface: AppColors.textPrimary,
        onError: AppColors.white,
      ),
      textTheme: textTheme,
      primaryTextTheme: textTheme,
      dividerColor: AppColors.borderSubtle,
      splashFactory: InkSparkle.splashFactory,
      visualDensity: VisualDensity.standard,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.backgroundPrimary,
        foregroundColor: AppColors.textPrimary,
        surfaceTintColor: AppColors.transparent,
        elevation: 0,
        centerTitle: true,
        titleTextStyle: AppTextStyles.titleLarge,
        iconTheme: const IconThemeData(
          color: AppColors.textPrimary,
          size: AppIconSizes.appBar,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: AppColors.backgroundSecondary,
        surfaceTintColor: AppColors.transparent,
        modalBackgroundColor: AppColors.backgroundSecondary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      iconTheme: const IconThemeData(
        color: AppColors.textPrimary,
        size: AppIconSizes.md,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.backgroundSecondary,
        hintStyle: AppTextStyles.bodyMedium.copyWith(
          color: AppColors.textTertiary,
        ),
        labelStyle: AppTextStyles.labelMedium,
        errorStyle: AppTextStyles.bodySmall.copyWith(
          color: AppColors.accentRed,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        border: _inputBorder(AppColors.borderSubtle),
        enabledBorder: _inputBorder(AppColors.borderSubtle),
        focusedBorder: _inputBorder(AppColors.brandPrimary, width: 1.5),
        errorBorder: _inputBorder(AppColors.accentRed),
        focusedErrorBorder: _inputBorder(AppColors.accentRed, width: 1.5),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: AppColors.backgroundSecondary,
        selectedColor: AppColors.brandSurface,
        disabledColor: AppColors.backgroundTertiary,
        side: const BorderSide(color: AppColors.borderSubtle),
        labelStyle: AppTextStyles.labelMedium,
        secondaryLabelStyle:
            AppTextStyles.labelMedium.copyWith(color: AppColors.brandLight),
        padding: AppSpacing.chip,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.pill),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: AppColors.borderSubtle,
        indicatorColor: AppColors.brandPrimary,
        labelColor: AppColors.textPrimary,
        unselectedLabelColor: AppColors.textTertiary,
        labelStyle: AppTextStyles.labelLarge,
        unselectedLabelStyle: AppTextStyles.labelLarge,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceElevated,
        contentTextStyle: AppTextStyles.bodyMedium.copyWith(
          color: AppColors.textPrimary,
        ),
        behavior: SnackBarBehavior.floating,
        shape: const RoundedRectangleBorder(borderRadius: AppRadii.medium),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: AppColors.textSecondary,
        textColor: AppColors.textPrimary,
        titleTextStyle: AppTextStyles.titleMedium,
        subtitleTextStyle: AppTextStyles.bodySmall,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      ),
    );
  }

  static OutlineInputBorder _inputBorder(Color color, {double width = 1}) {
    return OutlineInputBorder(
      borderRadius: AppRadii.medium,
      borderSide: BorderSide(color: color, width: width),
    );
  }
}
