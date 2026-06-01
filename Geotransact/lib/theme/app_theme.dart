import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppTheme {
  // 1. MAIN COLORS (Base sa screenshots)
  static const Color background = Color(0xFF0A0E1A);
  static const Color surface = Color(0xFF151B2D);
  static const Color cardBackground = Color(0xFF1E263D);
  static const Color primary = Color(0xFF0091D5); // Blue
  static const Color primaryLight = Color(0xFF0091D5); // Blue for light mode
  static const Color textPrimary = Colors.white;
  static const Color textSecondary = Color(0xFF8E99B3);
  static const Color border = Color(0xFF252D48);

  // LIGHT MODE COLORS
  static const Color backgroundLight = Color(0xFFF8F9FE);
  static const Color surfaceLight = Colors.white;
  static const Color cardBackgroundLight = Colors.white;
  static const Color textPrimaryLight = Color(0xFF1A1F36);
  static const Color textSecondaryLight = Color(0xFF697386);
  static const Color borderLight = Color(0xFFE3E8EE);

  // 2. CHAT & HISTORY COLORS
  static const Color chatBubble = Color(0xFF3B8E7C); // Teal green
  static const Color swapTint = Color(0xFF2C3218); // Olive green
  static const Color saleTint = Color(0xFF122435); // Dark blue
  static const Color saleBlue = Color(0xFF2979FF);

  // 3. PROFILE COLORS
  static const Color profileGradientStart = Color(0xFF1A0B2E);
  static const Color profileGradientEnd = Color(0xFF0A0E1A);
  static const Color statBoxBackground = Color(0xFF1E263D);

  // 4. RADAR COLORS
  static const Color radarOuterCircle = Color(0x66009688);
  static const Color radarMiddleCircle = Color(0x44F44336);
  static const Color radarInnerCircle = Color(0xFF000000);

  static ThemeData darkTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,

    colorScheme: const ColorScheme.dark(
      primary: primary,
      surface: surface,
      onSurface: textPrimary,
      onPrimary: Colors.black,
    ),

    // Header style para sa "Geotransact"
    appBarTheme: const AppBarTheme(
      backgroundColor: background,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.bold,
        color: primary,
      ),
      iconTheme: IconThemeData(color: textPrimary),
    ),

    // Input Fields para sa Login at Register
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: const Color(0xFF2D3548).withValues(alpha: 0.6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: BorderSide.none,
      ),
      hintStyle: const TextStyle(color: Colors.white54, fontSize: 13),
    ),

    // Buttons style
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF0A0E1A),
        foregroundColor: primary,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25),
        ),
        side: const BorderSide(color: Colors.white10),
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
    ),

    textTheme: GoogleFonts.outfitTextTheme(
      const TextTheme(
        displayLarge: TextStyle(
            fontSize: 32, fontWeight: FontWeight.bold, color: textPrimary),
        titleLarge: TextStyle(
            fontSize: 20, fontWeight: FontWeight.bold, color: textPrimary),
        bodyLarge: TextStyle(fontSize: 16, color: textPrimary),
        bodyMedium: TextStyle(fontSize: 14, color: textSecondary),
      ),
    ),

    // Style para sa Feed at List Items
    cardTheme: CardThemeData(
      color: cardBackground,
      elevation: 0,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: border, width: 1),
      ),
    ),

    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: background,
      selectedItemColor: Colors.white,
      unselectedItemColor: textSecondary,
      selectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      unselectedLabelStyle: TextStyle(fontSize: 12),
      type: BottomNavigationBarType.fixed,
    ),

    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: Colors.black,
    ),
  );

  static ThemeData lightTheme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    scaffoldBackgroundColor: backgroundLight,
    colorScheme: const ColorScheme.light(
      primary: primaryLight,
      surface: surfaceLight,
      onSurface: textPrimaryLight,
      onPrimary: Colors.white,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: backgroundLight,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 22,
        fontWeight: FontWeight.bold,
        color: primaryLight,
      ),
      iconTheme: IconThemeData(color: textPrimaryLight),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: borderLight),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(22),
        borderSide: const BorderSide(color: borderLight),
      ),
      hintStyle: const TextStyle(color: textSecondaryLight, fontSize: 13),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: primaryLight,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(vertical: 12),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(25),
        ),
        textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
      ),
    ),
    textTheme: GoogleFonts.outfitTextTheme(
      const TextTheme(
        displayLarge: TextStyle(
            fontSize: 32, fontWeight: FontWeight.bold, color: textPrimaryLight),
        titleLarge: TextStyle(
            fontSize: 20, fontWeight: FontWeight.bold, color: textPrimaryLight),
        bodyLarge: TextStyle(fontSize: 16, color: textPrimaryLight),
        bodyMedium: TextStyle(fontSize: 14, color: textSecondaryLight),
      ),
    ),
    cardTheme: CardThemeData(
      color: cardBackgroundLight,
      elevation: 2,
      shadowColor: Colors.black12,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: borderLight, width: 1),
      ),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: surfaceLight,
      selectedItemColor: primaryLight,
      unselectedItemColor: textSecondaryLight,
      selectedLabelStyle: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
      unselectedLabelStyle: TextStyle(fontSize: 12),
      type: BottomNavigationBarType.fixed,
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: primaryLight,
      foregroundColor: Colors.white,
    ),
  );
}
