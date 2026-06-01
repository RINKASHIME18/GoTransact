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

class GeoTransactApp extends StatelessWidget {
  const GeoTransactApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Geotransact',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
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
    return Scaffold(
      body: _screens[_selectedIndex],
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Future.delayed(const Duration(milliseconds: 50), () {
            if (context.mounted) _showCreatePostSheet(context);
          });
        },
        backgroundColor: const Color(0xFF0091D5),
        child: const Icon(Icons.add_rounded, size: 32, color: Colors.white),
      ),

      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        padding: EdgeInsets.zero,
        height: 60,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildNavItem(Icons.home_outlined, Icons.home_rounded, 'Home', 0),
            _buildNavItem(Icons.map_outlined, Icons.map_rounded, 'Radar', 1),
            const SizedBox(width: 40), // Space for FAB
            _buildNavItem(Icons.chat_bubble_outline_rounded, Icons.chat_bubble_rounded, 'Chat', 2),
            _buildNavItem(Icons.person_outline_rounded, Icons.person_rounded, 'Profile', 3),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem(IconData outlineIcon, IconData selectedIcon, String label, int index) {
    final bool isSelected = _selectedIndex == index;
    return InkWell(
      onTap: () => setState(() => _selectedIndex = index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isSelected ? selectedIcon : outlineIcon,
            color: isSelected ? const Color(0xFF0091D5) : Colors.grey,
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isSelected ? const Color(0xFF0091D5) : Colors.grey,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }
}
