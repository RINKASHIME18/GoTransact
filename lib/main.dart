import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/screens/login_screen.dart';
import 'package:geotransact_habit_tracker/screens/register_screen.dart';
import 'package:geotransact_habit_tracker/screens/home_screen.dart';
import 'package:geotransact_habit_tracker/screens/map_screen.dart';
import 'package:geotransact_habit_tracker/screens/chat_screen.dart';
import 'package:geotransact_habit_tracker/screens/profile_screen.dart';
import 'package:geotransact_habit_tracker/screens/admin_dashboard_screen.dart';
import 'package:geotransact_habit_tracker/widgets/create_post_sheet.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/utils/permission_utils.dart';
import 'package:geotransact_habit_tracker/screens/settings_screen.dart';
import 'package:geotransact_habit_tracker/theme/theme_provider.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:geotransact_habit_tracker/providers/language_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://sacszfthnvhzueflvtsz.supabase.co',
    anonKey: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InNhY3N6ZnRobnZoenVlZmx2dHN6Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3NzI0NjQ3NTYsImV4cCI6MjA4ODA0MDc1Nn0.4HrmdPKBCu1OJXMA0wQ2DQZfVjq1awEIsHmPKk40sSM',
  );

  runApp(
    const ProviderScope(
      child: GeoTransactApp(),
    ),
  );
}

class GeoTransactApp extends ConsumerWidget {
  const GeoTransactApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(themeProvider);
    final locale = ref.watch(languageProvider);

    return MaterialApp(
      title: 'Geotransact',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(context),
      darkTheme: AppTheme.darkTheme(context),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [
        Locale('en', ''),
        Locale('tl', ''), // Tagalog / Filipino
      ],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        Responsive.init(context);
        return child!;
      },
      home: const LoginScreen(),
      routes: {
        '/login': (context) => const LoginScreen(),
        '/register': (context) => const RegisterScreen(),
        '/main': (context) => const MainNavigationWrapper(),
        '/admin': (context) => const AdminDashboardScreen(),
        '/settings': (context) => const SettingsScreen(),
      },
    );
  }
}

class MainNavigationWrapper extends StatefulWidget {
  const MainNavigationWrapper({super.key});

  @override
  State<MainNavigationWrapper> createState() => _MainNavigationWrapperState();
}

class _MainNavigationWrapperState extends State<MainNavigationWrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PermissionUtils.requestAppPermissions();
    });
  }

  int _selectedIndex = 0;
  final List<Widget> _screens = [
    const HomeScreen(),
    const MapScreen(),
    const ChatScreen(),
    const ProfileScreen(),
  ];

  void _showCreatePostSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const CreatePostSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDesktop = Responsive.isDesktop(context);
    final bool isTablet = Responsive.isTablet(context);
    final bool isLargeScreen = isDesktop || isTablet;

    return Scaffold(
      body: Row(
        children: [
          if (isLargeScreen)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) => setState(() => _selectedIndex = index),
              backgroundColor: Theme.of(context).brightness == Brightness.dark
                  ? AppTheme.surface
                  : Colors.white,
              labelType: NavigationRailLabelType.all,
              selectedIconTheme: const IconThemeData(color: Color(0xFF0091D5)),
              unselectedIconTheme: IconThemeData(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white54
                    : Colors.grey,
              ),
              selectedLabelTextStyle: GoogleFonts.outfit(
                color: const Color(0xFF0091D5),
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
              unselectedLabelTextStyle: GoogleFonts.outfit(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white38
                    : Colors.grey,
                fontSize: 12,
              ),
              leading: Column(
                children: [
                  const SizedBox(height: 20),
                  Image.asset('assets/images/Logo.png', height: 40),
                  const SizedBox(height: 20),
                  FloatingActionButton(
                    onPressed: () => _showCreatePostSheet(context),
                    backgroundColor: const Color(0xFF0091D5),
                    mini: true,
                    child: const Icon(Icons.add_rounded, color: Colors.white),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: Text('Home'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.map_outlined),
                  selectedIcon: Icon(Icons.map_rounded),
                  label: Text('Radar'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.chat_bubble_outline_rounded),
                  selectedIcon: Icon(Icons.chat_bubble_rounded),
                  label: Text('Chat'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: Text('Profile'),
                ),
              ],
            ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: isDesktop ? 1200 : (isTablet ? 800 : double.infinity),
                ),
                child: _screens[_selectedIndex],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: isLargeScreen 
        ? null 
        : FloatingActionButton(
            onPressed: () {
              Future.delayed(const Duration(milliseconds: 50), () {
                if (context.mounted) _showCreatePostSheet(context);
              });
            },
            backgroundColor: const Color(0xFF0091D5),
            child: const Icon(Icons.add_rounded, size: 32, color: Colors.white),
          ),
      extendBody: true,
      bottomNavigationBar: isLargeScreen 
        ? null 
        : Container(
            margin: EdgeInsets.fromLTRB(20.w, 0, 20.w, 24.h),
                  height: 84.h.clamp(64.0, 90.0),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white.withOpacity(0.08)
                  : Colors.white.withOpacity(0.8),
              borderRadius: BorderRadius.circular(30.w),
              border: Border.all(
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white.withOpacity(0.1)
                    : Colors.white.withOpacity(0.3),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(30.w),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildNavItem(Icons.home_outlined, Icons.home_rounded, 'Home', 0),
                    _buildNavItem(Icons.map_outlined, Icons.map_rounded, 'Radar', 1),
                    SizedBox(width: 40.w),
                    _buildNavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chat', 2),
                    _buildNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile', 3),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  Widget _buildNavItem(IconData outlineIcon, IconData selectedIcon, String label, int index) {
    final bool isSelected = _selectedIndex == index;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedIndex = index),
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: EdgeInsets.all(8.w),
              decoration: BoxDecoration(
                color: isSelected 
                    ? const Color(0xFF0091D5).withOpacity(0.1)
                    : Colors.transparent,
                shape: BoxShape.circle,
              ),
              child: Icon(
                isSelected ? selectedIcon : outlineIcon,
                color: isSelected 
                    ? const Color(0xFF0091D5) 
                    : (isDark ? Colors.white54 : Colors.grey),
                size: isSelected ? 24.sp : 22.sp,
              ),
            ),
            SizedBox(height: 2.h),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 10.sp,
                color: isSelected 
                    ? const Color(0xFF0091D5) 
                    : (isDark ? Colors.white38 : Colors.grey),
                fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
