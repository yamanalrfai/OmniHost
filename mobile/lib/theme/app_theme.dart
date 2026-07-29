import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// OmniHost's palette is a narrative, not a decoration:
/// near-black "server room" ink, a warm amber "signal" that stands for
/// your own self-hosted apps coming online, and a cool slate blue kept
/// strictly for muted / legacy references (the old "big tech cloud").
/// Green is reserved only for a container that is actually running.
class AppColors {
  AppColors._();

  static const ink = Color(0xFF0A0C0F);
  static const surface = Color(0xFF13161B);
  static const surfaceHigh = Color(0xFF1A1F26);
  static const hairline = Color(0xFF262B33);

  static const textPrimary = Color(0xFFEDEFF3);
  static const textSecondary = Color(0xFF9098A3);
  static const textTertiary = Color(0xFF5B616B);

  static const amber = Color(0xFFE8A33D);
  static const amberDeep = Color(0xFFB5732A);
  static const amberSoft = Color(0x33E8A33D);

  static const success = Color(0xFF4ADE9C);
  static const error = Color(0xFFEF6461);
  static const slate = Color(0xFF5C7A99);
}

class AppTheme {
  AppTheme._();

  static ThemeData get dark {
    final base = ThemeData.dark(useMaterial3: true);
    final display = GoogleFonts.spaceGroteskTextTheme(base.textTheme);
    final body = GoogleFonts.interTextTheme(base.textTheme);

    final textTheme = body.copyWith(
      displayLarge: display.displayLarge?.copyWith(color: AppColors.textPrimary),
      displayMedium: display.displayMedium?.copyWith(color: AppColors.textPrimary),
      displaySmall: display.displaySmall?.copyWith(color: AppColors.textPrimary),
      headlineLarge: display.headlineLarge?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
      headlineMedium: display.headlineMedium?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
      headlineSmall: display.headlineSmall?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w700),
      titleLarge: display.titleLarge?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
      titleMedium: display.titleMedium?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
      titleSmall: display.titleSmall?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
      bodyLarge: body.bodyLarge?.copyWith(color: AppColors.textPrimary, height: 1.45),
      bodyMedium: body.bodyMedium?.copyWith(color: AppColors.textSecondary, height: 1.4),
      bodySmall: body.bodySmall?.copyWith(color: AppColors.textTertiary),
      labelLarge: body.labelLarge?.copyWith(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
      labelMedium: body.labelMedium?.copyWith(color: AppColors.textSecondary),
      labelSmall: body.labelSmall?.copyWith(color: AppColors.textTertiary),
    );

    return base.copyWith(
      scaffoldBackgroundColor: AppColors.ink,
      colorScheme: base.colorScheme.copyWith(
        surface: AppColors.surface,
        primary: AppColors.amber,
        secondary: AppColors.slate,
        error: AppColors.error,
      ),
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
        iconTheme: const IconThemeData(color: AppColors.textPrimary),
      ),
      dividerColor: AppColors.hairline,
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        labelStyle: const TextStyle(color: AppColors.textSecondary),
        hintStyle: const TextStyle(color: AppColors.textTertiary),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.hairline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.hairline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.amber, width: 1.4),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.error, width: 1.4),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.amber,
          foregroundColor: AppColors.ink,
          disabledBackgroundColor: AppColors.surfaceHigh,
          disabledForegroundColor: AppColors.textTertiary,
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.spaceGrotesk(fontWeight: FontWeight.w600, fontSize: 15),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.textPrimary,
          side: const BorderSide(color: AppColors.hairline),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.surfaceHigh,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: AppColors.textPrimary),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.amberSoft,
        surfaceTintColor: Colors.transparent,
        labelTextStyle: WidgetStateProperty.all(
          GoogleFonts.inter(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
        ),
      ),
      iconTheme: const IconThemeData(color: AppColors.textSecondary),
    );
  }

  /// Utility face reserved for ports, IPs, image tags, and log lines —
  /// the vocabulary of a self-hosting tool reads naturally as monospace.
  static TextStyle mono({double size = 13, Color? color, FontWeight? weight}) {
    return GoogleFonts.jetBrainsMono(
      fontSize: size,
      color: color ?? AppColors.textSecondary,
      fontWeight: weight ?? FontWeight.w500,
      height: 1.5,
    );
  }
}
