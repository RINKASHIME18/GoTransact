import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/widgets/post_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/providers/user_posts_provider.dart';
import 'package:geotransact_habit_tracker/providers/wishlist_provider.dart';
import 'package:geotransact_habit_tracker/screens/id_verification_screen.dart';
import 'package:geotransact_habit_tracker/screens/f2f_verification_screen.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final supabase = Supabase.instance.client;
  bool _isLoading = false;
  int _totalListings = 0;
  int _completedListings = 0;
  int _geoPoints = 0;
  int _ecoScore = 0;
  String _userRole = 'user';
  
  // New Trust & Verification State
  bool _isIdVerified = false;
  bool _isF2fVerified = false;
  int _meetupAccuracy = 100;
  bool _vacationMode = false;
  String _tradePreferences = 'Open for any swap';
  String _meetupLandmarks = 'Public malls and parks';
  List<String> _badges = [];

  List<Map<String, dynamic>> _userListings = [];

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    setState(() => _isLoading = true);
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;

      final response = await supabase
          .from('posts')
          .select()
          .eq('user_id', user.id)
          .order('created_at', ascending: false);

      final List<Map<String, dynamic>> posts =
          List<Map<String, dynamic>>.from(response);
      
      final userData = await supabase
          .from('users')
          .select('eco_score, role, karma_points, phone, is_id_verified, is_phone_verified, is_f2f_verified, meetup_accuracy, vacation_mode, trade_preferences, meetup_landmarks, social_links, badges')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _totalListings = posts.length;
        _completedListings =
            posts.where((p) => p['status'] == 'completed' || p['is_completed'] == true).length;
        _userListings = posts;
        _geoPoints = userData?['karma_points'] ?? 0;
        _ecoScore = userData?['eco_score'] ?? 0;
        _userRole = userData?['role'] ?? 'user';
        
        // New State Mapping
        _isIdVerified = userData?['is_id_verified'] ?? false;
        _isF2fVerified = userData?['is_f2f_verified'] ?? false;
        _meetupAccuracy = userData?['meetup_accuracy'] ?? 100;
        _vacationMode = userData?['vacation_mode'] ?? false;
        _tradePreferences = userData?['trade_preferences'] ?? 'Open for any swap';
        _meetupLandmarks = userData?['meetup_landmarks'] ?? 'Public malls and parks';
        _badges = List<String>.from(userData?['badges'] ?? []);
      });
    } catch (_) {}
    if (!mounted) return;
    setState(() => _isLoading = false);
  }

  Future<void> _logout() async {
    await supabase.auth.signOut();
    if (mounted) {
      final navigator = Navigator.of(context);
      Future.delayed(const Duration(milliseconds: 50), () {
        navigator.pushNamedAndRemoveUntil('/login', (route) => false);
      });
    }
  }

  Future<void> _openIdVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const IdVerificationScreen()),
    );
    _loadStats();
  }


  Future<void> _openF2fVerification() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const F2fVerificationScreen()),
    );
    _loadStats();
  }

  Future<void> _toggleVacationMode(bool value) async {
    setState(() => _vacationMode = value);
    try {
      final user = supabase.auth.currentUser;
      if (user == null) return;
      await supabase.from('users').update({'vacation_mode': value}).eq('id', user.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(value ? 'Vacation Mode ON' : 'Vacation Mode OFF'),
            backgroundColor: value ? Colors.orange : Colors.green,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error updating vacation mode: $e');
      setState(() => _vacationMode = !value);
    }
  }

  void _showEditProfile() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;

    // Load current profile data
    final profile = await supabase
        .from('users')
        .select('name, full_name, bio, city, avatar_url')
        .eq('id', user.id)
        .maybeSingle();

    final nameCtrl = TextEditingController(
      text: profile?['name'] ?? profile?['full_name'] ?? '',
    );
    final bioCtrl = TextEditingController(text: profile?['bio'] ?? '');
    final cityCtrl = TextEditingController(text: profile?['city'] ?? '');
    String? currentAvatarUrl = profile?['avatar_url'];
    bool isSaving = false;
    File? newAvatarFile;

    if (!mounted) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 36),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.surface : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white12 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Edit Profile',
                    style: GoogleFonts.outfit(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Avatar
                  Center(
                    child: GestureDetector(
                      onTap: () async {
                        final picker = ImagePicker();
                        final picked = await picker.pickImage(
                          source: ImageSource.gallery,
                          maxWidth: 512,
                          maxHeight: 512,
                          imageQuality: 80,
                        );
                        if (picked != null) {
                          setSheetState(() {
                            newAvatarFile = File(picked.path);
                          });
                        }
                      },
                      child: Stack(
                        children: [
                          CircleAvatar(
                            radius: 48,
                            backgroundColor:
                                AppTheme.primary.withOpacity(0.1),
                            backgroundImage: newAvatarFile != null
                                ? FileImage(newAvatarFile!)
                                : (currentAvatarUrl != null
                                    ? NetworkImage(currentAvatarUrl!)
                                        as ImageProvider
                                    : null),
                            child: newAvatarFile == null &&
                                    currentAvatarUrl == null
                                ? Icon(Icons.person,
                                    size: 40, color: AppTheme.primary)
                                : null,
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: AppTheme.primary,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark
                                      ? AppTheme.surface
                                      : Colors.white,
                                  width: 2,
                                ),
                              ),
                              child: const Icon(
                                Icons.camera_alt_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Display Name
                  _editField(
                    controller: nameCtrl,
                    label: 'Display Name',
                    icon: Icons.person_rounded,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 16),

                  // Bio
                  _editField(
                    controller: bioCtrl,
                    label: 'Bio',
                    icon: Icons.info_outline_rounded,
                    isDark: isDark,
                    maxLines: 3,
                  ),
                  const SizedBox(height: 16),

                  // City
                  _editField(
                    controller: cityCtrl,
                    label: 'City / Location',
                    icon: Icons.location_on_outlined,
                    isDark: isDark,
                  ),
                  const SizedBox(height: 28),

                  // Save button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: isSaving
                          ? null
                          : () async {
                              setSheetState(() => isSaving = true);
                              try {
                                String? avatarUrl = currentAvatarUrl;

                                // Upload new avatar if selected
                                if (newAvatarFile != null) {
                                  final ext =
                                      p.extension(newAvatarFile!.path);
                                  final fileName = 'avatar$ext';
                                  final storagePath =
                                      '${user.id}/$fileName';

                                  await supabase.storage
                                      .from('avatars')
                                      .upload(
                                        storagePath,
                                        newAvatarFile!,
                                        fileOptions: const FileOptions(
                                          cacheControl: '3600',
                                          upsert: true,
                                        ),
                                      );

                                  avatarUrl = supabase.storage
                                      .from('avatars')
                                      .getPublicUrl(storagePath);
                                }

                                // Update database
                                await supabase
                                    .from('users')
                                    .update({
                                      'name': nameCtrl.text.trim(),
                                      'full_name': nameCtrl.text.trim(),
                                      'bio': bioCtrl.text.trim(),
                                      'city': cityCtrl.text.trim(),
                                      if (avatarUrl != null)
                                        'avatar_url': avatarUrl,
                                    })
                                    .eq('id', user.id);

                                if (ctx.mounted) Navigator.pop(ctx);
                                if (mounted) {
                                  _loadStats();
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(
                                    const SnackBar(
                                      content:
                                          Text('✅ Profile updated!'),
                                      backgroundColor: Colors.green,
                                      behavior:
                                          SnackBarBehavior.floating,
                                    ),
                                  );
                                }
                              } catch (e) {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(
                                    SnackBar(
                                      content: Text('Error: $e'),
                                      backgroundColor: Colors.red,
                                    ),
                                  );
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 4,
                        shadowColor: AppTheme.primary.withOpacity(0.4),
                      ),
                      child: isSaving
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : Text(
                              'Save Changes',
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: Colors.white,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _editField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    required bool isDark,
    int maxLines = 1,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      style: GoogleFonts.outfit(
        color: isDark ? Colors.white : Colors.black87,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(
          color: isDark ? Colors.white38 : Colors.black38,
        ),
        prefixIcon: Icon(icon,
            color: isDark ? Colors.white38 : Colors.black38),
        filled: true,
        fillColor: isDark
            ? Colors.white.withOpacity(0.06)
            : Colors.grey.shade100,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    final photoUrl = user?.userMetadata?['avatar_url'];
    final displayName = user?.userMetadata?['full_name'] ?? 'User';
    final email = user?.email ?? '';
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final bool isEmailVerified = user?.emailConfirmedAt != null;

    return Scaffold(
      backgroundColor: isDark ? AppTheme.background : AppTheme.backgroundLight,
      body: SingleChildScrollView(
        child: Column(
          children: [
            _buildProfileHeader(displayName, email, photoUrl, isDark, isEmailVerified),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildStatsSection(isDark),
                  const SizedBox(height: 32),
                  Text(
                    'Account Actions',
                    style: GoogleFonts.outfit(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildActionGrid(isDark),
                  const SizedBox(height: 32),
                  _buildMyListingsSection(isDark),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileHeader(String name, String email, String? photoUrl, bool isDark, bool isEmailVerified) {
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2A3A);
    final subColor = isDark ? Colors.white54 : const Color(0xFF4A6572);
    final accent = isDark ? AppTheme.primary : const Color(0xFF0091D5);

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [const Color(0xFF12203A), const Color(0xFF0B0E11)]
              : [const Color(0xFFE8F4FB), const Color(0xFFF8FAFE)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 56, 24, 28),
      child: Column(
        children: [
          // Avatar with a soft accent ring
          Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: _isIdVerified
                        ? [const Color(0xFF00B4D8), const Color(0xFF00E676)]
                        : [accent.withOpacity(0.4), accent],
                  ),
                ),
                child: CircleAvatar(
                  radius: 50,
                  backgroundColor: isDark ? const Color(0xFF1B2A45) : Colors.white,
                  backgroundImage: photoUrl != null ? NetworkImage(photoUrl) : null,
                  child: photoUrl == null
                      ? Text(
                          name.isNotEmpty ? name[0].toUpperCase() : 'U',
                          style: GoogleFonts.outfit(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: isDark ? Colors.white : accent,
                          ),
                        )
                      : null,
                ),
              ),
              Positioned(
                bottom: 2,
                right: 2,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0B0E11) : Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    _vacationMode
                        ? Icons.beach_access_rounded
                        : (_isIdVerified ? Icons.verified_rounded : Icons.edit_rounded),
                    size: 16,
                    color: _vacationMode
                        ? Colors.orange
                        : (_isIdVerified ? const Color(0xFF00B4D8) : accent),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Name + verified tick (Flexible prevents overflow)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.outfit(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              if (_isIdVerified) ...[
                const SizedBox(width: 6),
                const Icon(Icons.verified_rounded, size: 20, color: Color(0xFF00B4D8)),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            email,
            style: GoogleFonts.outfit(fontSize: 13, color: subColor),
          ),
          const SizedBox(height: 18),
          const SizedBox(height: 20),
          // Verification badges — Wrap so they never overflow horizontally
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildTierBadge(
                Icons.email_rounded,
                isEmailVerified ? 'Email Verified' : 'Email Unverified',
                isEmailVerified,
                isDark,
              ),
              _buildTierBadge(
                Icons.assignment_ind_rounded,
                _isIdVerified ? 'ID Verified' : 'ID Not Linked',
                _isIdVerified,
                isDark,
                onTap: _openIdVerification,
              ),
              _buildTierBadge(
                Icons.handshake_rounded,
                _isF2fVerified ? 'Face-to-Face' : 'F2F Pending',
                _isF2fVerified,
                isDark,
                onTap: _openF2fVerification,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTierBadge(IconData icon, String label, bool isVerified, bool isDark, {VoidCallback? onTap}) {
    final activeColor = isDark ? AppTheme.primary : const Color(0xFF0091D5);
    final inactiveColor = isDark ? Colors.white38 : const Color(0xFF9AA7B0);
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isVerified
              ? activeColor.withOpacity(isDark ? 0.16 : 0.10)
              : (isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFEDF1F5)),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: isVerified ? activeColor.withOpacity(isDark ? 0.4 : 0.35) : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isVerified ? activeColor : inactiveColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isVerified ? activeColor : inactiveColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickBadge(IconData icon, String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white70, size: 14),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.outfit(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsSection(bool isDark) {
    final listingsAsync = ref.watch(userPostsProvider);
    final activeCount = listingsAsync.when(
      data: (listings) => listings.where((p) => (p['status'] == 'active' || p['status'] == null) && p['is_completed'] != true).length,
      loading: () => 0,
      error: (_, __) => 0,
    );

    // One clean card with three stats separated by hairlines (minimalist,
    // and it can't overflow because each column is an Expanded).
    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardBackground : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        children: [
          _buildStatColumn('$_geoPoints', 'Geo Points', Icons.star_rounded, const Color(0xFFF5A623), isDark, onTap: _showGeoPointsDetails),
          _buildStatDivider(isDark),
          _buildStatColumn('$activeCount', 'Active', Icons.inventory_2_rounded, const Color(0xFF00B4D8), isDark),
          _buildStatDivider(isDark),
          _buildStatColumn('$_ecoScore', 'Impact', Icons.eco_rounded, const Color(0xFF00C853), isDark, onTap: _showImpactDashboard),
        ],
      ),
    );
  }

  Widget _buildStatColumn(String value, String label, IconData icon, Color accent, bool isDark, {VoidCallback? onTap}) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: accent),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: GoogleFonts.outfit(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF0F2A3A),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: GoogleFonts.outfit(
                  fontSize: 11,
                  color: isDark ? Colors.white38 : const Color(0xFF7A8B96),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatDivider(bool isDark) {
    return Container(
      width: 1,
      height: 44,
      color: isDark ? Colors.white10 : Colors.black.withOpacity(0.06),
    );
  }

  Widget _buildActionGrid(bool isDark) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount = 2;
        if (constraints.maxWidth > 600) crossAxisCount = 3;
        if (constraints.maxWidth > 900) crossAxisCount = 4;

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: constraints.maxWidth > 600 ? 2.5 : 1.6,
          children: [
            _buildActionCard(
              'Edit Profile',
              Icons.edit_rounded,
              const Color(0xFF00B4D8),
              _showEditProfile,
              isDark,
            ),
            _buildActionCard(
              'Wishlist Radar',
              Icons.radar_rounded,
              const Color(0xFFFF9800),
              _showWishlistManager,
              isDark,
            ),
            if (_userRole == 'admin')
              _buildActionCard(
                'Admin Panel',
                Icons.admin_panel_settings_rounded,
                AppTheme.primary,
                () => Navigator.pushNamed(context, '/admin'),
                isDark,
              ),
            _buildActionCard(
              'Settings',
              Icons.settings_suggest_rounded,
              const Color(0xFF8E99B3),
              () => Navigator.pushNamed(context, '/settings'),
              isDark,
            ),
            _buildActionCard(
              'Sign Out',
              Icons.logout_rounded,
              const Color(0xFFFF5252),
              _logout,
              isDark,
            ),
          ],
        );
      },
    );
  }

  Widget _buildActionCard(String label, IconData icon, Color color, VoidCallback onTap, bool isDark) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.cardBackground : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withOpacity(isDark ? 0.16 : 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 22),
              ),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  color: isDark ? Colors.white : Colors.black87,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyListingsSection(bool isDark) {
    final listingsAsync = ref.watch(userPostsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Active Inventory',
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
            listingsAsync.when(
              data: (listings) => listings.isNotEmpty 
                ? Text(
                    '${listings.length} Items',
                    style: GoogleFonts.outfit(
                      fontSize: 14,
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  )
                : const SizedBox.shrink(),
              loading: () => const SizedBox.shrink(),
              error: (_, __) => const SizedBox.shrink(),
            ),
          ],
        ),
        const SizedBox(height: 16),
        listingsAsync.when(
          data: (listings) {
            if (listings.isEmpty) {
              return _buildEmptyState(
                icon: Icons.inventory_2_outlined,
                title: 'No listings yet',
                subtitle: 'Start trading to see your items here',
                isDark: isDark,
              );
            }

            return LayoutBuilder(
              builder: (context, constraints) {
                int crossAxisCount = 2;
                if (constraints.maxWidth > 900) {
                  crossAxisCount = 4;
                } else if (constraints.maxWidth > 600) {
                  crossAxisCount = 3;
                }

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 0.58,
                  ),
                  itemCount: listings.length,
                  itemBuilder: (context, index) {
                    final post = listings[index];
                    final is_sale = post['is_sale'] ?? false;
                    final is_swap = post['is_swap'] ?? false;
                    String badge = 'Negotiable';
                    Color badgeColor = Colors.orange;
                    
                    if (is_sale && !is_swap) {
                      badge = 'Sale Only';
                      badgeColor = AppTheme.saleBlue;
                    } else if (is_swap && !is_sale) {
                      badge = 'Swap Only';
                      badgeColor = Colors.green;
                    }

                    return Stack(
                      children: [
                        PostCard(post: post),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: badgeColor,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(color: Colors.black.withOpacity(0.2), blurRadius: 4),
                              ],
                            ),
                            child: Text(
                              badge,
                              style: GoogleFonts.outfit(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(40),
              child: CircularProgressIndicator(color: AppTheme.primary),
            ),
          ),
          error: (err, _) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Error loading inventory: $err', style: const TextStyle(color: Colors.red)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildImpactCard(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 24),
            const SizedBox(height: 8),
            Text(
              value,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: color.withOpacity(0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEcoStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: const Color(0xFF2E7D32), size: 24),
        const SizedBox(height: 8),
        Text(
          value,
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: const Color(0xFF2E7D32),
          ),
        ),
        Text(
          label,
          style: GoogleFonts.outfit(
            fontSize: 10,
            color: const Color(0xFF2E7D32).withOpacity(0.7),
          ),
        ),
      ],
    );
  }

  void _showWishlistManager() {
    Future.delayed(const Duration(milliseconds: 50), () {
      if (!mounted) return;
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (context) => Consumer(
          builder: (context, ref, child) {
            final currentWishlist = ref.watch(wishlistProvider);

          return Container(
            height: MediaQuery.of(context).size.height * 0.7,
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E263D)
                  : Colors.white,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
            ),
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Wishlist Radar',
                      style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () {
                        Future.delayed(const Duration(milliseconds: 50), () {
                          if (context.mounted) Navigator.pop(context);
                        });
                      },
                    ),

                  ],
                ),
                const SizedBox(height: 10),
                const Text('Add keywords for items you\'re looking for. We\'ll notify you when a match is within 10km!'),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        decoration: InputDecoration(
                          hintText: 'e.g., iPhone, Bike, Nike...',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(15)),
                          filled: true,
                        ),
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) {
                            ref.read(wishlistProvider.notifier).addKeyword(val.trim());
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Expanded(
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: currentWishlist.map((keyword) {
                        return Chip(
                          label: Text(keyword),
                          onDeleted: () {
                            ref.read(wishlistProvider.notifier).removeKeyword(keyword);
                          },
                          deleteIconColor: Colors.redAccent,
                          backgroundColor: const Color(0xFFFF9800).withOpacity(0.1),
                          side: const BorderSide(color: Color(0xFFFF9800)),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  });
}



  Widget _buildStatBox(String value, String label) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark
              ? Colors.white.withOpacity(0.05)
              : const Color(0xFFF1F3F6),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: GoogleFonts.outfit(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white
                    : const Color(0xFF00384D),
              ),
            ),
            Text(
              label,
              style: GoogleFonts.outfit(
                fontSize: 12,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white38
                    : Colors.black38,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
      {required IconData icon,
      required String title,
      String? subtitle,
      Widget? child,
      required bool isDark}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardBackground : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Icon(icon, size: 48, color: isDark ? Colors.white10 : Colors.black.withOpacity(0.1)),
          const SizedBox(height: 16),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: isDark ? Colors.white30 : Colors.black.withOpacity(0.3),
              ),
            ),
          ],
          if (child != null) ...[
            const SizedBox(height: 16),
            child,
          ],
        ],
      ),
    );
  }

  String _getTrustLevelTitle() {
    if (_geoPoints >= 500) return 'Elite Swapper';
    if (_geoPoints >= 200) return 'Pro Swapper';
    if (_geoPoints >= 50) return 'Trusted Trader';
    return 'Rookie';
  }

  void _showGeoPointsDetails() {
    final title = _getTrustLevelTitle();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E263D) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            const Icon(Icons.stars_rounded, color: Color(0xFFFFD700), size: 60),
            const SizedBox(height: 16),
            Text(title, style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 8),
            Text('Current Geo Points: $_geoPoints', style: GoogleFonts.outfit(color: Colors.grey)),
            const SizedBox(height: 24),
            _buildTrustLevelRow('Elite Swapper', '500+ Geo Points', _geoPoints >= 500, isDark),
            _buildTrustLevelRow('Pro Swapper', '200+ Geo Points', _geoPoints >= 200, isDark),
            _buildTrustLevelRow('Trusted Trader', '50+ Geo Points', _geoPoints >= 50, isDark),
            _buildTrustLevelRow('Rookie', 'Starting point', true, isDark),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildTrustLevelRow(String title, String subtitle, bool isAchieved, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(isAchieved ? Icons.check_circle_rounded : Icons.radio_button_unchecked, 
               color: isAchieved ? const Color(0xFF00E676) : Colors.grey.withOpacity(0.3)),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: isAchieved ? (isDark ? Colors.white : Colors.black87) : Colors.grey)),
              Text(subtitle, style: GoogleFonts.outfit(fontSize: 12, color: isAchieved ? (isDark ? Colors.white70 : Colors.black54) : Colors.grey.withOpacity(0.5))),
            ],
          ),
        ],
      ),
    );
  }

  void _showImpactDashboard() {
    final co2Saved = _ecoScore * 2.5; 
    final wasteDiverted = _completedListings * 0.8; 
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E263D) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white10, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            Row(
              children: [
                const Icon(Icons.eco_rounded, color: Color(0xFF00E676), size: 32),
                const SizedBox(width: 16),
                Text('Eco-Impact Dashboard', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: isDark ? Colors.white : Colors.black87)),
              ],
            ),
            const SizedBox(height: 32),
            Row(
              children: [
                _buildImpactMetric('CO2 Savings', '${co2Saved.toStringAsFixed(1)} kg', Icons.cloud_done_rounded, Colors.blue),
                const SizedBox(width: 16),
                _buildImpactMetric('Waste Diverted', '${wasteDiverted.toStringAsFixed(1)} kg', Icons.delete_sweep_rounded, Colors.green),
              ],
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withOpacity(0.05) : Colors.black.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'By choosing to swap instead of buy new, you\'ve significantly reduced the demand for manufacturing and shipping.',
                style: GoogleFonts.outfit(fontSize: 13, color: isDark ? Colors.white70 : Colors.black54, height: 1.5),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildImpactMetric(String label, String value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 28),
            const SizedBox(height: 8),
            Text(value, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text(label, style: GoogleFonts.outfit(fontSize: 11, color: color.withOpacity(0.7))),
          ],
        ),
      ),
    );
  }



}
