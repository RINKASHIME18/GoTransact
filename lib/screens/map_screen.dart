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
import 'package:geotransact_habit_tracker/screens/seller_chat_screen.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geolocator/geolocator.dart';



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
  final double safeScore;
  final int transactionCount;
  final bool isVerified;

  const SafeZone({
    required this.id,
    required this.name,
    required this.type,
    required this.latitude,
    required this.longitude,
    this.safeScore = 0.0,
    this.transactionCount = 0,
    this.isVerified = false,
  });

  factory SafeZone.fromMap(Map<String, dynamic> map) {
    return SafeZone(
      id: map['id']?.toString() ?? '',
      name: map['name'] ?? 'Unknown Spot',
      type: map['type'] ?? 'Verified Spot',
      latitude: (map['latitude'] as num).toDouble(),
      longitude: (map['longitude'] as num).toDouble(),
      safeScore: (map['safe_score'] as num?)?.toDouble() ?? 0.0,
      transactionCount: map['transaction_count'] ?? 0,
      isVerified: map['is_verified'] ?? false,
    );
  }
}

class _MapScreenState extends ConsumerState<MapScreen>
    with SingleTickerProviderStateMixin {
  // gmaps.GoogleMapController? googleMapController;
  final flutterMapController = MapController();
  final ll.LatLng _center = const ll.LatLng(14.3976, 120.9416);
  List<Map<String, dynamic>> _posts = [];
  Map<String, dynamic>? _selectedPost;
  final supabase = Supabase.instance.client;

  Position? _currentPosition;
  bool _isScanning = false;
  double _scanRadiusKm = 10.0;
  String? _userAvatarUrl;
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  StreamSubscription? _positionSubscription;
  dynamic googleMapController; // Dummy for Windows
  Map<String, String> _userAvatars = {}; // userId -> avatarUrl
  List<SafeZone> _dynamicSafeZones = [];
  bool _isLoadingSafeZones = false;
  Map<String, dynamic>? _sellerMetadata;
  bool _isLoadingSeller = false;

  Future<void> _fetchSafeZones() async {
    if (_isLoadingSafeZones) return;
    setState(() => _isLoadingSafeZones = true);

    try {
      final data = await supabase.from('safe_zones').select();
      if (mounted) {
        setState(() {
          _dynamicSafeZones = (data as List).map((e) => SafeZone.fromMap(e)).toList();
          _isLoadingSafeZones = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching safe zones: $e');
      if (mounted) setState(() => _isLoadingSafeZones = false);
    }
  }

  Future<void> _fetchSellerMetadata(String userId) async {
    setState(() {
      _isLoadingSeller = true;
      _sellerMetadata = null;
    });

    try {
      // Fetch user profile
      final userResponse = await supabase
          .from('users')
          .select('full_name, avatar_url, bio')
          .eq('id', userId)
          .maybeSingle();

      // Fetch transaction counts (Active and Completed)
      final postsResponse = await supabase
          .from('posts')
          .select('status, is_completed')
          .eq('user_id', userId);

      final posts = postsResponse as List;
      final activeCount = posts.where((p) => (p['status'] ?? 'active') == 'active' && p['is_completed'] != true).length;
      final completedCount = posts.where((p) => p['is_completed'] == true || p['status'] == 'completed').length;

      if (mounted) {
        setState(() {
          _sellerMetadata = {
            ...?userResponse,
            'active_listings': activeCount,
            'completed_swaps': completedCount,
          };
          _isLoadingSeller = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching seller metadata: $e');
      if (mounted) setState(() => _isLoadingSeller = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _listenToPosts();
    _initializeLocation();
    _loadUserAvatar();
    _fetchSafeZones();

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
    bool serviceEnabled;
    LocationPermission permission;

    // Check if location services are enabled.
    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location services are disabled. Please enable them.')),
        );
      }
      return;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Location permissions are denied')),
          );
        }
        return;
      }
    }

    if (permission == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Location permissions are permanently denied, we cannot request permissions.')),
        );
      }
      return;
    }

    // Get current location
    try {
      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (mounted) {
        setState(() {
          _currentPosition = position;
        });
        _moveToCurrentLocation();
      }

      // Listen for position changes
      _positionSubscription?.cancel();
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).listen((Position position) {
        if (mounted) {
          setState(() {
            _currentPosition = position;
          });
        }
      });
    } catch (e) {
      debugPrint('Error getting location: $e');
    }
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
    final double searchLat = _currentPosition?.latitude ?? _center.latitude;
    final double searchLng = _currentPosition?.longitude ?? _center.longitude;
    final currentUser = Supabase.instance.client.auth.currentUser;

    return _posts.where((p) {
      // Exclude own posts
      if (currentUser != null && p['user_id'] == currentUser.id) return false;
      
      if (p['latitude'] == null || p['longitude'] == null) return false;

      // Calculate distance relative to current pos or map center
      final double distanceInKm = LocationUtils.distanceInKm(
        lat1: searchLat,
        lon1: searchLng,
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
          left: 0,
          right: 0,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _buildRadarHeader(),
              ),
            ),
          ),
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
              children: [1, 2, 5, 10].map((km) {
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
          urlTemplate: 'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
          subdomains: const ['a', 'b', 'c', 'd'],
          userAgentPackageName: 'com.example.geotransact',
          retinaMode: RetinaMode.isHighDensity(context),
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
              color: const Color(0xFF0091D5).withOpacity(0.08),
              borderColor: const Color(0xFF0091D5).withOpacity(0.4),
              borderStrokeWidth: 2,
            ),
            // The Animated geofence pulse ring
            CircleMarker(
              point: ll.LatLng(
                  (_currentPosition?.latitude ?? _center.latitude),
                  (_currentPosition?.longitude ?? _center.longitude)),
              radius: (_scanRadiusKm * 1000) * (0.1 + (0.9 * _pulseAnimation.value)),
              useRadiusInMeter: true,
              color: const Color(0xFF00E5FF).withOpacity(0.05 * (1.0 - _pulseAnimation.value)),
              borderColor: const Color(0xFF00E5FF).withOpacity(0.3 * (1.0 - _pulseAnimation.value)),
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
              final itemImageUrl = post['image_url'];
              
              final double distanceInKm = LocationUtils.distanceInKm(
                lat1: (_currentPosition?.latitude ?? _center.latitude),
                lon1: (_currentPosition?.longitude ?? _center.longitude),
                lat2: post['latitude'] as double,
                lon2: post['longitude'] as double,
              );

              return Marker(
                point: ll.LatLng(post['latitude'] as double, post['longitude'] as double),
                width: 60,
                height: 80, // Taller to accommodate distance label
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      _selectedPost = {
                        ...post,
                        'computed_distance': distanceInKm,
                      };
                    });
                    if (post['user_id'] != null) {
                      _fetchSellerMetadata(post['user_id']);
                    }
                  },
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          color: isSale ? const Color(0xFF0091D5) : Colors.orange,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _isWishlistMatch(post)
                                ? const Color(0xFFFF9800)
                                : (post['is_flash'] == true ? Colors.redAccent : Colors.white),
                            width: post['is_flash'] == true || _isWishlistMatch(post) ? 3 : 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(25),
                          child: (itemImageUrl != null)
                              ? Image.network(
                                  itemImageUrl,
                                  width: 45,
                                  height: 45,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => _buildAvatarOrIcon(avatarUrl, isSale),
                                )
                              : _buildAvatarOrIcon(avatarUrl, isSale),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.black.withOpacity(0.7),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Text(
                          distanceInKm < 1 
                            ? '${(distanceInKm * 1000).toInt()}m' 
                            : '${distanceInKm.toStringAsFixed(1)}km',
                          style: GoogleFonts.outfit(
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
            ..._dynamicSafeZones.map((sz) {
              return Marker(
                point: ll.LatLng(sz.latitude, sz.longitude),
                width: 40,
                height: 40,
                child: GestureDetector(
                  onTap: () {
                    _showSafeZoneDetails(sz);
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      color: sz.isVerified ? const Color(0xFF00E676) : Colors.amber,
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 4)
                      ],
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      sz.isVerified ? Icons.shield_rounded : Icons.location_on_rounded,
                      color: Colors.white, 
                      size: 20
                    ),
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
        decoration: BoxDecoration(
          color: isDark ? AppTheme.cardBackground : Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.3),
              blurRadius: 15,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // User Identity Bar (Enhancement 1 & 2)
            InkWell(
              onTap: () {
                if (post['user_id'] != null) {
                  _showProfileModal(post['user_id']);
                }
              },
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withOpacity(0.03) : const Color(0xFFF8F9FA),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border(bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12)),
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: AppTheme.primary.withOpacity(0.1),
                      backgroundImage: _sellerMetadata?['avatar_url'] != null ? NetworkImage(_sellerMetadata!['avatar_url']) : null,
                      child: _sellerMetadata?['avatar_url'] == null ? const Icon(Icons.person, size: 20, color: AppTheme.primary) : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                _sellerMetadata?['full_name'] ?? 'Loading...',
                                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: isDark ? Colors.white : Colors.black87),
                              ),
                              if ((_sellerMetadata?['karma_points'] ?? 0) > 50) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified_rounded, color: Color(0xFF00E676), size: 14),
                              ],
                            ],
                          ),
                          if (post['computed_distance'] != null)
                            Text(
                              '${post['computed_distance'].toStringAsFixed(1)}km away from you',
                              style: GoogleFonts.outfit(
                                fontSize: 12,
                                color: const Color(0xFF00E5FF),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          Text(
                            _isLoadingSeller ? 'Calculating trust...' : '${_sellerMetadata?['active_listings'] ?? 0} Active Listing | ${_sellerMetadata?['completed_swaps'] ?? 0} Completed Swaps',
                            style: GoogleFonts.outfit(fontSize: 11, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.grey, size: 20),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (isSale ? AppTheme.saleBlue : Colors.orange).withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isSale ? AppTheme.saleBlue : Colors.orange),
                        ),
                        child: Text(
                          isSale ? 'For Sale' : 'For Swap',
                          style: TextStyle(color: isSale ? AppTheme.saleBlue : Colors.orange, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                      IconButton(
                        onPressed: () => setState(() {
                          _selectedPost = null;
                          _sellerMetadata = null;
                        }),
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
                        image: DecorationImage(image: NetworkImage(imageUrl), fit: BoxFit.cover),
                      ),
                    ),
                  Text(
                    content,
                    style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87, fontSize: 16, fontWeight: FontWeight.bold),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.location_on_rounded, color: Colors.redAccent, size: 14),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          locationName,
                          style: GoogleFonts.outfit(color: isDark ? Colors.white38 : Colors.grey, fontSize: 12),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => SellerChatScreen(
                              postId: post['id'] ?? '',
                              sellerId: post['user_id'] ?? '',
                              sellerName: _sellerMetadata?['full_name'] ?? 'User',
                              itemTitle: post['content'] ?? 'Untitled Item',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.chat_bubble_rounded, size: 20),
                      label: Text('Send Message', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shadowColor: AppTheme.primary.withOpacity(0.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSafeZoneDetails(SafeZone sz) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.shield_rounded, color: Color(0xFF00E676), size: 16),
                      const SizedBox(width: 6),
                      Text(
                        sz.isVerified ? 'VERIFIED SAFE ZONE' : 'COMMUNITY SPOT',
                        style: GoogleFonts.outfit(
                          color: const Color(0xFF00E676),
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              sz.name,
              style: GoogleFonts.outfit(
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              sz.type,
              style: GoogleFonts.outfit(
                color: Colors.grey,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                _buildStat('Safe Score', '${sz.safeScore}/5.0', Icons.star_rounded, Colors.amber),
                const SizedBox(width: 24),
                _buildStat('Transactions', '${sz.transactionCount}+', Icons.handshake_rounded, Colors.blue),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Verified via crowdsourced data. All transactions here are protected by GeoTransact security protocols.',
              style: GoogleFonts.outfit(
                color: Colors.grey,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Back to Radar'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<Map<String, dynamic>> _fetchModalUser(String userId) async {
    final userResponse = await supabase.from('users').select().eq('id', userId).maybeSingle();
    final postsResponse = await supabase.from('posts').select('status, is_completed').eq('user_id', userId);
    final posts = postsResponse as List;
    final activeCount = posts.where((p) => (p['status'] ?? 'active') == 'active' && p['is_completed'] != true).length;
    final completedCount = posts.where((p) => p['is_completed'] == true || p['status'] == 'completed').length;
    return {
      ...?userResponse,
      'active_listings': activeCount,
      'completed_swaps': completedCount,
      'karma_points': userResponse?['karma_points'] ?? 0, // shown as "Geo Points"
      'avatar_url': userResponse?['avatar_url'],
      'full_name': userResponse?['full_name'] ?? 'User',
    };
  }

  void _showProfileModal(String userId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: BoxDecoration(
          color: Theme.of(context).brightness == Brightness.dark ? AppTheme.surface : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.withOpacity(0.3), borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 24),
            // Header fetching block
            FutureBuilder<Map<String, dynamic>>(
              future: _fetchModalUser(userId),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(vertical: 40),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                
                final meta = snapshot.data ?? {};
                
                return Column(
                  children: [
                    // Header Stats
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 40,
                            backgroundImage: meta['avatar_url'] != null ? NetworkImage(meta['avatar_url']) : null,
                            child: meta['avatar_url'] == null ? const Icon(Icons.person, size: 40) : null,
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  meta['full_name'] ?? 'User',
                                  style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(Icons.verified_user_rounded, color: AppTheme.primary, size: 14),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Community Verified',
                                      style: GoogleFonts.outfit(fontSize: 12, color: AppTheme.primary),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    // Stats Row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _buildProfileStat('Completed', '${meta['completed_swaps'] ?? 0}', Icons.handshake_rounded),
                          _buildProfileStat('Listing', '${meta['active_listings'] ?? 0}', Icons.list_alt_rounded),
                          _buildProfileStat('Geo Points', '${meta['karma_points'] ?? 0}', Icons.star_rounded),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 32),
            const Divider(height: 1),
            // Other Listings Header
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
              child: Text(
                'Other Active Listings',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            // Listings List
            Expanded(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: supabase
                    .from('posts')
                    .select()
                    .eq('user_id', userId)
                    .eq('status', 'active')
                    .neq('is_completed', true),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final posts = snapshot.data ?? [];
                  if (posts.isEmpty) {
                    return Center(child: Text('No other listings', style: GoogleFonts.outfit(color: Colors.grey)));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: posts.length,
                    itemBuilder: (context, index) {
                      final p = posts[index];
                      // Don't show the currently selected post
                      if (p['id'] == _selectedPost?['id']) return const SizedBox.shrink();
                      
                      return ListTile(
                        onTap: () {
                           Navigator.push(context, MaterialPageRoute(builder: (context) => ItemDetailScreen(post: p)));
                        },
                        leading: Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(8),
                            image: p['image_url'] != null ? DecorationImage(image: NetworkImage(p['image_url']), fit: BoxFit.cover) : null,
                            color: Colors.grey.withOpacity(0.1),
                          ),
                        ),
                        title: Text(p['content'] ?? 'Untitled', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, fontSize: 14)),
                        subtitle: Text(p['is_sale'] == true ? 'For Sale' : 'For Swap', style: GoogleFonts.outfit(fontSize: 12)),
                        trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileStat(String label, String value, IconData icon) {
    return Column(
      children: [
        Icon(icon, color: AppTheme.primary, size: 24),
        const SizedBox(height: 8),
        Text(value, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
        Text(label, style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey)),
      ],
    );
  }

  Widget _buildStat(String label, String value, IconData icon, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 6),
            Text(
              value,
              style: GoogleFonts.outfit(
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Text(
          label,
          style: GoogleFonts.outfit(
            color: Colors.grey,
            fontSize: 12,
          ),
        ),
      ],
    );
  }

  Widget _buildAvatarOrIcon(String? avatarUrl, bool isSale) {
    if (avatarUrl != null && avatarUrl != 'loading') {
      return Image.network(
        avatarUrl,
        width: 45,
        height: 45,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Icon(
          isSale ? Icons.payments : Icons.swap_horiz,
          color: Colors.white,
          size: 20,
        ),
      );
    }
    return Icon(
      isSale ? Icons.payments : Icons.swap_horiz,
      color: Colors.white,
      size: 20,
    );
  }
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
