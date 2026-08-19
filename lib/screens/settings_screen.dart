import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/theme/theme_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/providers/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:geotransact_habit_tracker/providers/language_provider.dart';
import 'package:geotransact_habit_tracker/screens/id_verification_screen.dart';
import 'package:geotransact_habit_tracker/screens/phone_verification_screen.dart';
import 'package:geotransact_habit_tracker/screens/f2f_verification_screen.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final supabase = Supabase.instance.client;

  bool _isIdVerified = false;
  bool _idStatusLoaded = false;

  bool _isPhoneVerified = false;
  String _phone = '';
  bool _isF2fVerified = false;

  @override
  void initState() {
    super.initState();
    _loadIdVerificationStatus();
  }

  Future<void> _loadIdVerificationStatus() async {
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;
      final data = await supabase
          .from('users')
          .select('is_id_verified, is_phone_verified, is_f2f_verified, phone')
          .eq('id', user.id)
          .maybeSingle();
      if (!mounted) return;
      setState(() {
        _isIdVerified = data?['is_id_verified'] == true;
        _isPhoneVerified = data?['is_phone_verified'] == true;
        _isF2fVerified = data?['is_f2f_verified'] == true;
        _phone = data?['phone'] ?? '';
        _idStatusLoaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _idStatusLoaded = true);
    }
  }

  Future<void> _openIdVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const IdVerificationScreen()),
    );
    _loadIdVerificationStatus();
  }

  Future<void> _openPhoneVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const PhoneVerificationScreen()),
    );
    _loadIdVerificationStatus();
  }

  Future<void> _openF2fVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const F2fVerificationScreen()),
    );
    _loadIdVerificationStatus();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeProvider);
    final isDarkMode = themeMode == ThemeMode.dark;
    final user = supabase.auth.currentUser;

    return Scaffold(
      backgroundColor: isDarkMode ? AppTheme.background : const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: isDarkMode ? AppTheme.background : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: isDarkMode ? Colors.white70 : Colors.black54),
          onPressed: () {
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: Text(
          L10n.translate(context, en: 'System Configuration', tl: 'Konpigurasyon ng System'),
          style: GoogleFonts.outfit(
            color: isDarkMode ? Colors.white : const Color(0xFF00384D),
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            _buildCategoryHeader(L10n.translate(context, en: 'Account & Security', tl: 'Account at Seguridad'), Icons.security_rounded, isDarkMode),
            _buildSectionContainer(
              isDarkMode: isDarkMode,
              children: [
                _buildListTile(
                  'Email Verification', 
                  user?.emailConfirmedAt != null ? 'Account Verified' : 'Action Required: Unverified', 
                  user?.emailConfirmedAt != null ? Icons.verified_user_rounded : Icons.mark_email_unread_rounded, 
                  isDarkMode, 
                  trailing: true, 
                  onTap: _showEmailVerification
                ),
                _buildDivider(isDarkMode),
                _buildListTile(
                  'ID Verification',
                  !_idStatusLoaded
                      ? 'Checking…'
                      : (_isIdVerified
                          ? 'Verified — Philippine ID'
                          : 'Verify with a Philippine ID'),
                  Icons.badge_rounded,
                  isDarkMode,
                  trailing: true,
                  onTap: _openIdVerification,
                ),
                _buildDivider(isDarkMode),
                _buildListTile(
                  'Mobile Number',
                  _isPhoneVerified
                      ? 'Linked — $_phone'
                      : 'Not linked — add your phone',
                  Icons.phone_android_rounded,
                  isDarkMode,
                  trailing: true,
                  onTap: _openPhoneVerification,
                ),
                _buildDivider(isDarkMode),
                _buildListTile(
                  'Face-to-Face Verification',
                  _isF2fVerified ? 'Verified — met in person' : 'Complete a meetup to verify',
                  Icons.handshake_rounded,
                  isDarkMode,
                  trailing: true,
                  onTap: _openF2fVerification,
                ),
                _buildDivider(isDarkMode),
                _buildListTile('Password Management', 'Update your credentials', Icons.password_rounded, isDarkMode, trailing: true, onTap: _showPasswordManagement),
              ],
            ),
            const SizedBox(height: 32),
            
            _buildCategoryHeader(L10n.translate(context, en: 'Radar & Trading Preferences', tl: 'Radar at Kagustuhan sa Pag-trade'), Icons.radar_rounded, isDarkMode),
            _buildSectionContainer(
              isDarkMode: isDarkMode,
              children: [
                _buildListTile('Default Geofence Radius', 'Currently set to ${ref.watch(geofenceRadiusProvider).toInt()}km', Icons.my_location_rounded, isDarkMode, trailing: true, onTap: _showGeofenceRadius),
                _buildDivider(isDarkMode),
                _buildListTile('Notification Sensitivity', 'Alerts set to: ${ref.watch(notificationSensitivityProvider)}', Icons.notifications_active_rounded, isDarkMode, trailing: true, onTap: _showNotificationSensitivity),
              ],
            ),
            const SizedBox(height: 32),

            _buildCategoryHeader(L10n.translate(context, en: 'Safety & Privacy', tl: 'Kaligtasan at Privacy'), Icons.privacy_tip_rounded, isDarkMode),
            _buildSectionContainer(
              isDarkMode: isDarkMode,
              children: [
                _buildListTile('Blocked Users', 'Manage restricted profiles', Icons.block_rounded, isDarkMode, trailing: true, onTap: _showBlockedUsers),
                _buildDivider(isDarkMode),
                _buildListTile('Meetup Guidelines', 'Safe trading tips & rules', Icons.handshake_rounded, isDarkMode, trailing: true, onTap: _showMeetupGuidelines),
              ],
            ),
            const SizedBox(height: 32),

            _buildCategoryHeader(L10n.translate(context, en: 'Application Settings', tl: 'Mga Setting ng App'), Icons.settings_applications_rounded, isDarkMode),
            _buildSectionContainer(
              isDarkMode: isDarkMode,
              children: [
                ListTile(
                  leading: const Icon(Icons.dark_mode_rounded, color: AppTheme.primary),
                  title: Text('Dark Mode', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, color: isDarkMode ? Colors.white : Colors.black87)),
                  subtitle: Text('Switch between light and dark theme', style: GoogleFonts.outfit(fontSize: 12, color: isDarkMode ? Colors.white54 : Colors.black54)),
                  trailing: Switch(
                    value: isDarkMode,
                    onChanged: (val) {
                      ref.read(themeProvider.notifier).toggleTheme(val);
                    },
                    activeColor: AppTheme.primary,
                  ),
                ),
                _buildDivider(isDarkMode),
                _buildListTile(
                  L10n.language(context), 
                  ref.watch(languageProvider).languageCode == 'tl' ? 'Filipino (Tagalog)' : 'English', 
                  Icons.language_rounded, 
                  isDarkMode, 
                  trailing: true, 
                  onTap: _showLanguageSelection
                ),
                _buildDivider(isDarkMode),
                _buildListTile('Cache Management', 'Clear data to free up space', Icons.cleaning_services_rounded, isDarkMode, trailing: true, onTap: () => _showComingSoon('Cache Management')),
              ],
            ),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _showLanguageSelection() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentLocale = ref.read(languageProvider);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(currentLocale.languageCode == 'tl' ? 'Pumili ng Wika' : 'Select Language', 
              style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 24),
            _buildLanguageOption('English', 'en', currentLocale.languageCode == 'en', isDark),
            const SizedBox(height: 12),
            _buildLanguageOption('Filipino (Tagalog)', 'tl', currentLocale.languageCode == 'tl', isDark),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageOption(String label, String code, bool isSelected, bool isDark) {
    return GestureDetector(
      onTap: () {
        ref.read(languageProvider.notifier).setLanguage(code);
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(code == 'tl' ? 'Wika pinalitan sa Filipino' : 'Language changed to English'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: isSelected ? AppTheme.primary : Colors.transparent),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87))),
            if (isSelected) const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryHeader(String title, IconData icon, bool isDarkMode) {
    return Padding(
      padding: const EdgeInsets.only(left: 8, bottom: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: isDarkMode ? Colors.white70 : Colors.black54),
          const SizedBox(width: 8),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDarkMode ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionContainer({required bool isDarkMode, required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        color: isDarkMode ? AppTheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: isDarkMode ? Border.all(color: Colors.white10) : null,
        boxShadow: [
          if (!isDarkMode)
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildListTile(String title, String subtitle, IconData icon, bool isDarkMode, {bool trailing = false, VoidCallback? onTap}) {
    return ListTile(
      leading: Icon(icon, color: AppTheme.primary),
      title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.w600, color: isDarkMode ? Colors.white : Colors.black87)),
      subtitle: Text(subtitle, style: GoogleFonts.outfit(fontSize: 12, color: isDarkMode ? Colors.white54 : Colors.black54)),
      trailing: trailing ? Icon(Icons.arrow_forward_ios_rounded, size: 14, color: isDarkMode ? Colors.white38 : Colors.black38) : null,
      onTap: onTap,
    );
  }

  Widget _buildDivider(bool isDarkMode) {
    return Divider(height: 1, indent: 56, color: isDarkMode ? Colors.white10 : Colors.black.withOpacity(0.05));
  }

  void _showEmailVerification() {
    final user = supabase.auth.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final email = user?.email ?? '';

    if (email.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No email address found for your account.')),
      );
      return;
    }

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => _OtpVerificationDialog(
        email: email,
        isDark: isDark,
        onVerify: (otp) async {
          try {
            await supabase.auth.verifyOTP(
              email: email,
              token: otp,
              type: OtpType.email,
            );
            if (dialogContext.mounted) Navigator.pop(dialogContext);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('✅ Account successfully verified!'),
                  backgroundColor: Colors.green,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          } catch (e) {
            // Keep dialog open, show error
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('❌ Invalid or expired code. Please try again.'),
                  backgroundColor: Colors.red.shade700,
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
            rethrow; // so dialog resets _isVerifying to false
          }
        },
        onResend: () async {
          try {
            await supabase.auth.resend(type: OtpType.email, email: email);
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('📧 Verification code resent to your email.'),
                  behavior: SnackBarBehavior.floating,
                ),
              );
            }
          } catch (e) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Failed to resend code: $e')),
              );
            }
          }
        },
      ),
    );
  }

  void _showPasswordManagement() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final passController = TextEditingController();
    final confirmController = TextEditingController();
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) => Container(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: isDark ? AppTheme.surface : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Update Password', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              const SizedBox(height: 8),
              Text('Enter your new password below.', style: GoogleFonts.outfit(color: Colors.grey, fontSize: 14)),
              const SizedBox(height: 24),
              _buildTextField('New Password', passController, isDark, isPassword: true),
              const SizedBox(height: 16),
              _buildTextField('Confirm Password', confirmController, isDark, isPassword: true),
              const SizedBox(height: 32),
              SizedBox(
                width: double.infinity,
                height: 54,
                child: ElevatedButton(
                  onPressed: isSaving ? null : () async {
                    if (passController.text != confirmController.text) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Passwords do not match!')));
                      return;
                    }
                    if (passController.text.length < 6) {
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password must be at least 6 characters.')));
                      return;
                    }
                    setSheetState(() => isSaving = true);
                    try {
                      await supabase.auth.updateUser(UserAttributes(password: passController.text));
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('✅ Password updated successfully!'), backgroundColor: Colors.green));
                      }
                    } catch (e) {
                      setSheetState(() => isSaving = false);
                      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                  child: isSaving 
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text('Save New Password', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showGeofenceRadius() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentRadius = ref.read(geofenceRadiusProvider);
    final List<double> options = [1, 2, 5, 10];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Default Geofence Radius', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 8),
            Text('Set the search radius for new item notifications.', style: GoogleFonts.outfit(color: Colors.grey, fontSize: 14)),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: options.map((r) {
                final isSelected = currentRadius == r;
                return GestureDetector(
                  onTap: () {
                    ref.read(geofenceRadiusProvider.notifier).setRadius(r);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Radius set to ${r.toInt()}km')));
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary : (isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05)),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text('${r.toInt()}km', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: isSelected ? Colors.white : (isDark ? Colors.white70 : Colors.black87))),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _showNotificationSensitivity() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final current = ref.read(notificationSensitivityProvider);
    final options = ['Low', 'Medium', 'High'];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Notification Sensitivity', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 24),
            ...options.map((opt) => ListTile(
              title: Text(opt, style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87)),
              trailing: current == opt ? const Icon(Icons.check_circle_rounded, color: AppTheme.primary) : null,
              onTap: () {
                ref.read(notificationSensitivityProvider.notifier).setSensitivity(opt);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sensitivity set to $opt')));
              },
            )),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  void _showBlockedUsers() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Navigator.push(context, MaterialPageRoute(
      builder: (context) => _BlockedUsersScreen(isDark: isDark),
    ));
  }

  void _showMeetupGuidelines() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Navigator.push(context, MaterialPageRoute(
      builder: (context) => _MeetupGuidelinesScreen(isDark: isDark),
    ));
  }

  Widget _buildTextField(String label, TextEditingController controller, bool isDark, {bool isPassword = false}) {
    return TextField(
      controller: controller,
      obscureText: isPassword,
      style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(color: Colors.grey),
        filled: true,
        fillColor: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
      ),
    );
  }

  void _showComingSoon(String featureName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$featureName settings coming soon!'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _BlockedUsersScreen extends ConsumerWidget {
  final bool isDark;
  const _BlockedUsersScreen({required this.isDark});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blockedAsync = ref.watch(blockedUsersProvider);
    final supabase = Supabase.instance.client;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.background : const Color(0xFFF9FAFC),
      appBar: AppBar(
        title: Text('Blocked Users', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: blockedAsync.when(
        data: (blocked) {
          if (blocked.isEmpty) {
            return Center(child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.person_off_rounded, size: 64, color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
                const SizedBox(height: 16),
                Text('No blocked users', style: GoogleFonts.outfit(color: Colors.grey)),
              ],
            ));
          }
          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: blocked.length,
            itemBuilder: (context, index) {
              final b = blocked[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.surface : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    CircleAvatar(backgroundColor: AppTheme.primary.withOpacity(0.1), child: const Icon(Icons.person, color: AppTheme.primary)),
                    const SizedBox(width: 16),
                    Expanded(child: Text('User ID: ${b['blocked_user_id'].toString().substring(0, 8)}...', style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87))),
                    TextButton(
                      onPressed: () async {
                        try {
                          await supabase.from('blocked_users').delete().eq('id', b['id']);
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('User unblocked')));
                        } catch (e) {
                          if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
                        }
                      },
                      child: const Text('Unblock', style: TextStyle(color: Colors.redAccent)),
                    ),
                  ],
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
      ),
    );
  }
}

class _MeetupGuidelinesScreen extends StatelessWidget {
  final bool isDark;
  const _MeetupGuidelinesScreen({required this.isDark});

  @override
  Widget build(BuildContext context) {
    final guidelines = [
      {'title': 'Public Places Only', 'desc': 'Always meet in well-lit, crowded public areas like malls, coffee shops, or police stations.'},
      {'title': 'Bring a Friend', 'desc': 'Whenever possible, take someone with you to the meetup.'},
      {'title': 'Inspect First', 'desc': 'Thoroughly check the item before handing over any money or your swap item.'},
      {'title': 'Digital Handshake', 'desc': 'Use the built-in Radar system to share your location only during the active meetup.'},
      {'title': 'Trust Your Gut', 'desc': 'If a situation feels uncomfortable or suspicious, cancel the meetup immediately.'},
      {'title': 'Daylight is Best', 'desc': 'Try to schedule meetups during daylight hours.'},
    ];

    return Scaffold(
      backgroundColor: isDark ? AppTheme.background : const Color(0xFFF9FAFC),
      appBar: AppBar(
        title: Text('Meetup Guidelines', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(24),
        itemCount: guidelines.length,
        itemBuilder: (context, index) {
          final g = guidelines[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppTheme.primary.withOpacity(0.1), shape: BoxShape.circle),
                  child: Text('${index + 1}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(g['title']!, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
                      const SizedBox(height: 4),
                      Text(g['desc']!, style: GoogleFonts.outfit(fontSize: 14, color: isDark ? Colors.white60 : Colors.black54, height: 1.5)),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _OtpVerificationDialog extends StatefulWidget {
  final String email;
  final bool isDark;
  final Function(String) onVerify;
  final Future<void> Function() onResend;

  const _OtpVerificationDialog({
    required this.email,
    required this.isDark,
    required this.onVerify,
    required this.onResend,
  });

  @override
  State<_OtpVerificationDialog> createState() => _OtpVerificationDialogState();
}

class _OtpVerificationDialogState extends State<_OtpVerificationDialog> {
  final List<TextEditingController> _controllers = List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());
  int _resendCountdown = 60;
  bool _canResend = false;
  bool _isVerifying = false;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _canResend = false;
    _resendCountdown = 60;
    Future.doWhile(() async {
      await Future.delayed(const Duration(seconds: 1));
      if (!mounted) return false;
      setState(() {
        if (_resendCountdown > 0) {
          _resendCountdown--;
        } else {
          _canResend = true;
        }
      });
      return _resendCountdown > 0;
    });
  }

  @override
  void dispose() {
    for (var c in _controllers) c.dispose();
    for (var f in _focusNodes) f.dispose();
    super.dispose();
  }

  void _handleOtpInput(String value, int index) {
    if (value.length == 1 && index < 5) {
      _focusNodes[index + 1].requestFocus();
    }
    if (value.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: const Color(0xFF0B0E11),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withOpacity(0.08), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.5),
              blurRadius: 40,
              spreadRadius: 5,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Align(
              alignment: Alignment.topRight,
              child: GestureDetector(
                onTap: () => Navigator.pop(context),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(color: Colors.white.withOpacity(0.05), shape: BoxShape.circle),
                  child: const Icon(Icons.close_rounded, color: Colors.white60, size: 20),
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: const Color(0xFF00E5FF).withOpacity(0.1), shape: BoxShape.circle),
              child: const Icon(Icons.mark_email_unread_rounded, color: Color(0xFF00E5FF), size: 40),
            ),
            const SizedBox(height: 24),
            Text('Verify Your Account', style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
            const SizedBox(height: 12),
            Text('Enter the 6-digit code we sent to', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 14)),
            Text(widget.email, style: GoogleFonts.outfit(color: const Color(0xFF00E5FF), fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 32),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: List.generate(6, (index) => _buildOtpBox(index))),
            const SizedBox(height: 32),
            GestureDetector(
              onTap: () async {
                final otp = _controllers.map((c) => c.text).join();
                if (otp.length == 6) {
                  setState(() => _isVerifying = true);
                  try {
                    await widget.onVerify(otp);
                  } catch (_) {
                    // Error already shown via SnackBar in parent
                  } finally {
                    if (mounted) setState(() => _isVerifying = false);
                  }
                }
              },
              child: Container(
                height: 56,
                width: double.infinity,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF00E5FF), Color(0xFF00B2FF)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(16),
                  boxShadow: [BoxShadow(color: const Color(0xFF00E5FF).withOpacity(0.3), blurRadius: 15, offset: const Offset(0, 5))],
                ),
                child: Center(
                  child: _isVerifying
                      ? const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text('Verify & Proceed', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text("Didn't receive code? ", style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13)),
                GestureDetector(
                  onTap: _canResend ? () async {
                    await widget.onResend();
                    _startTimer();
                  } : null,
                  child: Text(
                    _canResend ? 'Resend Code' : 'Resend in ${_resendCountdown}s',
                    style: GoogleFonts.outfit(
                      color: _canResend ? const Color(0xFF00E5FF) : Colors.white24,
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      decoration: _canResend ? TextDecoration.underline : TextDecoration.none,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpBox(int index) {
    return Container(
      height: 50,
      width: 45,
      decoration: BoxDecoration(
        color: const Color(0xFF1A1D21),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _focusNodes[index].hasFocus ? const Color(0xFF00E5FF) : Colors.white.withOpacity(0.05), width: 1.5),
      ),
      child: Center(
        child: TextField(
          controller: _controllers[index],
          focusNode: _focusNodes[index],
          textAlign: TextAlign.center,
          keyboardType: TextInputType.number,
          maxLength: 1,
          style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white),
          decoration: const InputDecoration(counterText: '', border: InputBorder.none),
          onChanged: (val) => _handleOtpInput(val, index),
          onTap: () => setState(() {}),
        ),
      ),
    );
  }
}
