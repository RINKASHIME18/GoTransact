import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/widgets/create_post_sheet.dart';
import 'package:geotransact_habit_tracker/screens/public_profile_screen.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/widgets/post_card.dart';
import 'package:geotransact_habit_tracker/utils/location_utils.dart';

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
    // Try to get location from a free IP geolocation API as fallback when GPS unavailable
    setState(() => _isLocating = true);
    try {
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
    } catch (_) {
      // Location unavailable — radius filter will be greyed out but won't crash
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Theme.of(context).brightness == Brightness.dark
          ? AppTheme.background
          : const Color(0xFFF9FAFC),
      child: Column(
        children: [
          // Search & Categories Section
          _buildHeaderSection(),

          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _postsStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                      child:
                          CircularProgressIndicator(color: AppTheme.primary));
                }

                if (snapshot.hasError) {
                  return Center(
                      child: Text('Error: ${snapshot.error}',
                          style: const TextStyle(color: Colors.red)));
                }

                final allPosts = snapshot.data ?? [];

                // Client-side filtering
                final posts = allPosts.where((post) {
                  // 1. Exclude own posts
                  final currentUser = supabase.auth.currentUser;
                  if (currentUser != null && post['user_id'] == currentUser.id) return false;

                  // 2. Category Filter


                  if (_selectedCategory != 'All' &&
                      post['category'] != _selectedCategory) {
                    return false;
                  }

                  // 2. Type Filter (All, For Sale, Swap, Both)
                  final bool isSale = post['is_sale'] == true;
                  final bool isSwap = post['is_swap'] == true;

                  if (_selectedFilter == 'For Sale' && !isSale) return false;
                  if (_selectedFilter == 'Swap' && !isSwap) return false;
                  if (_selectedFilter == 'Both' && (!isSale || !isSwap))
                    return false;

                  // 3. Search Filter
                  final query = _searchController.text.toLowerCase();
                  if (query.isNotEmpty) {
                    final title =
                        (post['content'] ?? '').toString().toLowerCase();
                    final desc =
                        (post['description'] ?? '').toString().toLowerCase();
                    if (!title.contains(query) && !desc.contains(query))
                      return false;
                  }

                  // 4. Flash Expiration Filter
                  if (post['is_flash'] == true && post['expires_at'] != null) {
                    final expiresAt = DateTime.parse(post['expires_at']).toUtc();
                    if (expiresAt.isBefore(DateTime.now().toUtc())) return false;
                  }

                  // 5. Completion Filter
                  if (post['is_completed'] == true) return false;

                  // 6. Status Filter (Only show active posts)
                  if (post['status'] != null && post['status'] != 'active') return false;

                  // 7. Visibility Radius & Search Radius Filter
                  if (_userLat != null && _userLng != null) {
                    final lat = post['latitude'];
                    final lng = post['longitude'];
                    if (lat == null || lng == null) return false;
                    
                    final dist = LocationUtils.distanceInKm(
                      lat1: _userLat!,
                      lon1: _userLng!,
                      lat2: (lat as num).toDouble(),
                      lon2: (lng as num).toDouble(),
                    );
                    
                    // Poster's strict visibility limit
                    final visibilityRadius = post['visibility_radius']?.toDouble() ?? 5.0;
                    if (dist > visibilityRadius) return false;

                    // Viewer's search radius limit
                    if (_selectedRadius != null && dist > _selectedRadius!) return false;
                  }

                  return true;
                }).toList();

                if (posts.isEmpty) {
                  return _buildEmptyState();
                }

                return GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.65,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                  ),
                  itemCount: posts.length,
                  itemBuilder: (context, index) {
                    final post = posts[index];
                    return PostCard(post: post);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderSection() {
    final currentUser = supabase.auth.currentUser;

    return Container(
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
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0091D5).withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.change_circle_rounded,
                        color: Color(0xFF0091D5),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      'Geotransact',
                      style: GoogleFonts.outfit(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).brightness == Brightness.dark
                            ? Colors.white
                            : Colors.black87,
                      ),
                    ),
                  ],
                ),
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
                        radius: 20,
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
                  hintText: 'Search nearby items...',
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
            height: 50,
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
            'No posts yet',
            style: GoogleFonts.outfit(
              color: Colors.grey.withOpacity(0.5),
              fontSize: 16,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Be the first to share something!',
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
