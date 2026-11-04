import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/screens/seller_chat_screen.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/widgets/verified_badge.dart';
import 'package:intl/intl.dart';

class PublicProfileScreen extends ConsumerStatefulWidget {
  final String userId;
  const PublicProfileScreen({super.key, required this.userId});

  @override
  ConsumerState<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends ConsumerState<PublicProfileScreen> {
  final supabase = Supabase.instance.client;
  int _selectedTab = 0; // 0: Listings, 1: Reviews, 2: Wishlist
  
  // Real Stats State
  int _listingCount = 0;
  int _swapCount = 0;
  double _rating = 0.0;
  bool _isLoadingStats = true;
  bool _isFollowing = false;
  bool _isMe = false;

  @override
  void initState() {
    super.initState();
    _loadUserStats();
  }

  Future<void> _loadUserStats() async {
    try {
      final postsResponse = await supabase
          .from('posts')
          .select('status, is_completed')
          .eq('user_id', widget.userId);

      final posts = List<Map<String, dynamic>>.from(postsResponse);

      // 2. Fetch Average Rating
      final reviewsResponse = await supabase
          .from('reviews')
          .select('rating')
          .eq('receiver_id', widget.userId);
      
      final reviews = List<Map<String, dynamic>>.from(reviewsResponse);
      double avgRating = 0.0;
      if (reviews.isNotEmpty) {
        avgRating = reviews.map((r) => (r['rating'] as num).toDouble()).reduce((a, b) => a + b) / reviews.length;
      }

      // 3. Check if following
      final currentUser = supabase.auth.currentUser;
      bool following = false;
      bool isMe = false;
      if (currentUser != null) {
        isMe = currentUser.id == widget.userId;
        final followCheck = await supabase
            .from('follows')
            .select()
            .eq('follower_id', currentUser.id)
            .eq('following_id', widget.userId)
            .maybeSingle();
        following = followCheck != null;
      }

      if (mounted) {
        setState(() {
          _listingCount = posts.length;
          _swapCount = posts.where((p) => p['is_completed'] == true || p['status'] == 'completed').length;
          _rating = avgRating;
          _isFollowing = following;
          _isMe = isMe;
          _isLoadingStats = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingStats = false);
    }
  }

  Future<void> _toggleFollow() async {
    final currentUser = supabase.auth.currentUser;
    if (currentUser == null || _isMe) return;

    final wasFollowing = _isFollowing;
    setState(() => _isFollowing = !wasFollowing);

    try {
      if (wasFollowing) {
        await supabase
            .from('follows')
            .delete()
            .eq('follower_id', currentUser.id)
            .eq('following_id', widget.userId);
      } else {
        await supabase
            .from('follows')
            .insert({'follower_id': currentUser.id, 'following_id': widget.userId});
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isFollowing = wasFollowing);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error updating follow status: $e')),
        );
      }
    }
  }

  void _startChat(String name, String? avatarUrl) {
    if (_isMe) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => SellerChatScreen(
          postId: '', // General chat
          sellerId: widget.userId,
          sellerName: name,
          sellerAvatarUrl: avatarUrl,
          itemTitle: 'General Chat',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final backgroundColor = isDark ? const Color(0xFF0B0E11) : const Color(0xFFF9FAFC);

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded,
              color: isDark ? Colors.white : Colors.black87, size: 20),
          onPressed: () {
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: Text(
          'Profile',
          style: GoogleFonts.inter(
              color: isDark ? Colors.white : Colors.black87,
              fontWeight: FontWeight.w800,
              fontSize: 20),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            icon: Icon(Icons.flag_outlined, color: isDark ? Colors.white54 : Colors.black54),
            onPressed: _showReportDialog,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: supabase
            .from('users')
            .select('name, full_name, avatar_url, bio, is_id_verified')
            .eq('id', widget.userId)
            .maybeSingle(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }

          final userData = snapshot.data;
          if (userData == null) {
            return Center(child: Text('User not found', style: GoogleFonts.inter(color: Colors.white)));
          }

          final name = userData['name'] ?? userData['full_name'] ?? 'User';
          final bio = userData['bio'] ?? 'Keyboard enthusiast | Looking for tech swaps in Makati.';
          final avatarUrl = userData['avatar_url'];
          final isIdVerified = userData['is_id_verified'] == true;

          return Column(
            children: [
              // 1. Header & Trust Section
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 54,
                      backgroundColor: AppTheme.primary.withOpacity(0.1),
                      child: CircleAvatar(
                        radius: 50,
                        backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                        child: avatarUrl == null ? const Icon(Icons.person, size: 50, color: AppTheme.primary) : null,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          name,
                          style: GoogleFonts.inter(
                            fontSize: 28,
                            fontWeight: FontWeight.w900,
                            color: isDark ? Colors.white : Colors.black87,
                          ),
                        ),
                        if (isIdVerified) ...[
                          const SizedBox(width: 6),
                          const VerifiedBadge(size: 22, color: Color(0xFF00E5FF)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Stats Row
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildStatItem('$_listingCount', 'Listings'),
                        _buildStatDivider(),
                        _buildStatItem('$_swapCount', 'Swaps'),
                        _buildStatDivider(),
                        _buildStatItem(_rating > 0 ? '$_rating ⭐' : 'New', 'Rating'),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      bio,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        color: isDark ? Colors.white70 : Colors.black54,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),

              // 2. Action Bar
              if (!_isMe)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    children: [
                      Expanded(
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF00E5FF), Color(0xFF00B2FF)],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(25),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF00E5FF).withOpacity(0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: () => _startChat(name, avatarUrl),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              shadowColor: Colors.transparent,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                            ),
                            child: Text(
                              'Message',
                              style: GoogleFonts.inter(fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: OutlinedButton(
                            onPressed: _toggleFollow,
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(color: _isFollowing ? Colors.white24 : AppTheme.primary, width: 1.5),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                            ),
                            child: Text(
                              _isFollowing ? 'Following' : 'Follow',
                              style: GoogleFonts.inter(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                                color: _isFollowing ? (isDark ? Colors.white54 : Colors.black54) : AppTheme.primary,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 24),

              // 4. Tab Navigation
              _buildTabBar(isDark),

              // 3. Modern Feed Cards (Listings)
              Expanded(
                child: _selectedTab == 0 
                  ? _buildListingsView(isDark, name, avatarUrl)
                  : _selectedTab == 1 
                    ? _buildReviewsView(isDark)
                    : Center(
                        child: Text(
                          'Wishlist is empty',
                          style: GoogleFonts.inter(color: Colors.white38),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showReportDialog() {
    final reasons = ['Scam', 'Harassment', 'Fake Account', 'Inappropriate Bio', 'Other'];
    String selectedReason = reasons[0];

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF1E263D),
          title: Text('Report User', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: reasons.map((reason) => RadioListTile<String>(
              title: Text(reason, style: GoogleFonts.outfit(fontSize: 14, color: Colors.white70)),
              value: reason,
              groupValue: selectedReason,
              activeColor: AppTheme.primary,
              onChanged: (val) => setState(() => selectedReason = val!),
            )).toList(),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: Colors.white38))),
            ElevatedButton(
              onPressed: () async {
                await _submitReport(selectedReason);
                if (mounted) Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              child: const Text('Submit Report'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submitReport(String reason) async {
    final reporterId = supabase.auth.currentUser!.id;
    try {
      await supabase.from('user_reports').insert({
        'reporter_id': reporterId,
        'reported_user_id': widget.userId,
        'reason_category': reason,
        'description': 'Reported from profile page',
        'status': 'Pending',
        'severity_score': 3, // Default medium severity for user reports
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('User reported. Our moderators will review this account.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error submitting report: $e')),
        );
      }
    }
  }

  Widget _buildStatItem(String value, String label) {
    return Column(
      children: [
        Text(value, style: GoogleFonts.inter(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.white)),
        Text(label, style: GoogleFonts.inter(fontSize: 12, color: Colors.white38)),
      ],
    );
  }

  Widget _buildStatDivider() {
    return Container(
      height: 20,
      width: 1,
      margin: const EdgeInsets.symmetric(horizontal: 20),
      color: Colors.white12,
    );
  }

  Widget _buildTabBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceAround,
        children: [
          _buildTabItem('Listings', 0),
          _buildTabItem('Reviews', 1),
          _buildTabItem('Wishlist', 2),
        ],
      ),
    );
  }

  Widget _buildTabItem(String label, int index) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () {
        if (mounted) setState(() => _selectedTab = index);
      },
      child: Column(
        children: [
          Text(
            label,
            style: GoogleFonts.inter(
              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
              fontSize: 16,
              color: isSelected ? const Color(0xFF00E5FF) : Colors.white38,
            ),
          ),
          const SizedBox(height: 8),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 3,
            width: isSelected ? 40 : 0,
            decoration: BoxDecoration(
              color: const Color(0xFF00E5FF),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildListingsView(bool isDark, String name, String? avatarUrl) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: supabase
          .from('posts')
          .stream(primaryKey: ['id'])
          .eq('user_id', widget.userId)
          .order('created_at', ascending: false),
      builder: (context, postSnapshot) {
        if (postSnapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final posts = postSnapshot.data ?? [];
        if (posts.isEmpty) {
          return Center(child: Text('No posts yet', style: GoogleFonts.inter(color: Colors.grey)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: posts.length,
          itemBuilder: (context, index) {
            return _buildGlassPostCard(context, posts[index], name, avatarUrl);
          },
        );
      },
    );
  }

  Widget _buildReviewsView(bool isDark) {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: supabase
          .from('reviews')
          .select('*, reviewer:users!reviewer_id(name, avatar_url)')
          .eq('receiver_id', widget.userId)
          .order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final reviews = snapshot.data ?? [];
        if (reviews.isEmpty) {
          return Center(child: Text('No reviews yet', style: GoogleFonts.inter(color: Colors.white38)));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: reviews.length,
          itemBuilder: (context, index) {
            final review = reviews[index];
            final reviewer = review['reviewer'];
            final rating = (review['rating'] as num).toDouble();
            
            return Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.05),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 14,
                        backgroundImage: reviewer?['avatar_url'] != null ? NetworkImage(reviewer!['avatar_url']) : null,
                        child: reviewer?['avatar_url'] == null ? const Icon(Icons.person, size: 14) : null,
                      ),
                      const SizedBox(width: 10),
                      Text(reviewer?['name'] ?? 'User', style: GoogleFonts.inter(fontWeight: FontWeight.bold, color: Colors.white)),
                      const Spacer(),
                      Text('$rating ⭐', style: GoogleFonts.inter(color: Colors.amber, fontWeight: FontWeight.bold)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    review['comment'] ?? '',
                    style: GoogleFonts.inter(color: Colors.white70, fontSize: 14),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    DateFormat('MMM d, yyyy').format(DateTime.parse(review['created_at'])),
                    style: GoogleFonts.inter(color: Colors.white24, fontSize: 10),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildGlassPostCard(BuildContext context, Map<String, dynamic> post, String name, String? avatarUrl) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final content = post['content'] ?? 'Item';
    final imageUrl = post['image_url'];
    final price = post['price'] != null ? '₱${post['price']}' : 'Value/Price';
    
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05), // 5% base transparency
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1), width: 1),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Section
            Stack(
              children: [
                if (imageUrl != null)
                  Image.network(
                    imageUrl,
                    width: double.infinity,
                    height: 220,
                    fit: BoxFit.cover,
                  )
                else
                  Container(
                    height: 220,
                    width: double.infinity,
                    color: Colors.white12,
                    child: const Icon(Icons.image, size: 50, color: Colors.white24),
                  ),
                // Swap Pill
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      (post['is_sale'] == true && post['is_swap'] == true) ? 'Negotiable' :
                      (post['is_sale'] == true ? 'For Sale' : 'Swap'),
                      style: GoogleFonts.inter(
                        color: const Color(0xFF00E5FF),
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // Details Section
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    content,
                    style: GoogleFonts.inter(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        price,
                        style: GoogleFonts.inter(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF00E5FF),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: const BoxDecoration(color: Colors.white24, shape: BoxShape.circle),
                      ),
                      const SizedBox(width: 12),
                      const Icon(Icons.location_on_rounded, size: 14, color: Colors.white38),
                      const SizedBox(width: 4),
                      Text(
                        '2.5km away',
                        style: GoogleFonts.inter(
                          fontSize: 13,
                          color: Colors.white38,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
