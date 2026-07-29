import 'package:flutter/material.dart';

class AppColors {
  // Primary brand colors from Tic-Tac logo
  static const Color primaryGreen = Color(0xFF0E6B2D);
  static const Color darkGreen = Color(0xFF0B561F);
  static const Color lightGreen = Color(0xFF1A8A3A);
  static const Color accentOrange = Color(0xFFFF5733);
  static const Color accentOrangeLight = Color(0xFFFF7043);

  // UI Colors
  static const Color background = Color(0xFFF5F5F5);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color textPrimary = Color(0xFF1A1A1A);
  static const Color textSecondary = Color(0xFF666666);
  static const Color textLight = Color(0xFF999999);
  static const Color divider = Color(0xFFE0E0E0);
  static const Color inputBorder = Color(0xFFDDDDDD);

  // Badge Colors
  static const Color badgeVerified = Color(0xFF1976D2);
  static const Color badgeUrgent = Color(0xFFE53935);
  static const Color badgeTopAd = Color(0xFFFF8F00);
  static const Color badgeOnline = Color(0xFF43A047);

  // Category colors
  static const Color catAuto = Color(0xFF1565C0);
  static const Color catProperty = Color(0xFF6A1B9A);
  static const Color catJobs = Color(0xFF00838F);
  static const Color catElectronics = Color(0xFF1B5E20);
  static const Color catHome = Color(0xFFE65100);
  static const Color catFashion = Color(0xFFAD1457);
  static const Color catPets = Color(0xFF4E342E);
  static const Color catSports = Color(0xFF558B2F);
  static const Color catBaby = Color(0xFF0277BD);
  static const Color catServices = Color(0xFF37474F);
}

class AppTheme {
  static ThemeData get theme {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.primaryGreen,
        primary: AppColors.primaryGreen,
        secondary: AppColors.accentOrange,
        surface: AppColors.cardBackground,
      ),
      scaffoldBackgroundColor: AppColors.background,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.primaryGreen,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.accentOrange,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: AppColors.cardBackground,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
        shadowColor: Colors.black.withValues(alpha: 0.08),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.primaryGreen, width: 2),
        ),
      ),
    );
  }
}
