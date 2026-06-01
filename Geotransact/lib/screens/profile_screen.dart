import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/widgets/post_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geotransact_habit_tracker/providers/wishlist_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final supabase = Supabase.instance.client;
  bool _isLoading = false;
  int _totalListings = 0;
  int _activeListings = 0;
  int _completedListings = 0;
  int _karmaPoints = 0;
  int _ecoScore = 0;
  String _userRole = 'user';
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
          .select('karma_points, eco_score, role')
          .eq('id', user.id)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _totalListings = posts.length;
        _activeListings = posts
            .where((p) => (p['status'] == 'active' || p['status'] == null) && p['is_completed'] != true)
            .length;
        _completedListings =
            posts.where((p) => p['status'] == 'completed' || p['is_completed'] == true).length;
        _userListings = posts;
        _karmaPoints = userData?['karma_points'] ?? 0;
        _ecoScore = userData?['eco_score'] ?? 0;
        _userRole = userData?['role'] ?? 'user';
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


  @override
  Widget build(BuildContext context) {
    final user = supabase.auth.currentUser;
    final photoUrl = user?.userMetadata?['avatar_url'];
    final displayName = user?.userMetadata?['full_name'] ?? 'User';
    final email = user?.email ?? '';

    return Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? const Color(0xFF0A0E21)
          : const Color(0xFFF9FAFC),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // User Card
                  Material(
                    color: Colors.transparent,
                    child: GestureDetector(
                      onTap: () {
                        Future.delayed(const Duration(milliseconds: 50), () {
                          if (context.mounted)
                            Navigator.pushNamed(context, '/settings');
                        });
                      },
                      child: Ink(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? const Color(0xFF1E263D)
                              : Colors.white,
                          borderRadius: BorderRadius.circular(24),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.02),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 80,
                                  height: 80,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE1F5FE),
                                    borderRadius: BorderRadius.circular(20),
                                    image: photoUrl != null
                                        ? DecorationImage(
                                            image: NetworkImage(photoUrl),
                                            fit: BoxFit.cover)
                                        : null,
                                  ),
                                  child: photoUrl == null
                                      ? Center(
                                          child: Text('M',
                                              style: GoogleFonts.outfit(
                                                  fontSize: 28,
                                                  fontWeight: FontWeight.bold,
                                                  color:
                                                      const Color(0xFF0091D5))))
                                      : null,
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        displayName,
                                        style: GoogleFonts.outfit(
                                          fontSize: 22,
                                          fontWeight: FontWeight.bold,
                                          color: Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.white
                                              : const Color(0xFF00384D),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        email,
                                        style: GoogleFonts.outfit(
                                          fontSize: 14,
                                          color: Theme.of(context).brightness ==
                                                  Brightness.dark
                                              ? Colors.white54
                                              : Colors.black38,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(Icons.arrow_forward_ios_rounded,
                                    size: 16,
                                    color: Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Colors.white24
                                        : Colors.black12),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // Stats Row
                  Row(
                    children: [
                      _buildStatBox('$_totalListings', 'Total'),
                      const SizedBox(width: 12),
                      _buildStatBox('$_activeListings', 'Active'),
                      const SizedBox(width: 12),
                      _buildStatBox('$_completedListings', 'Meetups'),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // Wishlist Button
                  SizedBox(
                    width: double.infinity,
                    child: InkWell(
                      onTap: _showWishlistManager,
                      borderRadius: BorderRadius.circular(15),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFF9800).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: const Color(0xFFFF9800).withOpacity(0.3)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.radar_rounded, color: Color(0xFFFF9800)),
                            const SizedBox(width: 15),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Wishlist Radar',
                                    style: GoogleFonts.outfit(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 16,
                                      color: const Color(0xFFE65100),
                                    ),
                                  ),
                                  Text(
                                    'Get notified when matches are nearby',
                                    style: GoogleFonts.outfit(
                                      fontSize: 12,
                                      color: const Color(0xFFE65100).withOpacity(0.7),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Color(0xFFFF9800)),
                          ],
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Admin Dashboard Shortcut (only for admins)
                  if (_userRole == 'admin') ...[  
                    SizedBox(
                      width: double.infinity,
                      child: InkWell(
                        onTap: () {
                          Future.delayed(const Duration(milliseconds: 50), () {
                            if (context.mounted) Navigator.pushNamed(context, '/admin');
                          });
                        },
                        borderRadius: BorderRadius.circular(15),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF0091D5), Color(0xFF00C6FF)],
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                            ),
                            borderRadius: BorderRadius.circular(15),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF0091D5).withOpacity(0.3),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.admin_panel_settings_rounded, color: Colors.white),
                              const SizedBox(width: 15),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Admin Dashboard',
                                        style: GoogleFonts.outfit(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16,
                                            color: Colors.white)),
                                    Text('Manage posts, users, and reports',
                                        style: GoogleFonts.outfit(
                                            fontSize: 12,
                                            color: Colors.white70)),
                                  ],
                                ),
                              ),
                              const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white70),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Logout Button
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: OutlinedButton.icon(
                      onPressed: _logout,
                      icon: const Icon(Icons.logout_rounded, size: 20),
                      label: Text(
                        'Log Out',
                        style: GoogleFonts.outfit(
                            fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? Colors.white
                                : Colors.black87,
                        side: BorderSide(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white24
                                    : const Color(0xFFEEEEEE)),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15)),
                        backgroundColor:
                            Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF1E263D)
                                : Colors.white,
                      ),
                    ),
                  ),

                  const SizedBox(height: 32),

                  // Reviews Section
                  Row(
                    children: [
                      Icon(Icons.chat_bubble_outline_rounded,
                          size: 20,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white70
                              : Colors.black87),
                      const SizedBox(width: 8),
                      Text(
                        'Reviews Received',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.white
                              : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildEmptyState(
                    icon: Icons.star_outline_rounded,
                    title: 'No reviews yet',
                    subtitle: 'Complete a trade to receive reviews',
                  ),

                  const SizedBox(height: 32),

                  // My Listings Section
                  Text(
                    'My Listings',
                    style: GoogleFonts.outfit(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white
                          : Colors.black87,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_isLoading)
                    const Center(child: CircularProgressIndicator())
                  else if (_userListings.isEmpty)
                    _buildEmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'No listings yet',
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton(
                          onPressed: () {
                            // Note: MainNavigationWrapper handles FAB, but we can potentially provide a shortcut here
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0091D5),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          child: const Text('Create Your First Listing'),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      height: 280,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        itemCount: _userListings.length,
                        itemBuilder: (context, index) {
                          final post = _userListings[index];
                          return Container(
                            width: 200,
                            margin: EdgeInsets.only(
                              right: 16,
                              left: index == 0 ? 0 : 0,
                            ),
                            child: Column(
                              children: [
                                Expanded(child: PostCard(post: post)),
                                if (post['status'] == 'deleted' && post['deletion_reason'] != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      'Reason: ${post['deletion_reason']}',
                                      style: const TextStyle(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 100),
                ],
              ),
            ),
          ],
        ),
      ),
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
                Wrap(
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
      Widget? child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? Colors.white.withOpacity(0.03)
            : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: Theme.of(context).brightness == Brightness.dark
                ? Colors.white10
                : Colors.black12.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          Icon(icon,
              size: 48,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white12
                  : Colors.black12),
          const SizedBox(height: 16),
          Text(
            title,
            style: GoogleFonts.outfit(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white70
                  : Colors.black54,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 8),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white38
                    : Colors.black38,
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
}
