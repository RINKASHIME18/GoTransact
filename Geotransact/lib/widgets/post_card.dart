import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';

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
          title: Text('Report Post', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons.map((reason) => RadioListTile<String>(
              title: Text(reason, style: GoogleFonts.outfit(fontSize: 14)),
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
          .select('name, full_name, avatar_url')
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

        return InkWell(
          onTap: () {
            Future.delayed(const Duration(milliseconds: 50), () {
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
          borderRadius: BorderRadius.circular(24),
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).brightness == Brightness.dark
                  ? const Color(0xFF1E263D)
                  : Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: imageUrl != null
                              ? Image.network(
                                  imageUrl,
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                    color: Colors.grey[200],
                                    child:
                                        const Icon(Icons.image_not_supported),
                                  ),
                                )
                              : Container(color: Colors.grey[200]),
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.4),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  post['is_sale'] == true
                                      ? Icons.payments
                                      : Icons.swap_horiz,
                                  color: const Color(0xFF4FC3F7),
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  post['is_sale'] == true ? 'For Sale' : 'Swap',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (post['image_urls'] != null && (post['image_urls'] as List).length > 1)
                          Positioned(
                            bottom: 12,
                            right: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.collections_rounded, color: Colors.white, size: 12),
                                  const SizedBox(width: 4),
                                  Text(
                                    '${(post['image_urls'] as List).length}',
                                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (post['is_flash'] == true)
                          Positioned(
                            top: 12,
                            right: 45, // Adjusted for Report icon
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withOpacity(0.9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white24),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.redAccent.withOpacity(0.3),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  )
                                ],
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.bolt_rounded,
                                      color: Colors.white, size: 14),
                                  const SizedBox(width: 4),
                                  Text(
                                    'FLASH',
                                    style: GoogleFonts.outfit(
                                      color: Colors.white,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (post['status'] == 'deleted' || post['status'] == 'pending')
                          Positioned(
                            top: 45,
                            left: 12,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: (post['status'] == 'deleted' ? Colors.red : Colors.orange).withOpacity(0.9),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.white24),
                              ),
                              child: Text(
                                post['status'] == 'deleted' ? 'DELETED' : 'PENDING APPROVAL',
                                style: GoogleFonts.outfit(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.3),
                              shape: BoxShape.circle,
                            ),
                            child: PopupMenuButton<String>(
                              icon: const Icon(Icons.more_vert, color: Colors.white, size: 20),
                              padding: EdgeInsets.zero,
                                onSelected: (value) {
                                  if (value == 'report') {
                                    Future.delayed(
                                        const Duration(milliseconds: 50), () {
                                      if (mounted) _showReportDialog();
                                    });
                                  }
                                },
                              itemBuilder: (context) => [
                                const PopupMenuItem(
                                  value: 'report',
                                  child: Row(
                                    children: [
                                      Icon(Icons.flag_rounded, color: Colors.red, size: 20),
                                      SizedBox(width: 8),
                                      Text('Report Post'),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 4,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  content,
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: Theme.of(context).brightness ==
                                            Brightness.dark
                                        ? Colors.white
                                        : Colors.black87,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (post['is_sale'] == true)
                                Text(
                                  price,
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: const Color(0xFF0091D5),
                                  ),
                                ),
                            ],
                          ),
                          Row(
                            children: [
                              const Icon(Icons.location_on,
                                  color: Colors.grey, size: 14),
                              const SizedBox(width: 4),
                              Expanded(
                                child: post['location_name'] != null &&
                                        (post['location_name'] as String)
                                            .isNotEmpty
                                    ? Text(
                                        post['location_name'],
                                        style: const TextStyle(
                                            color: Colors.grey, fontSize: 12),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      )
                                    : (post['latitude'] != null &&
                                            post['longitude'] != null
                                        ? LocationLabel(
                                            latitude: (post['latitude'] as num)
                                                .toDouble(),
                                            longitude:
                                                (post['longitude'] as num)
                                                    .toDouble(),
                                          )
                                        : const Text(
                                            'Unknown Location',
                                            style: TextStyle(
                                                color: Colors.grey,
                                                fontSize: 12),
                                          )),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white.withOpacity(0.1)
                                      : const Color(0xFFF1F3F6),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                      color: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.white10
                                          : Colors.black12),
                                ),
                                child: Text(
                                  'New',
                                  style: TextStyle(
                                      color: Theme.of(context).brightness ==
                                              Brightness.dark
                                          ? Colors.white70
                                          : Colors.black87,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ),
                          const Divider(height: 16, color: Colors.black12),
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 14,
                                backgroundImage: avatarUrl != null
                                    ? NetworkImage(avatarUrl)
                                    : null,
                                child: avatarUrl == null
                                    ? const Icon(Icons.person, size: 14)
                                    : null,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? Colors.white
                                            : Colors.black,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    Text(
                                      timeStr,
                                      style: const TextStyle(
                                          fontSize: 10, color: Colors.grey),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).brightness ==
                                          Brightness.dark
                                      ? Colors.white.withOpacity(0.1)
                                      : const Color(0xFFF1F3F6),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.shield_outlined,
                                        size: 10, color: Colors.grey),
                                    const SizedBox(width: 2),
                                    Text('New',
                                        style: TextStyle(
                                            fontSize: 9,
                                            color:
                                                Theme.of(context).brightness ==
                                                        Brightness.dark
                                                    ? Colors.white54
                                                    : Colors.grey)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
            style: GoogleFonts.outfit(color: Colors.grey, fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
