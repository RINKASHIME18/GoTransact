import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:geotransact_habit_tracker/screens/seller_chat_screen.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<Map<String, dynamic>> _conversations = [];
  List<Map<String, dynamic>> _filteredConversations = [];
  final _searchController = TextEditingController();
  StreamSubscription? _subscription;

  @override
  void initState() {
    super.initState();
    _loadConversations();
    _setupRealtime();
  }

  void _setupRealtime() {
    final currentUserId = _supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    _subscription =
        _supabase.from('messages').stream(primaryKey: ['id']).listen((_) {
      _loadConversations();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _filterConversations(String query) {
    setState(() {
      if (query.isEmpty) {
        _filteredConversations = _conversations;
      } else {
        _filteredConversations = _conversations.where((conv) {
          final name = conv['partner_name'].toString().toLowerCase();
          final message = (conv['last_message'] ?? '').toString().toLowerCase();
          final item = (conv['item_title'] ?? '').toString().toLowerCase();
          return name.contains(query.toLowerCase()) || 
                 message.contains(query.toLowerCase()) ||
                 item.contains(query.toLowerCase());
        }).toList();
      }
    });
  }

  Future<void> _loadConversations() async {
    final currentUser = _supabase.auth.currentUser;
    if (currentUser == null) return;

    try {
      // 1. Fetch all messages involving the current user
      final response = await _supabase
          .from('messages')
          .select('''
        id,
        sender_id,
        receiver_id,
        content,
        created_at,
        post_id
      ''')
          .or('sender_id.eq.${currentUser.id},receiver_id.eq.${currentUser.id}')
          .order('created_at', ascending: false);

      final messages = List<Map<String, dynamic>>.from(response);

      // 2. Group by conversation partner
      final Map<String, Map<String, dynamic>> latestMessages = {};

      for (var message in messages) {
        final partnerId = message['sender_id'] == currentUser.id
            ? message['receiver_id']
            : message['sender_id'];
        
        // Group by partner AND post to show separate threads for different items
        final conversationId = '${partnerId}_${message['post_id'] ?? 'general'}';

        if (!latestMessages.containsKey(conversationId)) {
          latestMessages[conversationId] = {
            'partner_id': partnerId,
            'last_message': message['content'],
            'created_at': message['created_at'],
            'post_id': message['post_id'],
          };
        }
      }
      
      debugPrint('Found ${latestMessages.length} distinct conversations');

      // 3. Fetch user details and post details for each partner
      final List<Map<String, dynamic>> fullConversations = [];
      for (var entry in latestMessages.values) {
        final partnerId = entry['partner_id'];
        final postId = entry['post_id'];

        final userResponse = await _supabase
            .from('users')
            .select('name, full_name, avatar_url')
            .eq('id', partnerId)
            .maybeSingle();

        String itemTitle = 'Chat';
        if (postId != null && postId.toString().isNotEmpty) {
          final postResponse = await _supabase
              .from('posts')
              .select('content')
              .eq('id', postId.toString())
              .maybeSingle();
          if (postResponse != null) {
            itemTitle = postResponse['content'] ?? 'Chat';
          }
        }

        final String name;
        final String? avatarUrl;

        if (userResponse != null) {
          name = userResponse['name'] ??
              userResponse['full_name'] ??
              'Unknown User';
          avatarUrl = userResponse['avatar_url'];
        } else {
          name = 'Unknown User';
          avatarUrl = null;
        }

        fullConversations.add({
          ...entry,
          'partner_name': name,
          'partner_avatar': avatarUrl,
          'item_title': itemTitle,
        });
      }

      // Sort by newest message
      fullConversations.sort((a, b) {
        final timeA = DateTime.parse(a['created_at']);
        final timeB = DateTime.parse(b['created_at']);
        return timeB.compareTo(timeA);
      });

      if (mounted) {
        setState(() {
          _conversations = fullConversations;
          _filteredConversations = fullConversations;
          _isLoading = false;
        });
      }
    } catch (e) {
      debugPrint('Error loading conversations: $e');
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading conversations: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildHeader(),
            _buildSearchBar(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _loadConversations,
                color: AppTheme.primary,
                child: _filteredConversations.isEmpty 
                    ? (_searchController.text.isNotEmpty ? _buildNoResults() : _buildEmptyState()) 
                    : _buildChatList(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
      child: Row(
        children: [
          Text(
            'Messages',
            style: GoogleFonts.outfit(
              color: isDark ? Colors.white : Colors.black87,
              fontSize: 28,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? AppTheme.glassSurface : Colors.black.withOpacity(0.03),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
          ),
        ),
        child: TextField(
          controller: _searchController,
          onChanged: _filterConversations,
          style: GoogleFonts.outfit(
            color: isDark ? Colors.white : Colors.black87,
            fontSize: 15,
          ),
          decoration: InputDecoration(
            hintText: 'Search chats...',
            hintStyle: GoogleFonts.outfit(
              color: isDark ? Colors.white38 : Colors.black38,
              fontSize: 15,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: isDark ? Colors.white38 : Colors.black38,
              size: 20,
            ),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 12),
          ),
        ),
      ),
    );
  }

  Widget _buildChatList() {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      itemCount: _filteredConversations.length,
      itemBuilder: (context, index) {
        final conv = _filteredConversations[index];
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              Future.delayed(const Duration(milliseconds: 50), () {
                if (context.mounted) {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (context) => SellerChatScreen(
                        sellerId: conv['partner_id'],
                        sellerName: conv['partner_name'],
                        sellerAvatarUrl: conv['partner_avatar'],
                        itemTitle: conv['item_title'] ?? 'Chat',
                        postId: conv['post_id'] ?? '',
                      ),
                    ),
                  ).then((_) {
                    _loadConversations();
                  });
                }
              });
            },
            child: _buildChatCard(
              name: conv['partner_name'],
              message: conv['last_message'] ?? 'Sent an image',
              time: _formatTime(DateTime.parse(conv['created_at'])),
              imageUrl: conv['partner_avatar'],
              itemTitle: conv['item_title'],
            ),
          ),
        );
      },
    );
  }

  Widget _buildNoResults() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded, size: 60, color: Colors.grey.withOpacity(0.3)),
          const SizedBox(height: 16),
          Text(
            'No chats found',
            style: GoogleFonts.outfit(color: Colors.grey, fontSize: 16),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        SizedBox(height: MediaQuery.of(context).size.height * 0.2),
        Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.chat_bubble_outline_rounded,
                size: 80,
                color: Colors.grey.withOpacity(0.2),
              ),
              const SizedBox(height: 16),
              Text(
                'No Messages Yet',
                style: GoogleFonts.outfit(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white.withOpacity(0.5)
                      : Colors.grey.withOpacity(0.5),
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Start a conversation with other users!',
                style: GoogleFonts.outfit(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? Colors.white.withOpacity(0.3)
                      : Colors.grey.withOpacity(0.4),
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime time) {
    final now = DateTime.now();
    final localTime = time.toLocal();
    final difference = now.difference(localTime);

    if (difference.inDays == 0 && now.day == localTime.day) {
      return DateFormat('h:mm a').format(localTime);
    } else if (difference.inDays < 7) {
      return DateFormat('EEE').format(localTime);
    } else {
      return DateFormat('MMM d').format(localTime);
    }
  }

  Widget _buildChatCard({
    required String name,
    required String message,
    required String time,
    String? imageUrl,
    String? itemTitle,
  }) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.cardBackground : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white10 : Colors.black.withOpacity(0.05),
          width: 1,
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: Colors.black.withOpacity(0.03),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: AppTheme.primary.withOpacity(0.1),
                backgroundImage: imageUrl != null ? NetworkImage(imageUrl) : null,
                child: imageUrl == null
                    ? const Icon(Icons.person, color: AppTheme.primary)
                    : null,
              ),
              Positioned(
                bottom: 0,
                right: 0,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676),
                    shape: BoxShape.circle,
                    border: Border.all(color: isDark ? AppTheme.cardBackground : Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        name,
                        style: GoogleFonts.outfit(
                          color: isDark ? Colors.white : Colors.black87,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      time,
                      style: GoogleFonts.outfit(
                        color: isDark ? Colors.white38 : Colors.black38,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                if (itemTitle != null && itemTitle != 'Chat')
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      'Re: $itemTitle',
                      style: GoogleFonts.outfit(
                        color: AppTheme.primary.withOpacity(0.8),
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                Text(
                  message,
                  style: GoogleFonts.outfit(
                    color: isDark ? Colors.white70 : Colors.black54,
                    fontSize: 14,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
