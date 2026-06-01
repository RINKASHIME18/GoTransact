import 'package:flutter/material.dart';

class Responsive {
  static late MediaQueryData _mediaQueryData;
  static double screenWidth = 0;
  static double screenHeight = 0;
  static double devicePixelRatio = 0;
  static double statusBarHeight = 0;
  static double bottomBarHeight = 0;

  static const double mobileBreakpoint = 600.0;
  static const double tabletBreakpoint = 1024.0;

  static const double designWidth = 390.0;
  static const double designHeight = 844.0;

  static void init(BuildContext context) {
    _mediaQueryData = MediaQuery.of(context);
    screenWidth = _mediaQueryData.size.width;
    screenHeight = _mediaQueryData.size.height;
    devicePixelRatio = _mediaQueryData.devicePixelRatio;
    statusBarHeight = _mediaQueryData.padding.top;
    bottomBarHeight = _mediaQueryData.padding.bottom;
  }

  static bool isMobile(BuildContext context) =>
      MediaQuery.of(context).size.width < mobileBreakpoint;

  static bool isTablet(BuildContext context) =>
      MediaQuery.of(context).size.width >= mobileBreakpoint &&
      MediaQuery.of(context).size.width < tabletBreakpoint;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.of(context).size.width >= tabletBreakpoint;

  /// Scale based on screen width
  static double setWidth(num width) {
    // Cap scaling for large screens to prevent massive UI elements
    double scale = screenWidth / designWidth;
    if (screenWidth > mobileBreakpoint) {
      scale = mobileBreakpoint / designWidth; // Limit scaling to mobile size
    }
    return width * scale;
  }

  /// Scale based on screen height
  static double setHeight(num height) {
    double scale = screenHeight / designHeight;
    if (screenHeight > 900) {
      scale = 900 / designHeight;
    }
    return height * scale;
  }

  /// Scale font size based on screen width
  static double setSp(num fontSize) {
    double scale = screenWidth / designWidth;
    if (screenWidth > mobileBreakpoint) {
      scale = mobileBreakpoint / designWidth;
    }
    return fontSize * scale;
  }

  /// Get percentage of screen width
  static double screenWidthPct(double pct) => screenWidth * (pct / 100);

  /// Get percentage of screen height
  static double screenHeightPct(double pct) => screenHeight * (pct / 100);
}

class ResponsiveLayout extends StatelessWidget {
  final Widget mobile;
  final Widget? tablet;
  final Widget desktop;

  const ResponsiveLayout({
    super.key,
    required this.mobile,
    this.tablet,
    required this.desktop,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= Responsive.tabletBreakpoint) {
          return desktop;
        } else if (constraints.maxWidth >= Responsive.mobileBreakpoint) {
          return tablet ?? mobile;
        } else {
          return mobile;
        }
      },
    );
  }
}

extension ResponsiveNum on num {
  /// Responsive width
  double get w => Responsive.setWidth(this);

  /// Responsive height
  double get h => Responsive.setHeight(this);

  /// Responsive font size
  double get sp => Responsive.setSp(this);

  /// Screen width percentage
  double get wp => Responsive.screenWidthPct(this.toDouble());

  /// Screen height percentage
  double get hp => Responsive.screenHeightPct(this.toDouble());
}
