import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/providers/navigation_provider.dart';

import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/widgets/create_post_sheet.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:geotransact_habit_tracker/providers/map_focus_provider.dart';
import 'package:geotransact_habit_tracker/screens/public_profile_screen.dart';

import 'package:geotransact_habit_tracker/screens/seller_chat_screen.dart';

class ItemDetailScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> post;
  const ItemDetailScreen({super.key, required this.post});

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends ConsumerState<ItemDetailScreen> {
  final supabase = Supabase.instance.client;
  final _commentController = TextEditingController();
  List<Map<String, dynamic>> _comments = [];
  bool _isLiked = false;
  int _likeCount = 0;
  bool _isSubmittingComment = false;
  int _currentImageIndex = 0;
  late Future<Map<String, dynamic>?> _sellerProfileFuture;

  @override
  void initState() {
    super.initState();
    _loadLikeState();
    _loadComments();
    _subscribeToComments();
    _sellerProfileFuture = supabase.from('users').select().eq('id', widget.post['user_id']).maybeSingle();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadLikeState() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    final postId = widget.post['id'];

    if (postId == null) return;

    try {
      final countResponse =
          await supabase.from('post_likes').select('id').eq('post_id', postId);

      final userLikeResponse = await supabase
          .from('post_likes')
          .select()
          .eq('post_id', postId)
          .eq('user_id', userId)
          .maybeSingle();

      if (mounted) {
        setState(() {
          _likeCount = countResponse.length;
          _isLiked = userLikeResponse != null;
        });
      }
    } catch (e) {
      debugPrint('Error fetching likes: $e');
    }
  }

  bool _isLiking = false;

  Future<void> _toggleLike() async {
    if (_isLiking) return;
    
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    final postId = widget.post['id'];
    if (postId == null) return;

    final wasLiked = _isLiked;
    final prevCount = _likeCount;

    setState(() {
      _isLiked = !_isLiked;
      _likeCount = _isLiked ? _likeCount + 1 : (_likeCount > 0 ? _likeCount - 1 : 0);
      _isLiking = true;
    });

    try {
      if (!wasLiked) {
        await supabase.from('post_likes').insert({
          'post_id': postId,
          'user_id': userId,
        });
      } else {
        await supabase
            .from('post_likes')
            .delete()
            .eq('post_id', postId)
            .eq('user_id', userId);
      }
      HapticFeedback.lightImpact();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLiked = wasLiked;
          _likeCount = prevCount;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating like: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLiking = false);
      }
    }
  }


  Future<void> _loadComments() async {
    try {
      final postId = widget.post['id']?.toString() ?? '';
      final data = await supabase
          .from('comments')
          .select('*, users(name, avatar_url)')
          .eq('post_id', postId)
          .order('created_at', ascending: true);
      if (mounted)
        setState(() => _comments = List<Map<String, dynamic>>.from(data));
    } catch (_) {}
  }

  void _subscribeToComments() {
    final postId = widget.post['id']?.toString() ?? '';
    supabase
        .from('comments')
        .stream(primaryKey: ['id'])
        .eq('post_id', postId)
        .order('created_at', ascending: true)
        .listen((data) {
          if (mounted) setState(() => _comments = data);
        });
  }

  Future<void> _submitComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null) return;

    setState(() => _isSubmittingComment = true);
    try {
      await supabase.from('comments').insert({
        'post_id': widget.post['id'],
        'user_id': currentUser.id,
        'content': text,
      });
      _commentController.clear();
    } catch (_) {
    } finally {
      if (mounted) setState(() => _isSubmittingComment = false);
    }
  }

  void _showShareSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = widget.post['content'] ?? 'Item';
    final postId = widget.post['id']?.toString() ?? '';
    final link = 'https://geotransact.app/post/$postId';

    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Text('Share Listing',
                style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                    color: isDark ? Colors.white : Colors.black87)),
            const SizedBox(height: 24),
            _buildShareOption(context, isDark, Icons.link_rounded, 'Copy Link',
                const Color(0xFF0091D5), () {
              Clipboard.setData(ClipboardData(text: link));
              Future.delayed(const Duration(milliseconds: 50), () {
                if (ctx.mounted) Navigator.pop(ctx);
              });
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                  content: Text('Link copied!'),
                  backgroundColor: Color(0xFF0091D5)));
            }),
            const SizedBox(height: 12),
            _buildShareOption(
                context,
                isDark,
                Icons.chat_bubble_outline_rounded,
                'Share via Chat',
                Colors.green, () {
              Future.delayed(const Duration(milliseconds: 50), () {
                if (ctx.mounted) Navigator.pop(ctx);
              });
              Share.share('Check out this listing: $title\n$link');
            }),
            const SizedBox(height: 12),
            _buildShareOption(
                context, isDark, Icons.share_rounded, 'Share...', Colors.indigo,
                () {
              Future.delayed(const Duration(milliseconds: 50), () {
                if (ctx.mounted) Navigator.pop(ctx);
              });
              Share.share(
                  'Check out this listing on Geotransact: $title\n$link');
            }),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildShareOption(BuildContext context, bool isDark, IconData icon,
      String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 14),
            Text(label,
                style: GoogleFonts.outfit(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white : Colors.black87)),
          ],
        ),
      ),
    );
  }

  void _showReportSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reasons = [
      'Scam / Fraud',
      'Harassment',
      'No-show for meetup',
      'Illegal / Prohibited items',
      'Misleading information',
      'Inappropriate content',
      'Other'
    ];

    String? selectedReason;
    final descriptionController = TextEditingController();
    bool isSubmitting = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 24,
              right: 24,
              top: 24,
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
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
                        color: isDark ? Colors.white24 : Colors.black12,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Icon(Icons.flag_rounded, color: Colors.redAccent, size: 24),
                      const SizedBox(width: 12),
                      Text(
                        'Report User',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 20,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Help us keep GeoTransact safe. Select a reason and provide details below.',
                    style: GoogleFonts.outfit(
                      color: isDark ? Colors.white54 : Colors.black54,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 24),
                  
                  // Reason Dropdown/Selection
                  Text(
                    'REASON',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white38 : Colors.black38,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedReason,
                        hint: Text('Select a reason', style: GoogleFonts.outfit(fontSize: 14, color: isDark ? Colors.white38 : Colors.black38)),
                        isExpanded: true,
                        dropdownColor: isDark ? const Color(0xFF1E263D) : Colors.white,
                        style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
                        items: reasons.map((r) => DropdownMenuItem(
                          value: r,
                          child: Text(r),
                        )).toList(),
                        onChanged: (val) {
                          setSheetState(() => selectedReason = val);
                        },
                      ),
                    ),
                  ),
                  
                  const SizedBox(height: 20),
                  
                  // Details Field
                  Text(
                    'DETAILS',
                    style: GoogleFonts.outfit(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white38 : Colors.black38,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: descriptionController,
                    maxLines: 3,
                    style: GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
                    decoration: InputDecoration(
                      hintText: 'Tell us more about what happened...',
                      hintStyle: GoogleFonts.outfit(color: isDark ? Colors.white24 : Colors.black26, fontSize: 14),
                      filled: true,
                      fillColor: isDark ? const Color(0xFF2D3548) : const Color(0xFFF1F3F6),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  
                  const SizedBox(height: 32),
                  
                  // Submit Button
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: (selectedReason == null || isSubmitting)
                          ? null
                          : () async {
                              setSheetState(() => isSubmitting = true);
                              
                              final currentUserId = supabase.auth.currentUser?.id;
                              final reportedUserId = widget.post['user_id'];
                              
                              if (currentUserId == null) return;
                              
                              try {
                                await supabase.from('user_reports').insert({
                                  'reporter_id': currentUserId,
                                  'reported_user_id': reportedUserId,
                                  'reason_category': selectedReason,
                                  'description': descriptionController.text.trim(),
                                  'status': 'Pending',
                                });
                                
                                if (ctx.mounted) Navigator.pop(ctx);
                                
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Thank you, our team will investigate.',
                                        style: GoogleFonts.outfit(fontWeight: FontWeight.w600),
                                      ),
                                      backgroundColor: const Color(0xFF0091D5),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    ),
                                  );
                                }
                              } catch (e) {
                                setSheetState(() => isSubmitting = false);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text('Error submitting report: $e')),
                                  );
                                }
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      child: isSubmitting
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : Text('Submit Report', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final imageUrl = post['image_url'];
    final title = post['content'] ?? 'Item Details';
    final price = post['price'] != null ? '₱${post['price']}' : '₱0';
    final location = post['location_name'] ?? 'Makati City';
    final createdAt = DateTime.parse(post['created_at']).toLocal();
    final timeStr = _getTimeAgo(createdAt);
    final userId = post['user_id'];

    return Scaffold(
      backgroundColor:
          isDark ? const Color(0xFF0A0E21) : const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back,
              color: isDark ? Colors.white70 : Colors.black54),
          onPressed: () {
            Future.delayed(Duration.zero, () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: const SizedBox.shrink(),
        actions: [
          CircleAvatar(
            radius: 18,
            backgroundColor: Colors.blue.withValues(alpha: 0.1),
            child: const Text('M',
                style: TextStyle(
                    color: Color(0xFF0091D5), fontWeight: FontWeight.bold)),
          ),
          const SizedBox(width: 16),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Image / Carousel
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: Container(
                  width: double.infinity,
                  height: 300,
                  color: isDark ? const Color(0xFF1E263D) : Colors.grey[200],
                  child: Builder(
                    builder: (context) {
                      final List? imageUrls = post['image_urls'];
                      if (imageUrls != null && imageUrls.isNotEmpty) {
                        return Stack(
                          children: [
                            PageView.builder(
                              itemCount: imageUrls.length,
                              onPageChanged: (index) {
                                setState(() => _currentImageIndex = index);
                              },
                              itemBuilder: (context, index) {
                                return Image.network(
                                  imageUrls[index],
                                  fit: BoxFit.cover,
                                  width: double.infinity,
                                  height: 300,
                                );
                              },
                            ),
                            if (imageUrls.length > 1)
                              Positioned(
                                bottom: 15,
                                left: 0,
                                right: 0,
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: List.generate(
                                    imageUrls.length,
                                    (index) => Container(
                                      width: 8,
                                      height: 8,
                                      margin: const EdgeInsets.symmetric(horizontal: 4),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _currentImageIndex == index
                                            ? const Color(0xFF0091D5)
                                            : Colors.white.withOpacity(0.5),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      } else if (imageUrl != null) {
                        return Image.network(imageUrl, fit: BoxFit.cover, width: double.infinity, height: 300);
                      } else {
                        return const Icon(Icons.image, size: 80, color: Colors.grey);
                      }
                    },
                  ),
                ),
              ),
            ),

            // Item Content
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Compact Profile Section
                  FutureBuilder<Map<String, dynamic>?>(
                    future: _sellerProfileFuture,
                    builder: (context, snapshot) {
                      final profile = snapshot.data;
                      final name = profile?['name'] ?? profile?['full_name'] ?? 'Seller';
                      final avatarUrl = profile?['avatar_url'];

                      return GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          // Using zero-delay to avoid mouse tracker conflict
                          Future.delayed(Duration.zero, () {
                            if (context.mounted) {
                              Navigator.push(context, PageRouteBuilder(
                                pageBuilder: (context, animation, secondaryAnimation) => PublicProfileScreen(userId: userId),
                                transitionsBuilder: (context, animation, secondaryAnimation, child) {
                                  return FadeTransition(opacity: animation, child: child);
                                },
                              ));
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 12.0, top: 4.0),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundColor: const Color(0xFFE3F2FD),
                                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                                child: avatarUrl == null
                                    ? Text(
                                        name.isNotEmpty ? name[0].toUpperCase() : 'S',
                                        style: const TextStyle(color: Color(0xFF0091D5), fontWeight: FontWeight.bold, fontSize: 12),
                                      )
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                name,
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: isDark ? Colors.white : Colors.black87,
                                ),
                              ),
                              if (profile?['is_id_verified'] == true) ...[
                                const SizedBox(width: 4),
                                const Icon(Icons.verified_rounded,
                                    color: Color(0xFF00B4D8), size: 16),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                  
                  // Badge & Price
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                            color: const Color(0xFFE3F2FD),
                            borderRadius: BorderRadius.circular(12)),
                        child: Text(
                            post['is_sale'] == true ? 'For Sale' : 'Swap',
                            style: GoogleFonts.outfit(
                                color: const Color(0xFF0091D5),
                                fontWeight: FontWeight.bold,
                                fontSize: 14)),
                      ),
                      if (post['is_sale'] == true)
                        Text(price,
                            style: GoogleFonts.outfit(
                                color: const Color(0xFF0091D5),
                                fontWeight: FontWeight.bold,
                                fontSize: 32)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(title,
                      style: GoogleFonts.outfit(
                          fontSize: 24,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white : Colors.black87)),
                  const SizedBox(height: 12),

                  // Info Badges
                  Wrap(
                    spacing: 8,
                    children: [
                      _buildInfoBadge(Icons.location_on_outlined, location),
                      _buildInfoBadge(Icons.check_circle_outline, 'Like New'),
                      _buildInfoBadge(Icons.access_time, timeStr),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Description
                  Text(
                    post['description'] ??
                        'Excellent condition, barely used. Comes with original box and accessories.',
                    style: GoogleFonts.outfit(
                        fontSize: 15,
                        color: isDark ? Colors.white70 : Colors.black54,
                        height: 1.5),
                  ),
                  const SizedBox(height: 24),                  // Map Preview
                  if (post['latitude'] != null && post['longitude'] != null) ...[
                    const SizedBox(height: 12),
                    GestureDetector(
                        onTap: () {
                          Future.delayed(Duration.zero, () {
                            if (!context.mounted) return;
                            ref.read(mapFocusProvider.notifier).state = post;
                            ref.read(navigationProvider.notifier).setIndex(1);
                            Navigator.pop(context);
                          });
                        },
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              height: 180,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                border: Border.all(
                                    color: isDark ? Colors.white10 : Colors.black12),
                              ),
                              child: FlutterMap(
                                options: MapOptions(
                                  initialCenter: ll.LatLng(
                                      post['latitude'] as double,
                                      post['longitude'] as double),
                                  initialZoom: 13.0,
                                  interactiveFlags: InteractiveFlag.none,
                                ),
                                children: [
                                  TileLayer(
                                    urlTemplate:
                                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                    userAgentPackageName: 'com.example.geotransact',
                                    tileBuilder: (context, tileWidget, tile) {
                                      // Optional: Apply a color filter to make it look "darker" or more curated if needed
                                      return isDark 
                                        ? ColorFiltered(
                                            colorFilter: const ColorFilter.matrix([
                                              -1, 0, 0, 0, 255,
                                              0, -1, 0, 0, 255,
                                              0, 0, -1, 0, 255,
                                              0, 0, 0, 1, 0,
                                            ]),
                                            child: tileWidget,
                                          )
                                        : tileWidget;
                                    },
                                  ),
                                  CircleLayer(
                                    circles: [
                                      CircleMarker(
                                        point: ll.LatLng(
                                            post['latitude'] as double,
                                            post['longitude'] as double),
                                        radius: (post['visibility_radius']?.toDouble() ?? 5.0) * 1000, // Dynamic radius in meters
                                        useRadiusInMeter: true,
                                        color: const Color(0xFF0091D5).withValues(alpha: 0.1),
                                        borderColor: const Color(0xFF0091D5).withValues(alpha: 0.5),
                                        borderStrokeWidth: 2,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            location,
                            style: GoogleFonts.outfit(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                          Text(
                            'Location is approximate',
                            style: GoogleFonts.outfit(
                              fontSize: 13,
                              color: isDark ? Colors.white38 : Colors.black38,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],

                  // Seller Card


                  FutureBuilder<Map<String, dynamic>?>(
                    future: supabase
                        .from('users')
                        .select()
                        .eq('id', userId)
                        .maybeSingle(),
                    builder: (context, snapshot) {
                      final profile = snapshot.data;
                      final name =
                          profile?['name'] ?? profile?['full_name'] ?? 'Seller';
                      final avatarUrl = profile?['avatar_url'];

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF1E263D) : Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: isDark ? Colors.white10 : Colors.black12),
                          boxShadow: [
                            BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 10,
                                offset: const Offset(0, 4))
                          ],
                        ),
                        child: Column(children: [
                          Row(children: [
                            Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  Future.delayed(Duration.zero, () {
                                    if (context.mounted) {
                                      Navigator.push(context, MaterialPageRoute(
                                        builder: (context) => PublicProfileScreen(userId: userId),
                                      ));
                                    }
                                  });
                                },
                                child: Row(children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: const Color(0xFFE3F2FD),
                                    backgroundImage: avatarUrl != null
                                        ? NetworkImage(avatarUrl)
                                        : null,
                                    child: avatarUrl == null
                                        ? Text(
                                            name.isNotEmpty
                                                ? name[0].toUpperCase()
                                                : 'S',
                                            style: const TextStyle(
                                                color: Color(0xFF0091D5),
                                                fontWeight: FontWeight.bold))
                                        : null,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(name,
                                                  style: GoogleFonts.outfit(
                                                      fontWeight: FontWeight.bold,
                                                      fontSize: 16,
                                                      color: isDark
                                                          ? Colors.white
                                                          : Colors.black87)),
                                            ),
                                            if (profile?['is_id_verified'] ==
                                                true) ...[
                                              const SizedBox(width: 4),
                                              const Icon(Icons.verified_rounded,
                                                  color: Color(0xFF00B4D8),
                                                  size: 18),
                                            ],
                                          ],
                                        ),
                                        Text('Tap to view profile',
                                            style: GoogleFonts.outfit(
                                                color: isDark
                                                    ? Colors.white38
                                                    : Colors.black38,
                                                fontSize: 12)),
                                      ])),
                                ]),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              onPressed: () {
                                Future.delayed(Duration.zero, () {
                                  if (context.mounted) {
                                    Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => SellerChatScreen(
                                            postId: post['id'],
                                            sellerId: userId,
                                            sellerName: name,
                                            sellerAvatarUrl: avatarUrl,
                                            itemTitle: title,
                                          ),
                                        ));
                                  }
                                });
                              },
                              icon: const Icon(Icons.chat_bubble_outline, size: 16),
                              label: const Text('Chat'),
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF1F3F6),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(children: [
                              Icon(Icons.shield_outlined,
                                  color:
                                      isDark ? Colors.white38 : Colors.black38,
                                  size: 20),
                              const SizedBox(width: 8),
                              Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('New User',
                                        style: GoogleFonts.outfit(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13,
                                            color: isDark
                                                ? Colors.white70
                                                : Colors.black87)),
                                    Text('No reviews yet',
                                        style: GoogleFonts.outfit(
                                            fontSize: 11,
                                            color: isDark
                                                ? Colors.white38
                                                : Colors.black38)),
                                  ]),
                            ]),
                          ),
                        ]),
                      );
                    },
                  ),
                  const SizedBox(height: 24),

                  // ── Like / Share / Flag Row ──
                  Row(children: [
                    // Like Button
                    Expanded(
                      child: GestureDetector(
                        onTap: _toggleLike,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color: _isLiked
                                ? Colors.redAccent.withValues(alpha: 0.1)
                                : (isDark
                                    ? const Color(0xFF1E263D)
                                    : Colors.white),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color: _isLiked
                                    ? Colors.redAccent
                                    : (isDark
                                        ? Colors.white10
                                        : Colors.black12)),
                          ),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 300),
                                  transitionBuilder: (child, anim) =>
                                      ScaleTransition(
                                          scale: anim, child: child),
                                  child: Icon(
                                    _isLiked
                                        ? Icons.favorite_rounded
                                        : Icons.favorite_border_rounded,
                                    key: ValueKey(_isLiked),
                                    color: _isLiked
                                        ? Colors.redAccent
                                        : (isDark
                                            ? Colors.white70
                                            : Colors.black54),
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                    '$_likeCount Like${_likeCount == 1 ? '' : 's'}',
                                    style: GoogleFonts.outfit(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: _isLiked
                                            ? Colors.redAccent
                                            : (isDark
                                                ? Colors.white
                                                : Colors.black87))),
                              ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Share Button
                    Expanded(
                      child: GestureDetector(
                        onTap: () => _showShareSheet(context),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          decoration: BoxDecoration(
                            color:
                                isDark ? const Color(0xFF1E263D) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                                color:
                                    isDark ? Colors.white10 : Colors.black12),
                          ),
                          child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.share_outlined,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black54,
                                    size: 20),
                                const SizedBox(width: 8),
                                Text('Share',
                                    style: GoogleFonts.outfit(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                        color: isDark
                                            ? Colors.white
                                            : Colors.black87)),
                              ]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Flag Button
                    GestureDetector(
                      onTap: () => _showReportSheet(context),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color:
                              isDark ? const Color(0xFF1E263D) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: isDark ? Colors.white10 : Colors.black12),
                        ),
                        child: const Icon(Icons.flag_outlined,
                            color: Colors.redAccent, size: 24),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 32),

                  // ── Comments Section ──
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Comments (${_comments.length})',
                          style: GoogleFonts.outfit(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : Colors.black87)),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Comment Input
                  Row(children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF2D3548)
                              : const Color(0xFFF1F3F6),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: TextField(
                          controller: _commentController,
                          style: GoogleFonts.outfit(
                              color: isDark ? Colors.white : Colors.black87),
                          decoration: InputDecoration(
                            hintText: 'Write a comment...',
                            hintStyle: GoogleFonts.outfit(
                                color: isDark ? Colors.white38 : Colors.black38,
                                fontSize: 14),
                            border: InputBorder.none,
                          ),
                          onSubmitted: (_) => _submitComment(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    GestureDetector(
                      onTap: _isSubmittingComment ? null : _submitComment,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                              colors: [Color(0xFF0091D5), Color(0xFF00C6FF)]),
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: _isSubmittingComment
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    color: Colors.white, strokeWidth: 2))
                            : const Icon(Icons.send_rounded,
                                color: Colors.white, size: 20),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 16),

                  // Comments List
                  if (_comments.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(children: [
                          Icon(Icons.chat_bubble_outline,
                              size: 40,
                              color: isDark ? Colors.white12 : Colors.black12),
                          const SizedBox(height: 8),
                          Text('No comments yet. Be the first!',
                              style: GoogleFonts.outfit(
                                  color:
                                      isDark ? Colors.white38 : Colors.black38,
                                  fontSize: 14)),
                        ]),
                      ),
                    )
                  else
                    ..._comments
                        .map((comment) => _buildCommentCard(comment, isDark)),

                  const SizedBox(height: 40),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: isDark ? const Color(0xFF1E263D) : Colors.white,
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _buildNavItem(Icons.home_outlined, 'Feed', 0),
            _buildNavItem(Icons.map_outlined, 'Radar', 1),
            _buildNavItem(Icons.chat_bubble_outline_rounded, 'Chat', 2),
            _buildNavItem(Icons.person_outline_rounded, 'Profile', 3),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Future.delayed(const Duration(milliseconds: 50), () {
            if (!context.mounted) return;
            showModalBottomSheet(
              context: context,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              builder: (ctx) => Padding(
                padding: EdgeInsets.only(
                    bottom: MediaQuery.of(ctx).viewInsets.bottom),
                child: const CreatePostSheet(),
              ),
            );
          });
        },
        backgroundColor: const Color(0xFF0091D5),

        elevation: 4,
        child: const Icon(Icons.add_rounded, size: 35, color: Colors.white),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
    );
  }

  Widget _buildCommentCard(Map<String, dynamic> comment, bool isDark) {
    final user = comment['users'] as Map<String, dynamic>?;
    final name = user?['name'] ?? 'User';
    final avatarUrl = user?['avatar_url'];
    final content = comment['content'] ?? '';
    final createdAt = comment['created_at'] != null
        ? DateTime.parse(comment['created_at']).toLocal()
        : DateTime.now();
    final timeStr = _getTimeAgo(createdAt);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: const Color(0xFFE3F2FD),
            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
            child: avatarUrl == null
                ? Text(name.isNotEmpty ? name[0].toUpperCase() : 'U',
                    style: const TextStyle(
                        color: Color(0xFF0091D5),
                        fontWeight: FontWeight.bold,
                        fontSize: 12))
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF2D3548) : Colors.white,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
                boxShadow: [
                  BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 6,
                      offset: const Offset(0, 2))
                ],
              ),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(name,
                              style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color:
                                      isDark ? Colors.white : Colors.black87)),
                          Text(timeStr,
                              style: GoogleFonts.outfit(
                                  fontSize: 11,
                                  color: isDark
                                      ? Colors.white38
                                      : Colors.black38)),
                        ]),
                    const SizedBox(height: 4),
                    Text(content,
                        style: GoogleFonts.outfit(
                            fontSize: 14,
                            color: isDark ? Colors.white70 : Colors.black54,
                            height: 1.4)),
                  ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoBadge(IconData icon, String label) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF1F3F6),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: isDark ? Colors.white38 : Colors.black38),
        const SizedBox(width: 4),
        Text(label,
            style: GoogleFonts.outfit(
                color: isDark ? Colors.white70 : Colors.black54, fontSize: 12)),
      ]),
    );
  }

  Widget _buildNavItem(IconData icon, String label, int index) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: () {
        Future.delayed(Duration.zero, () {
          if (!context.mounted) return;
          ref.read(navigationProvider.notifier).setIndex(index);
          Navigator.popUntil(context, (route) => route.isFirst);
        });
      },
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, color: isDark ? Colors.white54 : Colors.black45, size: 24),
          Text(label,
              style: TextStyle(
                  fontSize: 10,
                  color: isDark ? AppTheme.textSecondary : Colors.black45)),
        ]),
      ),
    );
  }

  String _getTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours}h ago';
    return '${difference.inDays}d ago';
  }
}
