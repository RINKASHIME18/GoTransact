import 'dart:ui';
import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/utils/responsive.dart';

class PostCard extends StatefulWidget {
  final Map<String, dynamic> post;
  const PostCard({super.key, required this.post});

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  final supabase = Supabase.instance.client;
  bool _isLiked = false;
  int _likeCount = 0;
  bool _isLiking = false;
  bool _isPressed = false;


  @override
  void initState() {
    super.initState();
    _fetchLikeData();
    _subscribeToLikes();
  }

  Future<void> _fetchLikeData() async {
    final userId = supabase.auth.currentUser!.id;
    final postId = widget.post['id'];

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

  void _subscribeToLikes() {
    supabase
        .from('post_likes')
        .stream(primaryKey: ['id'])
        .eq('post_id', widget.post['id'])
        .listen((data) {
          if (mounted) {
            setState(() {
              _likeCount = data.length;
            });
          }
        });
  }

  Future<void> _toggleLike() async {
    if (_isLiking) return;
    
    final userId = supabase.auth.currentUser!.id;
    final postId = widget.post['id'];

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


  void _showReportDialog() {
    final reasons = ['Scam', 'Harassment', 'Illegal Items', 'Inappropriate Content', 'Other'];
    String selectedReason = reasons[0];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: Text('Report Post', style: GoogleFonts.inter(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons.map((reason) => RadioListTile<String>(
              title: Text(reason, style: GoogleFonts.inter(fontSize: 14)),
              value: reason,
              groupValue: selectedReason,
              onChanged: (val) => setState(() => selectedReason = val!),
            )).toList(),
          ),
          actions: [
            TextButton(
                onPressed: () {
                  Future.delayed(const Duration(milliseconds: 50), () {
                    if (context.mounted) Navigator.pop(context);
                  });
                },
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await _submitReport(selectedReason);
                if (context.mounted) {
                  Future.delayed(const Duration(milliseconds: 50), () {
                    if (context.mounted) Navigator.pop(context);
                  });
                }
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red, foregroundColor: Colors.white),
              child: const Text('Submit Report'),
            ),
          ],

        ),
      ),
    );
  }

  Future<void> _submitReport(String reason) async {
    final userId = supabase.auth.currentUser!.id;
    try {
      await supabase.from('reports').insert({
        'reporter_id': userId,
        'reported_post_id': widget.post['id'],
        'reason': reason,
        'status': 'pending',
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Report submitted. Thank you for keeping Geotransact safe!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting report: \$e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final user = supabase.auth.currentUser!;
    final userId = post['user_id'];
    final content = post['content'] ?? '';
    final imageUrl = post['image_url'];
    final createdAt = DateTime.parse(post['created_at']).toLocal();
    final timeStr = _getTimeAgo(createdAt);
    final price = post['price'] != null ? '₱${post['price']}' : '₱0';

    return FutureBuilder<Map<String, dynamic>?>(
      future: supabase
          .from('users')
          .select('name, full_name, avatar_url, is_id_verified, is_f2f_verified')
          .eq('id', userId)
          .maybeSingle(),
      builder: (context, snapshot) {
        final profile = snapshot.data;
        final name = profile?['name'] ??
            profile?['full_name'] ??
            user.userMetadata?['full_name'] ??
            'User';
        final avatarUrl =
            profile?['avatar_url'] ?? user.userMetadata?['avatar_url'];
        final isIdVerified = profile?['is_id_verified'] == true;
        final isF2fVerified = profile?['is_f2f_verified'] == true;

        return GestureDetector(
          onTapDown: (_) => setState(() => _isPressed = true),
          onTapUp: (_) => setState(() => _isPressed = false),
          onTapCancel: () => setState(() => _isPressed = false),
          onTap: () {
            // Using a zero-duration delay to ensure navigation happens outside the current pointer event
            // loop turn, avoiding 'debugDuringDeviceUpdate' assertion errors on Windows/Desktop.
            Future.delayed(Duration.zero, () {
              if (context.mounted) {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => ItemDetailScreen(post: post),
                  ),
                );
              }
            });
          },
          child: AnimatedScale(
            scale: _isPressed ? 0.98 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeInOut,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16.w),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 10),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16.w),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? Colors.white.withOpacity(0.05)
                          : Colors.white.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(16.w),
                      border: Border.all(
                        color: Theme.of(context).brightness == Brightness.dark
                            ? const Color(0x1AFFFFFF) // #FFFFFF1A
                            : Colors.black.withOpacity(0.05),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Image Section
                        AspectRatio(
                          aspectRatio: 1,
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.vertical(top: Radius.circular(16.w)),
                                  child: imageUrl != null
                                      ? Image.network(
                                          imageUrl, 
                                          fit: BoxFit.cover,
                                          loadingBuilder: (context, child, loadingProgress) {
                                            if (loadingProgress == null) return child;
                                            return _buildSkeletonLoader();
                                          },
                                        )
                                      : _buildSkeletonLoader(),
                                ),
                              ),
                              // Premium Glass Badge
                              Positioned(
                                top: 12,
                                left: 12,
                                child: _buildGlassBadge(
                                  icon: post['is_sale'] == true ? Icons.payments_rounded : Icons.swap_horiz_rounded,
                                  label: post['is_sale'] == true ? 'For Sale' : 'Swap',
                                  color: AppTheme.primary,
                                ),
                              ),
                              // Multi-image indicator
                              if (post['image_urls'] != null && (post['image_urls'] as List).length > 1)
                                Positioned(
                                  bottom: 12,
                                  right: 12,
                                  child: _buildGlassBadge(
                                    icon: Icons.collections_rounded,
                                    label: '${(post['image_urls'] as List).length}',
                                    color: Colors.white,
                                  ),
                                ),
                              // Flash indicator
                              if (post['is_flash'] == true)
                                Positioned(
                                  top: 12,
                                  right: 12,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Colors.redAccent,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 14),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        
                        // Info Section
                        Padding(
                          padding: EdgeInsets.all(12.w),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                content,
                                style: GoogleFonts.inter(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16.sp,
                                  letterSpacing: -0.2,
                                  color: Theme.of(context).brightness == Brightness.dark ? Colors.white : Colors.black87,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              SizedBox(height: 4.h),
                              Row(
                                children: [
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        price,
                                        style: GoogleFonts.inter(
                                          fontWeight: FontWeight.w900,
                                          fontSize: 18.sp,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Icon(Icons.location_on_rounded, size: 14, color: Colors.grey.withOpacity(0.5)),
                                  const SizedBox(width: 4),
                                  Text(
                                    timeStr,
                                    style: GoogleFonts.inter(fontSize: 11, color: Colors.grey),
                                  ),
                                ],
                              ),
                              SizedBox(height: 8.h),
                              Divider(height: 1, thickness: 0.5, color: Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12),
                              SizedBox(height: 8.h),
                              Row(
                                children: [
                                  CircleAvatar(
                                    radius: 12.w,
                                    backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                                    child: avatarUrl == null ? const Icon(Icons.person, size: 12) : null,
                                  ),
                                  SizedBox(width: 8.w),
                                  Flexible(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            name,
                                            style: GoogleFonts.inter(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                       if (isIdVerified) ...[
                                         SizedBox(width: 4.w),
                                         const Icon(Icons.verified_rounded, color: Color(0xFF00E676), size: 12),
                                       ],
                                       if (isF2fVerified) ...[
                                         SizedBox(width: 4.w),
                                         const Icon(Icons.shield_rounded, color: Color(0xFFFF9800), size: 12),
                                       ],
                                      ],
                                    ),
                                  ),
                                  _buildActionIcon(Icons.favorite_border_rounded, () {}),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildGlassBadge({required IconData icon, required String label, required Color color}) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.black.withOpacity(0.3),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withOpacity(0.2)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: color, size: 12),
              const SizedBox(width: 4),
              Text(
                label,
                style: GoogleFonts.inter(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionIcon(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.grey.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 14, color: Colors.grey),
      ),
    );
  }

  Widget _buildSkeletonLoader() {
    return Container(
      width: double.infinity,
      height: double.infinity,
      color: Theme.of(context).brightness == Brightness.dark 
          ? Colors.white.withOpacity(0.05) 
          : Colors.black.withOpacity(0.05),
      child: Center(
        child: CircularProgressIndicator(
          color: AppTheme.primary.withOpacity(0.5),
          strokeWidth: 2,
        ),
      ),
    );
  }

  String _getTimeAgo(DateTime dateTime) {
    final difference = DateTime.now().difference(dateTime);
    if (difference.inHours < 1) return '${difference.inMinutes}m ago';
    if (difference.inHours < 24) return '${difference.inHours} hours ago';
    return '${difference.inDays} days ago';
  }
}

class LocationLabel extends StatefulWidget {
  final double latitude;
  final double longitude;

  const LocationLabel({
    super.key,
    required this.latitude,
    required this.longitude,
  });

  @override
  State<LocationLabel> createState() => _LocationLabelState();
}

class _LocationLabelState extends State<LocationLabel> {
  String _locationName = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadLocation();
  }

  Future<void> _loadLocation() async {
    try {
      final url = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?lat=${widget.latitude}&lon=${widget.longitude}&format=json&addressdetails=1',
      );
      final response = await http.get(url, headers: {
        'User-Agent': 'Geotransact/1.0',
      });

      if (response.statusCode == 200 && mounted) {
        final data = json.decode(response.body);
        final address = data['address'] as Map<String, dynamic>?;
        if (address != null) {
          final city = address['city'] ??
              address['town'] ??
              address['village'] ??
              address['municipality'] ??
              '';
          final state = address['state'] ?? '';
          final parts = <String>[
            if (city.toString().isNotEmpty) city.toString(),
            if (state.toString().isNotEmpty) state.toString(),
          ];
          setState(() {
            _locationName = parts.join(', ');
            _isLoading = false;
          });
        } else {
          setState(() => _isLoading = false);
        }
      } else {
        if (mounted) setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox.shrink();
    }
    if (_locationName.isEmpty) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        const Icon(Icons.location_on_rounded,
            color: Colors.redAccent, size: 12),
        const SizedBox(width: 2),
        Flexible(
          child: Text(
            _locationName,
            style: GoogleFonts.inter(color: Colors.grey, fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
