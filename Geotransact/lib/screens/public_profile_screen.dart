import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:intl/intl.dart';

class PublicProfileScreen extends StatelessWidget {
  final String userId;
  const PublicProfileScreen({super.key, required this.userId});

  @override
  Widget build(BuildContext context) {
    final supabase = Supabase.instance.client;

    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: isDark ? AppTheme.background : const Color(0xFFF9FAFC),
      appBar: AppBar(
        backgroundColor: isDark ? AppTheme.background : Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios,
              color: isDark ? Colors.white : Colors.black87, size: 20),
          onPressed: () {
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: Text(
          'Profile',
          style: GoogleFonts.outfit(
              color: isDark ? Colors.white : Colors.black87,
              fontWeight: FontWeight.bold),
        ),
      ),
      body: FutureBuilder<Map<String, dynamic>?>(
        future: supabase
          .from('users')
          .select('name, full_name, avatar_url, bio')
          .eq('id', userId)
          .maybeSingle(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
                child: CircularProgressIndicator(color: AppTheme.primary));
          }

          final userData = snapshot.data;
          if (userData == null) {
            return const Center(
                child: Text('User not found',
                    style: TextStyle(color: Colors.white)));
          }

          final currentUser = supabase.auth.currentUser;
          final isMe = currentUser?.id == userId;

          final name = userData['name'] ??
              userData['full_name'] ??
              currentUser?.userMetadata?['full_name'] ??
              'User';
          final bio = userData['bio'] ?? 'No bio yet';
          final avatarUrl = userData['avatar_url'] ??
              currentUser?.userMetadata?['avatar_url'];

          return Column(
            children: [
              // Profile Header
              Container(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: AppTheme.primary.withOpacity(0.1),
                      backgroundImage:
                          avatarUrl != null ? NetworkImage(avatarUrl) : null,
                      child: avatarUrl == null
                          ? const Icon(Icons.person,
                              size: 50, color: AppTheme.primary)
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      name,
                      style: GoogleFonts.outfit(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      bio,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                        fontSize: 14,
                        color: isDark ? Colors.white70 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (isMe)
                      ElevatedButton.icon(
                        onPressed: () {
                          Future.delayed(const Duration(milliseconds: 50), () {
                            if (context.mounted) Navigator.pop(context);
                          });
                        },
                        icon: const Icon(Icons.edit,
                            size: 16, color: Colors.black),
                        label: const Text('Edit My Profile',
                            style: TextStyle(color: Colors.black)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20)),
                        ),
                      ),
                    const Divider(color: Colors.white12),
                  ],
                ),
              ),

              // User's Posts
              Expanded(
                child: StreamBuilder<List<Map<String, dynamic>>>(
                  stream: supabase
                      .from('posts')
                      .stream(primaryKey: ['id'])
                      .eq('user_id', userId)
                      .order('created_at', ascending: false),
                  builder: (context, postSnapshot) {
                    if (postSnapshot.connectionState ==
                        ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }

                    final posts = postSnapshot.data ?? [];
                    if (posts.isEmpty) {
                      return Center(
                        child: Text(
                          'No posts yet',
                          style: GoogleFonts.outfit(color: Colors.grey),
                        ),
                      );
                    }

                    return ListView.builder(
                      itemCount: posts.length,
                      itemBuilder: (context, index) {
                        final post = posts[index];
                        return _buildSimplePostCard(
                            context, post, name, avatarUrl);
                      },
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildSimplePostCard(BuildContext context, Map<String, dynamic> post,
      String name, String? avatarUrl) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final content = post['content'] ?? '';
    final imageUrl = post['image_url'];
    final createdAt = DateTime.parse(post['created_at']).toLocal();
    final timeStr = DateFormat('MMM d, h:mm a').format(createdAt);

    return InkWell(
      onTap: () {
        Future.delayed(const Duration(milliseconds: 50), () {
          if (context.mounted) {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (context) => ItemDetailScreen(post: post)),
            );
          }
        });
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.cardBackground : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: isDark
              ? Border.all(color: Colors.white10)
              : Border.all(color: Colors.black12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.02),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: CircleAvatar(
                radius: 18,
                backgroundImage:
                    avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null
                    ? const Icon(Icons.person, size: 18)
                    : null,
              ),
              title: Row(
                children: [
                  Text(
                    name,
                    style: GoogleFonts.outfit(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  const SizedBox(width: 4),

                  // Badges
                  if (post['is_sale'] == true) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.saleBlue.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                            color: AppTheme.saleBlue.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.shopping_cart_rounded,
                              color: AppTheme.saleBlue, size: 10),
                          const SizedBox(width: 4),
                          Text(
                            'is Sale',
                            style: GoogleFonts.outfit(
                              color: AppTheme.saleBlue,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ] else if (post['is_swap'] == true) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(4),
                        border:
                            Border.all(color: Colors.orange.withOpacity(0.3)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.swap_horiz_rounded,
                              color: Colors.orange, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            'Swap',
                            style: GoogleFonts.outfit(
                              color: Colors.orange,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
              subtitle: Text(
                timeStr,
                style: GoogleFonts.outfit(color: Colors.grey, fontSize: 10),
              ),
            ),
            if (content.isNotEmpty)
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Text(
                  content,
                  style: GoogleFonts.outfit(
                      color: isDark ? Colors.white70 : Colors.black87,
                      fontSize: 14),
                ),
              ),
            if (imageUrl != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(0),
                  child: Image.network(
                    imageUrl,
                    width: double.infinity,
                    height: 200,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}
