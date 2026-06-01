import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/widgets/create_post_sheet.dart';
import 'dart:ui' as ui;
import 'dart:typed_data';
import 'dart:async';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geotransact_habit_tracker/providers/map_focus_provider.dart';
import 'package:geotransact_habit_tracker/providers/navigation_provider.dart';
import 'package:geotransact_habit_tracker/providers/wishlist_provider.dart';
import 'package:geotransact_habit_tracker/utils/location_utils.dart';



class MapScreen extends ConsumerStatefulWidget {
  final VoidCallback? onMessage;
  const MapScreen({super.key, this.onMessage});

  @override
  ConsumerState<MapScreen> createState() => _MapScreenState();
}

class SafeZone {
  final String id;
  final String name;
  final String type;
  final double latitude;
  final double longitude;

  const SafeZone({
    required this.id,
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
  });
}

class _MapScreenState extends ConsumerState<MapScreen>
    with SingleTickerProviderStateMixin {
  // gmaps.GoogleMapController? googleMapController;
  final flutterMapController = MapController();
  final ll.LatLng _center = const ll.LatLng(14.3976, 120.9416);
  List<Map<String, dynamic>> _posts = [];
  Map<String, dynamic>? _selectedPost;
  final supabase = Supabase.instance.client;

  dynamic _currentPosition;
  bool _isScanning = false;
  double _scanRadiusKm = 10.0;
  String? _userAvatarUrl;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  StreamSubscription? _positionSubscription;
  dynamic googleMapController; // Dummy for Windows
  Map<String, String> _userAvatars = {}; // userId -> avatarUrl

  // Predefined Safe Zones (Verified Meetup Spots)
  final List<SafeZone> _safeZones = [
    const SafeZone(
      id: 'sz1',
      name: 'SM City Bacoor - Verified Spot',
      type: 'Mall',
      latitude: 14.4533,
      longitude: 120.9483,
    ),
    const SafeZone(
      id: 'sz2',
      name: '7-Eleven Tanza - Verified Spot',
      type: 'Convenience Store',
      latitude: 14.3976,
      longitude: 120.8524,
    ),
    const SafeZone(
      id: 'sz3',
      name: 'Barangay Hall Plaza - Safe Zone',
      type: 'Government',
      latitude: 14.3976,
      longitude: 120.9416,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _listenToPosts();
    _initializeLocation();
    _loadUserAvatar();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.5, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    _initializeProfileMarker();
    _initializeSafeZoneMarker();
  }

  Future<void> _initializeProfileMarker() async {
  }
  
  Future<void> _initializeSafeZoneMarker() async {
  }

  @override
  void dispose() {
    _pulseController.dispose();
    _positionSubscription?.cancel();
    // googleMapController?.dispose();
    super.dispose();
  }

  Future<void> _loadUserAvatar() async {
    final user = supabase.auth.currentUser;
    if (user == null) return;
    try {
      final userData = await supabase
          .from('users')
          .select('avatar_url')
          .eq('id', user.id)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _userAvatarUrl =
              userData?['avatar_url'] ?? user.userMetadata?['avatar_url'];
        });
      }
    } catch (_) {}
  }

  Future<void> _initializeLocation() async {
    // Location disabled for Windows stability
  }

  void _moveToCurrentLocation() {
    if (_currentPosition == null) return;
    final lat = _currentPosition!.latitude;
    final lng = _currentPosition!.longitude;

    // FlutterMap
    try {
      flutterMapController.move(ll.LatLng(lat, lng), 15.0);
    } catch (_) {}

    // GoogleMap animateCamera removed for Windows
  }

  void _scanNearby() {
    setState(() {
      _isScanning = !_isScanning;
    });
    if (_isScanning) {
      if (_currentPosition == null) {
        _initializeLocation();
      } else {
        _moveToCurrentLocation();
        
        // Scan for wishlist matches
        final matches = _filteredPosts.where((p) => _isWishlistMatch(p)).toList();
        if (matches.isNotEmpty) {
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  backgroundColor: const Color(0xFFFF9800),
                  behavior: SnackBarBehavior.floating,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                  content: Row(
                    children: [
                      const Icon(Icons.radar_rounded, color: Colors.white),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Radar detected ${matches.length} matches for your wishlist!',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }
          });
        }
      }
    }
  }

  List<Map<String, dynamic>> get _filteredPosts {
    final searchPos = _currentPosition ?? _center;
    final currentUser = Supabase.instance.client.auth.currentUser;

    return _posts.where((p) {
      // Exclude own posts
      if (currentUser != null && p['user_id'] == currentUser.id) return false;
      
      if (p['latitude'] == null || p['longitude'] == null) return false;

      // Calculate distance relative to searchPos (current pos or map center)
      final double distanceInKm = LocationUtils.distanceInKm(
        lat1: searchPos.latitude,
        lon1: searchPos.longitude,
        lat2: (p['latitude'] as num).toDouble(),
        lon2: (p['longitude'] as num).toDouble(),
      );

      // Poster's strict visibility limit
      final visibilityRadiusKm = p['visibility_radius']?.toDouble() ?? 5.0;
      if (distanceInKm > visibilityRadiusKm) return false;
      
      // Check for completion and status
      if (p['is_completed'] == true) return false;
      if (p['status'] != null && p['status'] != 'active') return false;

      // Check for expiration
      if (p['is_flash'] == true && p['expires_at'] != null) {
        final expiresAt = DateTime.parse(p['expires_at']).toUtc();
        if (expiresAt.isBefore(DateTime.now().toUtc())) return false;
      }

      return distanceInKm <= _scanRadiusKm;
    }).toList();
  }

  bool _isWishlistMatch(Map<String, dynamic> post) {
    final wishlist = ref.watch(wishlistProvider);
    if (wishlist.isEmpty) return false;

    final content = (post['content'] ?? '').toString().toLowerCase();
    return wishlist.any((keyword) => content.contains(keyword.toLowerCase()));
  }

  void _listenToPosts() {
    supabase.from('posts').stream(primaryKey: ['id']).listen((posts) {
      if (mounted) {
        setState(() {
          _posts = posts;
        });

        // Fetch missing avatars for posters
        for (final post in posts) {
          final userId = post['user_id'];
          if (userId != null && !_userAvatars.containsKey(userId)) {
            _fetchUserAvatar(userId);
          }
        }
      }
    });
  }

  Future<void> _fetchUserAvatar(String userId) async {
    // Prevent duplicate fetches
    if (_userAvatars[userId] != null) return;
    _userAvatars[userId] = 'loading'; 

    try {
      final userData = await supabase
          .from('users')
          .select('avatar_url')
          .eq('id', userId)
          .maybeSingle();

      if (userData != null) {
        final avatarUrl = userData['avatar_url'] as String?;
        if (avatarUrl != null && avatarUrl.isNotEmpty) {
          if (mounted) {
            setState(() {
              _userAvatars[userId] = avatarUrl;
            });
            /*
            // Also generate marker for Google Maps
            final marker = await _getCircularBitmapDescriptor(avatarUrl);
            if (mounted) {
              setState(() {
                _userMarkersCache[userId] = marker;
              });
            }
            */
          }
        }
      }
    } catch (e) {
      debugPrint('Error fetching avatar for $userId: $e');
    }
  }

  void _onMapCreated(dynamic controller) {
    // googleMapController = controller;
  }

  @override
  Widget build(BuildContext context) {
    // Listen for focus changes
    ref.listen(mapFocusProvider, (previous, next) {
      if (next != null) {
        final lat = next['latitude'] as double?;
        final lng = next['longitude'] as double?;
        if (lat != null && lng != null) {
          setState(() {
            _selectedPost = next;
          });
          Future.delayed(const Duration(milliseconds: 100), () {
            try {
              flutterMapController.move(ll.LatLng(lat, lng), 16.0);
            } catch (_) {}
          });
        }
      }
    });

    final bool isMobileOrWeb = kIsWeb ||

        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.android);

    return Stack(
      children: [
        // Use FlutterMap on Windows
        _buildFlutterMap(),

        // Nearby Radar Header Card
        Positioned(
          top: 16,
          left: 16,
          right: 16,
          child: _buildRadarHeader(),
        ),

        // Recenter Button
        Positioned(
          bottom: 120,
          right: 20,
          child: FloatingActionButton(
            heroTag: 'recenter_btn',
            onPressed: _moveToCurrentLocation,
            backgroundColor: Theme.of(context).brightness == Brightness.dark
                ? AppTheme.surface
                : Colors.white,
            elevation: 4,
            child: Icon(Icons.my_location_rounded,
                color: Theme.of(context).brightness == Brightness.dark
                    ? Colors.white70
                    : Colors.black87),
          ),
        ),

        // Selected Post Popup
        if (_selectedPost != null) _buildPostPopup(),
      ],
    );
  }

  Widget _buildRadarHeader() {
    final itemCount = _filteredPosts.length;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Material(
      color: Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _scanNearby,
            borderRadius: BorderRadius.circular(24),
            child: Ink(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.surface : Colors.white.withOpacity(0.95),
                borderRadius: BorderRadius.circular(24),
                border: isDark ? Border.all(color: Colors.white10) : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 15,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Nearby Radar',
                        style: GoogleFonts.outfit(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : const Color(0xFF00384D),
                        ),
                      ),
                      Text(
                        '$itemCount items around you',
                        style: GoogleFonts.outfit(
                          fontSize: 13,
                          color: isDark ? Colors.white54 : Colors.black45,
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      AnimatedBuilder(
                        animation: _pulseAnimation,
                        builder: (context, child) {
                          return Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: const Color(0xFF00E676)
                                  .withOpacity(_pulseAnimation.value),
                              shape: BoxShape.circle,
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Live',
                        style: GoogleFonts.outfit(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF00E676),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          // Distance Selector
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [1, 2, 5, 10, 20].map((km) {
                final isSelected = _scanRadiusKm == km.toDouble();
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text('${km}km'),
                    selected: isSelected,
                    onSelected: (val) {
                      setState(() {
                        _scanRadiusKm = km.toDouble();
                      });
                      _moveToCurrentLocation();
                    },
                    backgroundColor: isDark ? Colors.white.withOpacity(0.05) : Colors.white70,
                    selectedColor: const Color(0xFF0091D5).withOpacity(0.2),
                    checkmarkColor: const Color(0xFF0091D5),
                    labelStyle: GoogleFonts.outfit(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      color: isSelected ? const Color(0xFF0091D5) : (isDark ? Colors.white70 : Colors.black87),
                    ),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  /// A Flutter-drawn satellite-style radar map for web preview (no API key needed)
  Widget _buildFlutterMap() {
    return FlutterMap(
      mapController: flutterMapController,
      options: MapOptions(
        initialCenter: _center,
        initialZoom: 16.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.example.geotransact',
        ),
        CircleLayer(
          circles: [
            // Single Radar Scan Circle around the user (or fallback center)
            CircleMarker(
              point: ll.LatLng(
                  (_currentPosition?.latitude ?? _center.latitude),
                  (_currentPosition?.longitude ?? _center.longitude)),
              radius: _scanRadiusKm * 1000,
              useRadiusInMeter: true,
              color: const Color(0xFF0091D5).withValues(alpha: 0.05),
              borderColor: const Color(0xFF0091D5).withValues(alpha: 0.2),
              borderStrokeWidth: 2,
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            if (_currentPosition != null)
              Marker(
                point: ll.LatLng(
                    _currentPosition!.latitude, _currentPosition!.longitude),
                width: 120,
                height: 120,
                child: AnimatedBuilder(
                  animation: _pulseAnimation,
                  builder: (context, child) {
                    return CustomPaint(
                      painter: RadarPulsePainter(
                        _pulseAnimation.value,
                        const Color(0xFF00B0FF),
                      ),
                      child: Center(
                        child: Container(
                          width: 45,
                          height: 45,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.2),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              )
                            ],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(25),
                            child: _userAvatarUrl != null
                                ? Image.network(
                                    _userAvatarUrl!,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                        Icons.person,
                                        color: AppTheme.primary),
                                  )
                                : const Icon(Icons.person,
                                    color: AppTheme.primary),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ..._filteredPosts
                .where((p) =>
                    p['latitude'] != null &&
                    p['longitude'] != null &&
                    (p['is_sale'] == true || p['is_swap'] == true))
                .map((post) {
              final isSale = post['is_sale'] == true;
              final userId = post['user_id'];
              final avatarUrl = _userAvatars[userId];

              return Marker(
                point: ll.LatLng(
                    post['latitude'] as double, post['longitude'] as double),
                width: 45,
                height: 45,
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedPost = post;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: isSale ? const Color(0xFF0091D5) : Colors.orange,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: _isWishlistMatch(post)
                            ? const Color(0xFFFF9800)
                            : (post['is_flash'] == true
                                ? Colors.redAccent
                                : Colors.white),
                        width: post['is_flash'] == true || _isWishlistMatch(post) ? 3 : 2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(25),
                      child: avatarUrl != null && avatarUrl != 'loading'
                          ? Image.network(
                              avatarUrl,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) => Icon(
                                isSale ? Icons.payments : Icons.swap_horiz,
                                color: Colors.white,
                                size: 14,
                              ),
                            )
                          : Icon(
                              isSale ? Icons.payments : Icons.swap_horiz,
                              color: Colors.white,
                              size: 14,
                            ),
                    ),
                  ),
                ),
              );
            }),
            ..._safeZones.map((sz) {
              return Marker(
                point: ll.LatLng(sz.latitude, sz.longitude),
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Safe Zone: ${sz.name}\n${sz.type}'),
                        backgroundColor: const Color(0xFF00E676),
                        duration: const Duration(seconds: 3),
                      ),
                    );
                  },
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF00E676),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Colors.black26, blurRadius: 4)
                      ],
                    ),
                    child: const Icon(Icons.shield_rounded,
                        color: Colors.white, size: 20),
                  ),
                ),
              );
            }),
          ],
        ),
      ],
    );
  }

  // GoogleMap build removed for Windows

  Widget _buildPostPopup() {
    if (_selectedPost == null) return const SizedBox.shrink();

    final post = _selectedPost!;
    final isSale = post['is_sale'] == true;
    final content = post['content'] ?? '';
    final imageUrl = post['image_url'];
    final locationName = post['location_name'] ?? 'Unknown location';

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Positioned(
      bottom: 160,
      left: 20,
      right: 20,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.cardBackground : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 10,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (isSale ? AppTheme.saleBlue : Colors.orange)
                        .withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: isSale ? AppTheme.saleBlue : Colors.orange),
                  ),
                  child: Text(
                    isSale ? 'For Sale' : 'For Swap',
                    style: TextStyle(
                      color: isSale ? AppTheme.saleBlue : Colors.orange,
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                    ),
                  ),
                ),
                if (_isWishlistMatch(post))
                  Container(
                    margin: const EdgeInsets.only(left: 8),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF9800).withOpacity(0.2),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFF9800)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.radar_rounded,
                            size: 14, color: Color(0xFFFF9800)),
                        SizedBox(width: 4),
                        Text(
                          'WISHLIST MATCH',
                          style: TextStyle(
                            color: Color(0xFFE65100),
                            fontWeight: FontWeight.w900,
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                const Spacer(),
                IconButton(
                  onPressed: () => setState(() => _selectedPost = null),
                  icon: const Icon(Icons.close, size: 20, color: Colors.grey),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (imageUrl != null)
              Container(
                height: 120,
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  image: DecorationImage(
                    image: NetworkImage(imageUrl),
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            Text(
              content,
              style: GoogleFonts.outfit(
                color: isDark ? Colors.white : Colors.black87,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.location_on_rounded,
                    color: Colors.redAccent, size: 14),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    locationName,
                    style: GoogleFonts.outfit(
                        color: isDark ? Colors.white38 : Colors.grey,
                        fontSize: 12),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 45,
              child: ElevatedButton.icon(
                onPressed: widget.onMessage,
                icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                label: const Text('Message'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // gmaps helper methods removed for Windows
}

class RadarPulsePainter extends CustomPainter {
  final double progress;
  final Color color;

  RadarPulsePainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()
      ..color = color.withOpacity(1.0 - progress)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0;

    // Draw three ripples
    for (int i = 0; i < 3; i++) {
        final p = (progress + (i * 0.33)) % 1.0;
        final radius = (size.width / 2) * p;
        final ripplePaint = Paint()
          ..color = color.withOpacity(1.0 - p)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0;
        canvas.drawCircle(center, radius, ripplePaint);

        final fillPaint = Paint()
          ..color = color.withOpacity((1.0 - p) * 0.1)
          ..style = PaintingStyle.fill;
        canvas.drawCircle(center, radius, fillPaint);
    }
  }

  @override
  bool shouldRepaint(RadarPulsePainter oldDelegate) => true;
}
