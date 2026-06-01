import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/widgets/create_post_sheet.dart';
import 'package:geotransact_habit_tracker/screens/public_profile_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/widgets/post_card.dart';
import 'package:geotransact_habit_tracker/utils/location_utils.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';
import 'package:geotransact_habit_tracker/providers/language_provider.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final supabase = Supabase.instance.client;
  late final Stream<List<Map<String, dynamic>>> _postsStream;
  String _selectedCategory = 'All';
  String _selectedFilter = 'All';
  double? _selectedRadius; // null = All, 5.0, 10.0, 25.0 km
  double? _userLat;
  double? _userLng;
  bool _isLocating = false;
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, dynamic>> _categories = [
    {'name': 'All', 'icon': Icons.grid_view_rounded},
    {'name': 'Electronics', 'icon': Icons.phone_android_rounded},
    {'name': 'Clothing', 'icon': Icons.checkroom_rounded},
    {'name': 'Furniture', 'icon': Icons.chair_rounded},
    {'name': 'Vehicles', 'icon': Icons.directions_car_rounded},
    {'name': 'Books', 'icon': Icons.menu_book_rounded},
    {'name': 'Sports', 'icon': Icons.sports_basketball_rounded},
    {'name': 'Toys', 'icon': Icons.toys_rounded},
    {'name': 'Tools', 'icon': Icons.build_rounded},
    {'name': 'Other', 'icon': Icons.more_horiz_rounded},
  ];

  @override
  void initState() {
    super.initState();
    _postsStream = supabase
        .from('posts')
        .stream(primaryKey: ['id']).order('created_at', ascending: false);
    _fetchUserLocation();
  }

  Future<void> _fetchUserLocation() async {
    setState(() => _isLocating = true);
    
    try {
      // 1. Try real GPS first
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      LocationPermission permission = await Geolocator.checkPermission();
      
      if (serviceEnabled && (permission == LocationPermission.whileInUse || permission == LocationPermission.always)) {
        final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
        if (mounted) {
          setState(() {
            _userLat = position.latitude;
            _userLng = position.longitude;
            _isLocating = false;
          });
          return; // Success with GPS
        }
      }
      
      // 2. Fallback to IP Geolocation if GPS fails or is denied
      final response = await http.get(
        Uri.parse('http://ip-api.com/json/?fields=lat,lon,status'),
      ).timeout(const Duration(seconds: 5));
      
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 'success') {
          if (mounted) {
            setState(() {
              _userLat = (data['lat'] as num).toDouble();
              _userLng = (data['lon'] as num).toDouble();
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Location error: $e');
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: isDark ? AppTheme.background : const Color(0xFFF9FAFC),
      child: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _postsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }

          final allPosts = snapshot.data ?? [];
          final posts = _filterPosts(allPosts);

          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // 1. Header Section (Search, Categories, Filters)
              SliverToBoxAdapter(
                child: _buildHeaderSection(),
              ),

              // 2. Posts Grid
              if (posts.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _buildEmptyState(),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.all(16),
                  sliver: SliverGrid(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: _getCrossAxisCount(context),
                      childAspectRatio: 0.58,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) => PostCard(post: posts[index]),
                      childCount: posts.length,
                    ),
                  ),
                ),
              
              // Bottom padding for the floating navigation bar
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          );
        },
      ),
    );
  }

  int _getCrossAxisCount(BuildContext context) {
    double width = MediaQuery.of(context).size.width;
    if (width > 1200) return 4;
    if (width > 800) return 3;
    return 2;
  }

  List<Map<String, dynamic>> _filterPosts(List<Map<String, dynamic>> allPosts) {
    return allPosts.where((post) {
      final currentUser = supabase.auth.currentUser;
      if (currentUser != null && post['user_id'] == currentUser.id) return false;

      if (_selectedCategory != 'All' && post['category'] != _selectedCategory) return false;

      final bool isSale = post['is_sale'] == true;
      final bool isSwap = post['is_swap'] == true;
      if (_selectedFilter == 'For Sale' && !isSale) return false;
      if (_selectedFilter == 'Swap' && !isSwap) return false;
      if (_selectedFilter == 'Both' && (!isSale || !isSwap)) return false;

      final query = _searchController.text.toLowerCase();
      if (query.isNotEmpty) {
        final title = (post['content'] ?? '').toString().toLowerCase();
        final desc = (post['description'] ?? '').toString().toLowerCase();
        if (!title.contains(query) && !desc.contains(query)) return false;
      }

      if (post['is_completed'] == true) return false;
      if (post['status'] != null && post['status'] != 'active') return false;
      if (post['item_status'] == 'sold' || post['item_status'] == 'pending') return false;

      if (_userLat != null && _userLng != null) {
        final lat = post['latitude'];
        final lng = post['longitude'];
        if (lat != null && lng != null) {
          final dist = LocationUtils.distanceInKm(
            lat1: _userLat!, lon1: _userLng!,
            lat2: (lat as num).toDouble(), lon2: (lng as num).toDouble(),
          );
          final visibilityRadius = post['visibility_radius']?.toDouble() ?? 5.0;
          if (dist > visibilityRadius) return false;
          if (_selectedRadius != null && dist > _selectedRadius!) return false;
        }
      }
      return true;
    }).toList();
  }

  Widget _buildHeaderSection() {
    final currentUser = supabase.auth.currentUser;

    return Container(
      constraints: const BoxConstraints(maxWidth: 1200), // Ensure header doesn't get too wide
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        bottom: 16,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).brightness == Brightness.dark
            ? AppTheme.surface
            : Colors.white,
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Custom App Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Image.asset(
                      'assets/images/Logo.png',
                      height: 40.h,
                      fit: BoxFit.contain,
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Geotransact',
                      style: GoogleFonts.outfit(
                        fontSize: 22.sp,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    _buildNotificationIcon(),
                    const SizedBox(width: 12),
                    FutureBuilder<Map<String, dynamic>?>(
                      future: currentUser != null
                          ? supabase.from('users').select('avatar_url').eq('id', currentUser.id).maybeSingle()
                          : Future.value(null),
                      builder: (context, snapshot) {
                        final avatarUrl = snapshot.data?['avatar_url'];
                        return Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFF0091D5).withOpacity(0.5),
                              width: 2,
                            ),
                          ),
                          child: CircleAvatar(
                            radius: 20.w,
                            backgroundColor: const Color(0xFF0091D5).withOpacity(0.1),
                            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                            child: avatarUrl == null
                                ? const Icon(Icons.person, color: Color(0xFF0091D5))
                                : null,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Container(
              decoration: BoxDecoration(
                color: Theme.of(context).brightness == Brightness.dark
                    ? const Color(0xFF2D3548)
                    : const Color(0xFFF1F3F6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: TextField(
                controller: _searchController,
                onChanged: (val) => setState(() {}),
                decoration: InputDecoration(
                  hintText: L10n.translate(context, en: 'Search nearby items...', tl: 'Maghanap ng mga item sa malapit...'),
                  hintStyle: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white38
                        : Colors.black38,
                  ),
                  prefixIcon: Icon(Icons.search,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white38
                          : Colors.black38),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),

          // Categories
          SizedBox(
            height: 50.h,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              itemCount: _categories.length,
              itemBuilder: (context, index) {
                final category = _categories[index];
                final isSelected = _selectedCategory == category['name'];
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () =>
                          setState(() => _selectedCategory = category['name']),
                      borderRadius: BorderRadius.circular(12),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFF0091D5)
                              : (Theme.of(context).brightness == Brightness.dark
                                  ? Colors.white.withOpacity(0.05)
                                  : const Color(0xFFF1F3F6)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Icon(category['icon'],
                                size: 18,
                                color: isSelected
                                    ? Colors.white
                                    : (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Colors.white70
                                        : Colors.black87)),
                            const SizedBox(width: 8),
                            Text(
                              category['name'],
                              style: GoogleFonts.outfit(
                                fontWeight: isSelected
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: isSelected
                                    ? Colors.white
                                    : (Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Colors.white70
                                        : Colors.black87),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),

          const SizedBox(height: 12),

          // Filter Tabs (All, For Sale, Swap, Both)
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? Colors.white.withOpacity(0.05)
                  : const Color(0xFFF1F3F6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: ['All', 'For Sale', 'Swap', 'Both'].map((filter) {
                final isSelected = _selectedFilter == filter;
                final isDark = Theme.of(context).brightness == Brightness.dark;
                return Expanded(
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => setState(() => _selectedFilter = filter),
                      borderRadius: BorderRadius.circular(10),
                      child: Ink(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? (isDark
                                  ? Colors.white.withOpacity(0.12)
                                  : Colors.white)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: isSelected && !isDark
                              ? [
                                  BoxShadow(
                                    color: Colors.black.withOpacity(0.05),
                                    blurRadius: 4,
                                    offset: const Offset(0, 2),
                                  )
                                ]
                              : null,
                        ),
                        child: Text(
                          filter,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight:
                                isSelected ? FontWeight.bold : FontWeight.w500,
                            color: isSelected
                                ? (isDark ? Colors.white : Colors.black)
                                : (isDark ? Colors.white38 : Colors.black54),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const SizedBox(height: 10),

          // Radius Filter Row
          Padding(
            padding: const EdgeInsets.only(left: 16, right: 16, bottom: 8),
            child: Row(
              children: [
                Icon(
                  Icons.location_on_rounded,
                  size: 14,
                  color: _userLat != null
                      ? const Color(0xFF0091D5)
                      : Colors.grey,
                ),
                const SizedBox(width: 6),
                Text(
                  _isLocating ? 'Detecting location...' : 'Radius:',
                  style: GoogleFonts.outfit(
                    fontSize: 12,
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white54
                        : Colors.black45,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildRadiusChip('All', null),
                        _buildRadiusChip('5 km', 5.0),
                        _buildRadiusChip('10 km', 10.0),
                        _buildRadiusChip('25 km', 25.0),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRadiusChip(String label, double? radius) {
    final isSelected = _selectedRadius == radius;
    final isDisabled = radius != null && _userLat == null && !_isLocating;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: GestureDetector(
        onTap: isDisabled ? null : () => setState(() => _selectedRadius = radius),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: isDisabled
                ? (isDark ? Colors.white10 : Colors.grey.withOpacity(0.1))
                : (isSelected
                    ? const Color(0xFF0091D5)
                    : const Color(0xFF0091D5).withOpacity(0.1)),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: GoogleFonts.outfit(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: isDisabled
                  ? Colors.grey
                  : (isSelected ? Colors.white : const Color(0xFF0091D5)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.post_add_rounded,
            size: 64,
            color: Colors.grey.withOpacity(0.3),
          ),
          const SizedBox(height: 16),
          Text(
            L10n.translate(context, en: 'No posts yet', tl: 'Wala pang mga post'),
            style: GoogleFonts.outfit(
              color: Colors.grey.withOpacity(0.5),
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            L10n.translate(context, en: 'Be the first to share something!', tl: 'Maging una sa pagbabahagi!'),
            style: GoogleFonts.outfit(
              color: Colors.grey.withOpacity(0.4),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPostCard(Map<String, dynamic> post) {
    return PostCard(post: post);
  }

  Widget _buildCreatePostSection(BuildContext context) {
    return GestureDetector(
      onTap: () => _showCreatePostSheet(context),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(
              color: Theme.of(context).brightness == Brightness.dark
                  ? AppTheme.border
                  : Colors.black12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Create a Post...',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
                ),
              ),
            ),
            const SizedBox(width: 12),
            const Icon(Icons.image_outlined, color: AppTheme.textSecondary),
          ],
        ),
      ),
    );
  }

  Widget _buildNotificationIcon() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: supabase
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', supabase.auth.currentUser?.id ?? '')
          .order('created_at', ascending: false),
      builder: (context, snapshot) {
        final notifications = snapshot.data ?? [];
        final unreadCount = notifications.where((n) => n['is_read'] == false).length;
        
        return GestureDetector(
          onTap: _showNotificationsSheet,
          child: Stack(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.05) : const Color(0xFFF1F3F6),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.notifications_outlined,
                  color: isDark ? Colors.white70 : Colors.black87,
                  size: 22,
                ),
              ),
              if (unreadCount > 0)
                Positioned(
                  top: 0,
                  right: 0,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                    child: Text(
                      '$unreadCount',
                      style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showNotificationsSheet() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E263D) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white12 : Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Notifications',
                    style: GoogleFonts.outfit(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await supabase
                          .from('notifications')
                          .update({'is_read': true})
                          .eq('user_id', supabase.auth.currentUser?.id ?? '');
                    },
                    child: Text('Mark all as read', style: TextStyle(color: AppTheme.primary)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<List<Map<String, dynamic>>>(
                stream: supabase
                    .from('notifications')
                    .stream(primaryKey: ['id'])
                    .eq('user_id', supabase.auth.currentUser?.id ?? '')
                    .order('created_at', ascending: false),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final notifications = snapshot.data ?? [];
                  if (notifications.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.notifications_none_rounded, size: 64, color: isDark ? Colors.white10 : Colors.black.withOpacity(0.1)),
                          const SizedBox(height: 16),
                          Text('No notifications yet', style: GoogleFonts.outfit(color: isDark ? Colors.white38 : Colors.black38)),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: notifications.length,
                    itemBuilder: (context, index) {
                      final notif = notifications[index];
                      final bool isRead = notif['is_read'] ?? false;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: isRead 
                            ? (isDark ? Colors.white.withOpacity(0.02) : Colors.black.withOpacity(0.01))
                            : (isDark ? AppTheme.primary.withOpacity(0.05) : AppTheme.primary.withOpacity(0.02)),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: isRead ? Colors.transparent : AppTheme.primary.withOpacity(0.1),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: _getNotifColor(notif['type']).withOpacity(0.1),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(_getNotifIcon(notif['type']), color: _getNotifColor(notif['type']), size: 20),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notif['title'],
                                    style: GoogleFonts.outfit(
                                      fontWeight: isRead ? FontWeight.w500 : FontWeight.bold,
                                      color: isDark ? Colors.white : Colors.black87,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    notif['content'],
                                    style: GoogleFonts.outfit(
                                      fontSize: 13,
                                      color: isDark ? Colors.white60 : Colors.black54,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    DateFormat('MMM d, h:mm a').format(DateTime.parse(notif['created_at'])),
                                    style: GoogleFonts.outfit(fontSize: 10, color: isDark ? Colors.white24 : Colors.black26),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _getNotifIcon(String type) {
    switch (type) {
      case 'swap': return Icons.handshake_rounded;
      case 'radar': return Icons.radar_rounded;
      default: return Icons.info_rounded;
    }
  }

  Color _getNotifColor(String type) {
    switch (type) {
      case 'swap': return const Color(0xFF00E676);
      case 'radar': return const Color(0xFFFF9800);
      default: return const Color(0xFF0091D5);
    }
  }

  void _showCreatePostSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: const CreatePostSheet(),
      ),
    );
  }
}
