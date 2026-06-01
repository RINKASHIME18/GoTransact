import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';

class AppTheme {
  // 1. MAIN COLORS
  static const Color background = Color(0xFF0B0E11); // Deep Charcoal / Midnight Blue
  static const Color surface = Color(0xFF12161A);
  static const Color cardBackground = Color(0xFF161A22);
  static const Color primary = Color(0xFF00E5FF); // Electric Cyan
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

  // 4. RADAR & CHAT PREMIUM TOKENS
  static const Color radarOuterCircle = Color(0x66009688);
  static const Color radarMiddleCircle = Color(0x44F44336);
  static const Color radarInnerCircle = Color(0xFF000000);

  // Chat Gradients & Surfaces
  static const LinearGradient chatSenderGradient = LinearGradient(
    colors: [Color(0xFF00E5FF), Color(0xFF0088CC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const Color chatReceiverColor = Color(0xFF2D3548);
  static const Color glassSurface = Color(0x1AFFFFFF); // Frost effect

  static ThemeData darkTheme(BuildContext context) {
    Responsive.init(context);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: background,

      colorScheme: const ColorScheme.dark(
        primary: primary,
        surface: surface,
        onSurface: textPrimary,
        onPrimary: Colors.black,
      ),

      appBarTheme: AppBarTheme(
        backgroundColor: background,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22.sp,
          fontWeight: FontWeight.bold,
          color: primary,
        ),
        iconTheme: const IconThemeData(color: textPrimary),
      ),

      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: const Color(0xFF1E263D).withOpacity(0.5),
        contentPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 16.h),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.05)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: BorderSide(color: Colors.white.withOpacity(0.05)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: const BorderSide(color: primary, width: 1.5),
        ),
        hintStyle: GoogleFonts.inter(color: Colors.white38, fontSize: 13.sp),
        labelStyle: GoogleFonts.inter(color: Colors.white70),
      ),

      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 24.w),
          elevation: 2,
          shadowColor: primary.withOpacity(0.3),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25.w),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 16.sp,
            letterSpacing: 0.5,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: textPrimary,
          padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 24.w),
          side: BorderSide(color: Colors.white.withOpacity(0.1)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25.w),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 16.sp,
            letterSpacing: 0.5,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primary,
          padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: 14.sp,
          ),
        ),
      ),

      textTheme: GoogleFonts.interTextTheme(
        TextTheme(
          displayLarge: TextStyle(
              fontSize: 32.sp, fontWeight: FontWeight.bold, color: textPrimary),
          titleLarge: TextStyle(
              fontSize: 20.sp, fontWeight: FontWeight.bold, color: textPrimary),
          bodyLarge: TextStyle(fontSize: 16.sp, color: textPrimary),
          bodyMedium: TextStyle(fontSize: 14.sp, color: textSecondary),
        ),
      ),

      cardTheme: CardThemeData(
        color: cardBackground,
        elevation: 0,
        margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.w),
          side: const BorderSide(color: border, width: 1),
        ),
      ),

      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: background,
        selectedItemColor: Colors.white,
        unselectedItemColor: textSecondary,
        selectedLabelStyle: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold),
        unselectedLabelStyle: TextStyle(fontSize: 12.sp),
        type: BottomNavigationBarType.fixed,
      ),

      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.black,
      ),
    );
  }

  static ThemeData lightTheme(BuildContext context) {
    Responsive.init(context);
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: backgroundLight,
      colorScheme: const ColorScheme.light(
        primary: primaryLight,
        surface: surfaceLight,
        onSurface: textPrimaryLight,
        onPrimary: Colors.white,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: backgroundLight,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontSize: 22.sp,
          fontWeight: FontWeight.bold,
          color: primaryLight,
        ),
        iconTheme: const IconThemeData(color: textPrimaryLight),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 16.h),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: const BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: const BorderSide(color: borderLight),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(25.w),
          borderSide: const BorderSide(color: primaryLight, width: 1.5),
        ),
        hintStyle: GoogleFonts.inter(color: textSecondaryLight, fontSize: 13.sp),
        labelStyle: GoogleFonts.inter(color: textPrimaryLight),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryLight,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 24.w),
          elevation: 4,
          shadowColor: primaryLight.withOpacity(0.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25.w),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 16.sp,
            letterSpacing: 0.5,
          ),
        ),
      ),

      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primaryLight,
          padding: EdgeInsets.symmetric(vertical: 16.h, horizontal: 24.w),
          side: const BorderSide(color: borderLight),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25.w),
          ),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.bold,
            fontSize: 16.sp,
            letterSpacing: 0.5,
          ),
        ),
      ),

      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: primaryLight,
          padding: EdgeInsets.symmetric(vertical: 12.h, horizontal: 16.w),
          textStyle: GoogleFonts.inter(
            fontWeight: FontWeight.w600,
            fontSize: 14.sp,
          ),
        ),
      ),
      textTheme: GoogleFonts.interTextTheme(
        TextTheme(
          displayLarge: TextStyle(
              fontSize: 32.sp, fontWeight: FontWeight.bold, color: textPrimaryLight),
          titleLarge: TextStyle(
              fontSize: 20.sp, fontWeight: FontWeight.bold, color: textPrimaryLight),
          bodyLarge: TextStyle(fontSize: 16.sp, color: textPrimaryLight),
          bodyMedium: TextStyle(fontSize: 14.sp, color: textSecondaryLight),
        ),
      ),
      cardTheme: CardThemeData(
        color: cardBackgroundLight,
        elevation: 2,
        shadowColor: Colors.black12,
        margin: EdgeInsets.symmetric(horizontal: 16.w, vertical: 8.h),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20.w),
          side: const BorderSide(color: borderLight, width: 1),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: surfaceLight,
        selectedItemColor: primaryLight,
        unselectedItemColor: textSecondaryLight,
        selectedLabelStyle: TextStyle(fontSize: 12.sp, fontWeight: FontWeight.bold),
        unselectedLabelStyle: TextStyle(fontSize: 12.sp),
        type: BottomNavigationBarType.fixed,
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primaryLight,
        foregroundColor: Colors.white,
      ),
    );
  }
}
