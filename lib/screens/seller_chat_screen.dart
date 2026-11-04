import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:path/path.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:geotransact_habit_tracker/providers/wishlist_provider.dart';
import 'package:geotransact_habit_tracker/theme/app_theme.dart';
import 'package:geotransact_habit_tracker/screens/public_profile_screen.dart';
import 'package:geotransact_habit_tracker/screens/item_detail_screen.dart';
import 'package:geotransact_habit_tracker/widgets/meetup_radar_widget.dart';
import 'package:geotransact_habit_tracker/utils/qr_image_decoder.dart';

class SellerChatScreen extends ConsumerStatefulWidget {
  final String postId;
  final String sellerId;
  final String sellerName;
  final String? sellerAvatarUrl;
  final String itemTitle;

  const SellerChatScreen({
    super.key,
    required this.postId,
    required this.sellerId,
    required this.sellerName,
    this.sellerAvatarUrl,
    required this.itemTitle,
  });

  @override
  ConsumerState<SellerChatScreen> createState() => _SellerChatScreenState();
}

class _SellerChatScreenState extends ConsumerState<SellerChatScreen> {
  final supabase = Supabase.instance.client;
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _picker = ImagePicker();
  Map<String, dynamic>? _post;
  List<Map<String, dynamic>> _messages = [];
  bool _isTyping = false;
  bool _isUploadingImage = false;
  bool _isProcessingHandshake = false;
  StreamSubscription? _subscription;

  // ── Meetup Radar State Machine ──
  // States: idle | pending_sent | pending_received | active
  String _meetupState = 'idle'; // for current user's perspective
  bool _meetingActive = false;
  String? _meetupSessionId;
  StreamSubscription? _meetupSessionSub;

  @override
  void initState() {
    super.initState();
    _loadPostDetails();
    _loadMessages();
    _subscribeToMessages();
    _subscribeMeetupSession();
  }

  Future<void> _loadPostDetails() async {
    if (widget.postId.isEmpty) return;
    try {
      final data = await supabase
          .from('posts')
          .select()
          .eq('id', widget.postId)
          .maybeSingle();
      if (mounted) {
        setState(() => _post = data);
      }
    } catch (e) {
      debugPrint('Load post details error: $e');
    }
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _subscription?.cancel();
    _meetupSessionSub?.cancel();
    super.dispose();
  }

  Future<void> _loadMessages() async {
    try {
      final currentUserId = supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      var query = supabase.from('messages').select();

      if (widget.postId.isNotEmpty) {
        query = query.eq('post_id', widget.postId);
      }

      final data = await query
          .or('and(sender_id.eq.$currentUserId,receiver_id.eq.${widget.sellerId}),and(sender_id.eq.${widget.sellerId},receiver_id.eq.$currentUserId)')
          .order('created_at', ascending: true);

      if (mounted) {
        setState(() => _messages = List<Map<String, dynamic>>.from(data));
        _scrollToBottom();
      }
    } catch (e) {
      debugPrint('Load messages error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading messages: $e')),
        );
      }
    }
  }

  void _subscribeToMessages() {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    _subscription = supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: true)
        .listen((data) {
          final filteredData = data.where((msg) {
            final isMatchUser = (msg['sender_id'] == currentUserId &&
                    msg['receiver_id'] == widget.sellerId) ||
                (msg['sender_id'] == widget.sellerId &&
                    msg['receiver_id'] == currentUserId);
            final isMatchPost = widget.postId.isNotEmpty
                ? msg['post_id'] == widget.postId
                : true;
            return isMatchUser && isMatchPost;
          }).toList();

          if (mounted) {
            setState(() => _messages = filteredData);
            _scrollToBottom();
          }
        });
  }

  // ── Meetup Session Realtime Listener ──
  void _subscribeMeetupSession() {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    _meetupSessionSub = supabase
        .from('chat_sessions')
        .stream(primaryKey: ['chat_id']).listen((rows) {
      final row = rows.firstWhere(
        (r) => r['chat_id'] == widget.postId,
        orElse: () => {},
      );
      if (!mounted) return;
      if (row.isEmpty) return;

      final isActive = row['meeting_active'] == true;
      final proposerId = row['meetup_proposer_id'];
      final accepted = row['meetup_accepted'] == true;

      setState(() {
        _meetingActive = isActive;
        _meetupSessionId = row['chat_id'];

        if (isActive) {
          _meetupState = 'active';
        } else if (accepted == false && proposerId == currentUserId) {
          _meetupState = 'pending_sent';
        } else if (accepted == false &&
            proposerId != currentUserId &&
            proposerId != null) {
          _meetupState = 'pending_received';
        } else {
          _meetupState = 'idle';
        }
      });
    });
  }

  Future<void> _proposeMeetup() async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      // Upsert the chat_session record with proposal
      await supabase.from('chat_sessions').upsert({
        'chat_id': widget.postId,
        'user_a': currentUserId,
        'user_b': widget.sellerId,
        'meeting_active': false,
        'meetup_proposer_id': currentUserId,
        'meetup_accepted': false,
        'proposed_at': DateTime.now().toIso8601String(),
      }, onConflict: 'chat_id');

      // Send a system message of type meetup_request
      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content':
            '[MEETUP_REQUEST]:Proposed a live meetup. Waiting for your response...',
        'message_type': 'meetup_request',
      });

      setState(() => _meetupState = 'pending_sent');
    } catch (e) {
      debugPrint('Propose meetup error: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error proposing meetup: $e')),
        );
      }
    }
  }

  Future<void> _acceptMeetup() async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      await supabase.from('chat_sessions').update({
        'meeting_active': true,
        'meetup_accepted': true,
        'accepted_at': DateTime.now().toIso8601String(),
      }).eq('chat_id', widget.postId);

      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content':
            '[MEETUP_ACTIVE]:Meetup accepted! Live radar is now active for both users.',
        'message_type': 'meetup_active',
      });

      setState(() {
        _meetupState = 'active';
        _meetingActive = true;
      });
    } catch (e) {
      debugPrint('Accept meetup error: $e');
    }
  }

  Future<void> _declineMeetup() async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      await supabase.from('chat_sessions').update({
        'meeting_active': false,
        'meetup_accepted': false,
        'meetup_proposer_id': null,
      }).eq('chat_id', widget.postId);

      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': '[MEETUP_DECLINED]:Meetup request was declined.',
        'message_type': 'meetup_declined',
      });

      setState(() => _meetupState = 'idle');
    } catch (e) {
      debugPrint('Decline meetup error: $e');
    }
  }

  void _onMeetupCancelled() {
    if (mounted) {
      setState(() {
        _meetupState = 'idle';
        _meetingActive = false;
      });
    }
  }

  Future<void> _markAsSold() async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    // Only the post owner (seller) can mark as sold
    final postOwnerId = _post?['user_id'];
    if (postOwnerId != currentUserId) return;

    // Show confirmation dialog
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D)
            : Colors.white,
        title: Row(
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.green),
            const SizedBox(width: 8),
            Text('Mark as Sold?',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text(
          'This will mark "${widget.itemTitle}" as sold and log the transaction. This cannot be undone.',
          style: GoogleFonts.outfit(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Confirm',
                style: GoogleFonts.outfit(
                    color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // Call the atomic Supabase RPC
      await supabase.rpc('mark_post_as_sold', params: {
        'p_post_id': widget.postId,
        'p_buyer_id':
            widget.sellerId, // sellerId in this widget = the OTHER user
        'p_final_price': null,
      });

      // Send a system message in chat
      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': '✅ This item has been marked as SOLD. Transaction recorded.',
        'message_type': 'text',
      });

      // Refresh post details so UI updates
      await _loadPostDetails();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✅ Item marked as sold! Transaction logged.'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _scrollToBottom() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 80,
      );

      if (image == null) return;

      final currentUserId = supabase.auth.currentUser?.id;
      if (currentUserId == null) return;

      setState(() => _isUploadingImage = true);

      final file = File(image.path);
      final fileExt = p.extension(image.path);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final fileName = '${currentUserId}_${timestamp}$fileExt';

      await supabase.storage.from('chat_images').upload(
            fileName,
            file,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: false),
          );

      final imageUrl =
          supabase.storage.from('chat_images').getPublicUrl(fileName);

      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': 'Sent an image 📸', // Fallback text
        'image_url': imageUrl,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error uploading image: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploadingImage = false);
      }
    }
  }

  Future<void> _sendMessage() async {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    _messageController.clear();

    try {
      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': text,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error sending message: $e')),
        );
      }
      debugPrint('Send message error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final currentUserId = supabase.auth.currentUser?.id;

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
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) Navigator.pop(context);
            });
          },
        ),
        title: GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (context) =>
                    PublicProfileScreen(userId: widget.sellerId),
              ),
            );
          },
          child: Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFFE3F2FD),
                backgroundImage: widget.sellerAvatarUrl != null
                    ? NetworkImage(widget.sellerAvatarUrl!)
                    : null,
                child: widget.sellerAvatarUrl == null
                    ? Text(
                        widget.sellerName.isNotEmpty
                            ? widget.sellerName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: Color(0xFF0091D5),
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.sellerName,
                      style: GoogleFonts.outfit(
                        color: isDark ? Colors.white : Colors.black87,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      widget.itemTitle,
                      style: GoogleFonts.outfit(
                        color: isDark
                            ? AppTheme.primary.withOpacity(0.8)
                            : AppTheme.primary,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.handshake_rounded, color: Color(0xFF0091D5)),
            onPressed: _showHandshakeDialog,
            tooltip: 'Secure Handshake',
          ),
          // Mark as Sold — only visible to the post owner (seller)
          if (_post != null &&
              _post!['user_id'] == supabase.auth.currentUser?.id &&
              _post!['item_status'] != 'sold' &&
              _post!['is_completed'] != true)
            IconButton(
              icon: const Icon(Icons.check_circle_outline_rounded,
                  color: Colors.green),
              tooltip: 'Mark as Sold',
              onPressed: _markAsSold,
            ),
        ],
      ),
      body: Column(
        children: [
          _buildItemHeader(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _buildSafetyBanner(),
          ),
          // Messages list
          Expanded(
            child: _messages.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline,
                          size: 60,
                          color: isDark ? Colors.white12 : Colors.black12,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Start a conversation with\n${widget.sellerName}',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.outfit(
                            color: isDark ? Colors.white38 : Colors.black38,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length + (_isTyping ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (_isTyping && index == _messages.length) {
                        return _buildTypingIndicator(isDark);
                      }

                      final msg = _messages[index];
                      final isMe = msg['sender_id'] == currentUserId;
                      return _buildMessageBubble(msg, isMe, isDark);
                    },
                  ),
          ),

          // Typing indicator (when empty)
          if (_isTyping && _messages.isEmpty) _buildTypingIndicator(isDark),

          // ── Live Meetup Radar ── shown when meeting is active
          if (_meetingActive)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
              child: MeetupRadarWidget(
                chatId: widget.postId,
                partnerId: widget.sellerId,
                partnerName: widget.sellerName,
                onCancel: _onMeetupCancelled,
              ),
            ),

          // Input Row
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.surface : Colors.white,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(24)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.2 : 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: Row(
              children: [
                _buildInputIcon(
                  icon: Icons.add_rounded,
                  onTap: _showAttachmentMenu,
                  isDark: isDark,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                _buildInputIcon(
                  icon: Icons.camera_alt_outlined,
                  onTap: () => _pickImage(ImageSource.camera),
                  isDark: isDark,
                ),
                const SizedBox(width: 8),
                _buildInputIcon(
                  icon: Icons.image_outlined,
                  onTap: () => _pickImage(ImageSource.gallery),
                  isDark: isDark,
                  isLoading: _isUploadingImage,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF2D3548).withOpacity(0.5)
                          : const Color(0xFFF1F3F6),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: isDark
                            ? Colors.white10
                            : Colors.black.withOpacity(0.03),
                      ),
                    ),
                    child: TextField(
                      controller: _messageController,
                      style: GoogleFonts.outfit(
                        color: isDark ? Colors.white : Colors.black87,
                        fontSize: 15,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Type a message...',
                        hintStyle: GoogleFonts.outfit(
                          color: isDark
                              ? Colors.white30
                              : Colors.black.withOpacity(0.3),
                          fontSize: 14,
                        ),
                        border: InputBorder.none,
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                GestureDetector(
                  onTap: _sendMessage,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: AppTheme.chatSenderGradient,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: AppTheme.primary.withOpacity(0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemHeader() {
    if (_post == null) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final title = _post!['content'] ?? widget.itemTitle;
    final price = _post!['price'] != null ? '₱${_post!['price']}' : '₱0';
    final imageUrl = _post!['image_url'];

    return GestureDetector(
      onTap: () {
        if (_post != null) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (context) => ItemDetailScreen(post: _post!),
            ),
          );
        }
      },
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? AppTheme.glassSurface : Colors.white,
          border: Border(
            bottom: BorderSide(
              color: isDark ? Colors.white10 : Colors.black12,
            ),
          ),
        ),
        child: Column(
          children: [
            Row(
              children: [
                if (imageUrl != null)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(
                      imageUrl,
                      width: 45,
                      height: 45,
                      fit: BoxFit.cover,
                    ),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          color: isDark ? Colors.white : Colors.black87,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        price,
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.primary.withOpacity(0.05),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.primary.withOpacity(0.1)),
              ),
              child: Text(
                'Kasalukuyan mong pinag-uusapan ang item na $title na may presyong $price. Siguraduhing tugma ang detalye ng item bago makipag-deal para sa iwas-aberya sa inyong meetup.',
                style: GoogleFonts.outfit(
                  fontSize: 10.5,
                  color: isDark ? Colors.white70 : Colors.black54,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSafetyBanner() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.amber.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.amber.withOpacity(0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.security_rounded, color: Colors.amber, size: 18),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Paalala: Para sa inyong seguridad, laging makipagkita sa mga mataong lugar at siguraduhing nasa loob lang ng radar ang inyong transaksyon. Huwag magbibigay ng sensitibong impormasyon gaya ng bank details o home address sa loob ng chat.',
              style: GoogleFonts.outfit(
                fontSize: 10.5,
                color: isDark ? Colors.white70 : Colors.black87,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputIcon({
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
    bool isLoading = false,
    Color? color,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.1) ??
              (isDark
                  ? Colors.white.withOpacity(0.05)
                  : Colors.black.withOpacity(0.03)),
          shape: BoxShape.circle,
        ),
        child: isLoading
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(icon,
                color: color ?? (isDark ? Colors.white70 : Colors.black54),
                size: 22),
      ),
    );
  }

  void _showAttachmentMenu() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading:
                  const Icon(Icons.local_offer_rounded, color: Colors.green),
              title: Text('Make an Offer', style: GoogleFonts.outfit()),
              onTap: () {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    Navigator.pop(context);
                    _showOfferDialog();
                  }
                });
              },
            ),
            ListTile(
              leading:
                  const Icon(Icons.location_on_rounded, color: Colors.blue),
              title: Text('Suggest Meetup Point', style: GoogleFonts.outfit()),
              onTap: () {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) {
                    Navigator.pop(context);
                    _showLocationDialog();
                  }
                });
              },
            ),
            if (_meetupState == 'idle')
              ListTile(
                leading:
                    const Icon(Icons.radar_rounded, color: Color(0xFF00E676)),
                title: Text('Live Meetup Radar', style: GoogleFonts.outfit()),
                subtitle: Text('Share live location with partner',
                    style: GoogleFonts.outfit(fontSize: 11)),
                onTap: () {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      Navigator.pop(context);
                      _proposeMeetup();
                    }
                  });
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showOfferDialog() {
    final controller = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
        title: Text('Make an Offer',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: 'Enter amount (₱)',
            hintStyle: GoogleFonts.outfit(color: Colors.grey),
          ),
          style:
              GoogleFonts.outfit(color: isDark ? Colors.white : Colors.black87),
        ),
        actions: [
          TextButton(
            onPressed: () {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) Navigator.pop(context);
              });
            },
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                _sendSpecialMessage('[OFFER]:${controller.text}');
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) Navigator.pop(context);
                });
              }
            },
            child: const Text('Send Offer'),
          ),
        ],
      ),
    );
  }

  Future<void> _showLocationDialog() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Fetch Safe Zones first
    List<Map<String, dynamic>> safeZones = [];
    try {
      final response = await supabase
          .from('safe_zones')
          .select()
          .eq('is_verified', true)
          .limit(5);
      safeZones = List<Map<String, dynamic>>.from(response);
    } catch (e) {
      debugPrint('Error fetching safe zones for dialog: $e');
    }

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Suggest Meetup Point',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Select a verified safe spot or enter custom',
                style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey)),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (safeZones.isNotEmpty) ...[
                const SizedBox(height: 8),
                ...safeZones.map((sz) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.shield_rounded,
                          color: Color(0xFF00E676), size: 20),
                      title: Text(sz['name'],
                          style: GoogleFonts.outfit(fontSize: 14)),
                      subtitle: Text(sz['type'],
                          style: GoogleFonts.outfit(fontSize: 11)),
                      onTap: () {
                        _sendSpecialMessage('[LOCATION]:${sz['name']}',
                            zoneId: sz['id']);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) Navigator.pop(context);
                        });
                      },
                    )),
                const Divider(),
              ],
              TextField(
                decoration: InputDecoration(
                  hintText: 'Enter custom location',
                  hintStyle: GoogleFonts.outfit(color: Colors.grey),
                  prefixIcon:
                      const Icon(Icons.edit_location_alt_rounded, size: 20),
                ),
                style: GoogleFonts.outfit(
                    color: isDark ? Colors.white : Colors.black87),
                onSubmitted: (val) {
                  if (val.isNotEmpty) {
                    _sendSpecialMessage('[LOCATION]:$val');
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted) Navigator.pop(context);
                    });
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) Navigator.pop(context);
              });
            },
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendSpecialMessage(String content, {String? zoneId}) async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;

    try {
      await supabase.from('messages').insert({
        if (widget.postId.isNotEmpty) 'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': content,
        if (zoneId != null) 'metadata': {'zone_id': zoneId},
      });
    } catch (e) {
      debugPrint('Send special message error: $e');
    }
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe, bool isDark) {
    final content = msg['content']?.toString() ?? '';
    final time = DateTime.parse(msg['created_at']).toLocal();
    final timeStr =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

    // Handle Special Message Types
    if (content.startsWith('[OFFER]:')) {
      return _buildOfferBubble(
          content.replaceFirst('[OFFER]:', ''), isMe, isDark);
    }
    if (content.startsWith('[LOCATION]:')) {
      return _buildLocationBubble(
          content.replaceFirst('[LOCATION]:', ''), isMe, isDark);
    }
    if (content.startsWith('[MEETUP_REQUEST]:')) {
      return _buildMeetupRequestBubble(isMe, isDark);
    }
    if (content.startsWith('[MEETUP_ACTIVE]:')) {
      return _buildMeetupActiveBubble(isDark);
    }
    if (content.startsWith('[MEETUP_DECLINED]:')) {
      return _buildMeetupDeclinedBubble(isDark);
    }
    if (content.contains('🤝 Secure Handshake Completed!') ||
        content.contains('Nagkasundo na ang dalawang panig')) {
      return _buildSystemStatusBubble(content, isDark);
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        mainAxisAlignment:
            isMe ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMe) ...[
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xFFE3F2FD),
              backgroundImage: widget.sellerAvatarUrl != null
                  ? NetworkImage(widget.sellerAvatarUrl!)
                  : null,
              child: widget.sellerAvatarUrl == null
                  ? Text(
                      widget.sellerName.isNotEmpty
                          ? widget.sellerName[0].toUpperCase()
                          : '?',
                      style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF0091D5),
                          fontWeight: FontWeight.bold),
                    )
                  : null,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: isMe ? AppTheme.chatSenderGradient : null,
                    color: isMe ? null : AppTheme.chatReceiverColor,
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(20),
                      topRight: const Radius.circular(20),
                      bottomLeft: Radius.circular(isMe ? 20 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 20),
                    ),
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
                      if (msg['image_url'] != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              msg['image_url'],
                              width: 200,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  const Icon(Icons.broken_image),
                            ),
                          ),
                        ),
                      if (content.isNotEmpty && content != 'Sent an image 📸')
                        Text(
                          content,
                          style: GoogleFonts.outfit(
                            color: isMe
                                ? Colors.white
                                : (isDark ? Colors.white : Colors.black87),
                            fontSize: 14,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  timeStr,
                  style: GoogleFonts.outfit(
                    color: isDark ? Colors.white24 : Colors.black26,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeetupRequestBubble(bool isMe, bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0D1117) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
            color: const Color(0xFF00E676).withOpacity(0.4), width: 1.5),
        boxShadow: [
          BoxShadow(
              color: const Color(0xFF00E676).withOpacity(0.08), blurRadius: 12)
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676).withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.radar_rounded,
                    color: Color(0xFF00E676), size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'MEETUP RADAR REQUEST',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold,
                        color: const Color(0xFF00E676),
                        fontSize: 11,
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      isMe
                          ? 'Waiting for partner to accept...'
                          : '${widget.sellerName} wants to meet up!',
                      style: GoogleFonts.outfit(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'When accepted, both users will share live GPS location for safe in-person meetup. Auto-expires in 1 hour.',
            style: GoogleFonts.outfit(
              fontSize: 11.5,
              color: isDark ? Colors.white54 : Colors.black54,
            ),
          ),
          if (!isMe && _meetupState != 'active') ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _declineMeetup,
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('Decline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: BorderSide(color: Colors.red.withOpacity(0.4)),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _acceptMeetup,
                    icon: const Icon(Icons.radar_rounded, size: 16),
                    label: const Text('Accept & Share'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00E676),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (isMe && _meetupState == 'pending_sent') ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.orange),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Waiting for ${widget.sellerName.split(' ').first} to accept...',
                    style:
                        GoogleFonts.outfit(fontSize: 11, color: Colors.orange),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMeetupActiveBubble(bool isDark) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF00E676).withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFF00E676).withOpacity(0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.radar_rounded, color: Color(0xFF00E676), size: 20),
            const SizedBox(width: 10),
            Text(
              'Live Meetup Radar is now ACTIVE',
              style: GoogleFonts.outfit(
                color: const Color(0xFF00E676),
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMeetupDeclinedBubble(bool isDark) {
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.red.withOpacity(0.08),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.red.withOpacity(0.2)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.radar_rounded, color: Colors.red, size: 18),
            const SizedBox(width: 10),
            Text(
              'Meetup request was declined',
              style: GoogleFonts.outfit(color: Colors.red, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfferBubble(String amount, bool isMe, bool isDark) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.glassSurface : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.green.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10)
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.local_offer_rounded, color: Colors.green),
              const SizedBox(width: 8),
              Text('NEW OFFER',
                  style: GoogleFonts.outfit(
                      fontWeight: FontWeight.bold, color: Colors.green)),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            "Nag-send ng bagong offer si ${isMe ? 'iyo' : widget.sellerName} sa halagang ₱$amount. Maaari mong i-click ang 'Accept' kung sang-ayon ka sa presyong ito, o 'Decline' kung nais mong manatili sa orihinal na presyo o mag-counter offer.",
            style: GoogleFonts.outfit(
                fontSize: 13, color: isDark ? Colors.white70 : Colors.black87),
          ),
          if (!isMe) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () {}, // Handle Decline
                    style:
                        OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    child: const Text('Decline'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => _acceptOffer(amount),
                    style:
                        ElevatedButton.styleFrom(backgroundColor: Colors.green),
                    child: const Text('Accept'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationBubble(String locationName, bool isMe, bool isDark) {
    // Simulated Distance and ETA for Windows Demo
    // In a real mobile app, these would be calculated using Geolocator
    const String distance = "1.2 km";
    const String eta = "15 mins";

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.glassSurface : Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.primary.withOpacity(0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.location_on_rounded,
                    color: AppTheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('MEETUP POINT',
                        style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primary,
                            fontSize: 12)),
                    Text(locationName,
                        style: GoogleFonts.outfit(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark ? Colors.white : Colors.black87)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Live Proximity Card
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withOpacity(0.05)
                  : const Color(0xFFF1F3F6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _buildProximityStat(
                    Icons.directions_walk_rounded, distance, 'Distance'),
                Container(
                    width: 1,
                    height: 30,
                    color: isDark ? Colors.white12 : Colors.black12),
                _buildProximityStat(
                    Icons.access_time_rounded, eta, 'Est. Time'),
                Container(
                    width: 1,
                    height: 30,
                    color: isDark ? Colors.white12 : Colors.black12),
                _buildProximityStat(
                    Icons.verified_user_rounded, 'Verified', 'Safe Spot'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            "Ang iminumungkahing tagpuan ay sa $locationName. Ang lokasyong ito ay pasok sa inyong radar radius para sa mas ligtas na transaksyon.",
            style: GoogleFonts.outfit(
                fontSize: 12, color: isDark ? Colors.white70 : Colors.black54),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.directions_rounded, size: 18),
                  label: const Text('Directions'),
                  style: OutlinedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    // Navigate to radar focused on this spot
                  },
                  icon: const Icon(Icons.map_rounded, size: 18),
                  label: const Text('View Radar'),
                  style: ElevatedButton.styleFrom(
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildProximityStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppTheme.primary),
        const SizedBox(height: 4),
        Text(value,
            style:
                GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13)),
        Text(label,
            style: GoogleFonts.outfit(fontSize: 10, color: Colors.grey)),
      ],
    );
  }

  Widget _buildSystemStatusBubble(String text, bool isDark) {
    // If it's the specific handshake message, we wrap it in the required Tagalog text
    String displayText = text;
    if (text.contains('🤝 Secure Handshake Completed!')) {
      displayText =
          "Nagkasundo na ang dalawang panig para sa transaksyong ito. Maaari na kayong tumuloy sa inyong meetup point sa itinakdang oras. Pagkatapos ng palitan, huwag kalimutang i-rate ang bawat isa para sa inyong user reputation.";
    }

    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 20, horizontal: 30),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.primary.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.primary.withOpacity(0.2)),
        ),
        child: Column(
          children: [
            const Icon(Icons.check_circle_rounded,
                color: Colors.green, size: 32),
            const SizedBox(height: 12),
            Text(
              displayText,
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : Colors.black87,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _acceptOffer(String amount) async {
    await _sendSpecialMessage("🤝 Offer Accepted! ₱$amount");
    await _sendSpecialMessage(
        "Nagkasundo na ang dalawang panig para sa transaksyong ito. Maaari na kayong tumuloy sa inyong meetup point sa itinakdang oras. Pagkatapos ng palitan, huwag kalimutang i-rate ang bawat isa para sa inyong user reputation.");
  }

  Widget _buildTypingIndicator(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, bottom: 12),
      child: Row(
        children: [
          CircleAvatar(
            radius: 14,
            backgroundColor: const Color(0xFFE3F2FD),
            child: Text(
              widget.sellerName.isNotEmpty
                  ? widget.sellerName[0].toUpperCase()
                  : '?',
              style: const TextStyle(
                  fontSize: 11,
                  color: Color(0xFF0091D5),
                  fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2D3548) : Colors.white,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(18),
                topRight: Radius.circular(18),
                bottomRight: Radius.circular(18),
                bottomLeft: Radius.circular(4),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildDot(0),
                const SizedBox(width: 4),
                _buildDot(1),
                const SizedBox(width: 4),
                _buildDot(2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDot(int index) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.4, end: 1.0),
      duration: Duration(milliseconds: 400 + (index * 150)),
      curve: Curves.easeInOut,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Container(
          width: 8,
          height: 8,
          decoration: const BoxDecoration(
            color: Color(0xFF0091D5),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  void _showHandshakeDialog() {
    final currentUserId = supabase.auth.currentUser?.id;
    final isSeller = currentUserId == widget.sellerId;
    final supportsLiveScanner = kIsWeb ||
        defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D)
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isSeller
              ? 'Generate Handshake QR'
              : supportsLiveScanner
                  ? 'Scan Handshake QR'
                  : 'Upload Handshake QR',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSeller) ...[
              const Text(
                  'Show this QR code to the buyer to complete the transaction.'),
              const SizedBox(height: 20),
              SizedBox(
                width: 200,
                height: 200,
                child: QrImageView(
                  data: 'handshake:${widget.postId}:${widget.sellerId}',
                  version: QrVersions.auto,
                  size: 200.0,
                  eyeStyle: const QrEyeStyle(
                    eyeShape: QrEyeShape.square,
                    color: Color(0xFF0091D5),
                  ),
                  dataModuleStyle: const QrDataModuleStyle(
                    dataModuleShape: QrDataModuleShape.square,
                    color: Color(0xFF0091D5),
                  ),
                ),
              ),
            ] else ...[
              Text(
                supportsLiveScanner
                    ? 'Scan the seller\'s QR code to confirm you have received the item.'
                    : 'Choose a clear image of the seller\'s QR code to confirm you received the item.',
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 250,
                height: 250,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: supportsLiveScanner
                      ? MobileScanner(
                          onDetect: (capture) {
                            for (final barcode in capture.barcodes) {
                              if (barcode.rawValue?.startsWith('handshake:') ==
                                  true) {
                                _handleHandshakeCode(
                                  barcode.rawValue,
                                  context,
                                );
                                break;
                              }
                            }
                          },
                          errorBuilder: (context, error) => Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                'Camera unavailable. Allow camera access and try again.',
                                textAlign: TextAlign.center,
                                style: GoogleFonts.outfit(color: Colors.white),
                              ),
                            ),
                          ),
                        )
                      : Container(
                          color: Colors.black12,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.qr_code_2_rounded,
                                  size: 64,
                                  color: Color(0xFF0091D5),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Live camera scanning is not supported on this desktop platform.',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.outfit(),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => _scanHandshakeImage(context),
                                  icon: const Icon(Icons.upload_file_rounded),
                                  label: const Text('Choose QR image'),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) Navigator.pop(context);
              });
            },
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _scanHandshakeImage(BuildContext dialogContext) async {
    try {
      final imageFile = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 1600,
        maxHeight: 1600,
      );
      if (imageFile == null) return;

      final qrValue = decodeQrImage(await imageFile.readAsBytes());

      if (!dialogContext.mounted) return;
      await _handleHandshakeCode(qrValue, dialogContext);
    } on FormatException catch (error) {
      _showHandshakeScanError(error.message);
    } catch (error) {
      _showHandshakeScanError(
        'Could not read that QR image. Choose a clear, uncropped image and try again.',
      );
      debugPrint('Handshake QR image scan failed: $error');
    }
  }

  Future<void> _handleHandshakeCode(
    String? value,
    BuildContext dialogContext,
  ) async {
    if (_isProcessingHandshake) return;

    final parts = value?.split(':');
    if (parts == null ||
        parts.length != 3 ||
        parts[0] != 'handshake' ||
        parts[1] != widget.postId ||
        parts[2] != widget.sellerId) {
      _showHandshakeScanError(
        'This QR code is not for this transaction. Scan the seller\'s QR code.',
      );
      return;
    }

    _isProcessingHandshake = true;
    if (dialogContext.mounted) {
      Navigator.of(dialogContext).pop();
    }
    await _completeHandshake();
  }

  void _showHandshakeScanError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _completeHandshake() async {
    try {
      // 1. Mark post as completed
      await supabase.from('posts').update({
        'is_completed': true,
      }).eq('id', widget.postId);

      // 2. Add Geo Points to Seller (skip gracefully if column not yet in DB)
      try {
        final sellerResponse = await supabase
            .from('users')
            .select('karma_points')
            .eq('id', widget.sellerId)
            .single();

        final currentKarma = sellerResponse['karma_points'] ?? 0;
        await supabase.from('users').update({
          'karma_points': currentKarma + 10,
        }).eq('id', widget.sellerId);
      } catch (karmaError) {
        debugPrint(
            'Geo Points update skipped (column may not exist yet): $karmaError');
      }

      // 3. Mark both users as Face-to-Face verified (in-person handshake done)
      try {
        final currentUserId = supabase.auth.currentUser?.id;
        if (currentUserId != null) {
          await supabase.from('users').update({
            'is_f2f_verified': true,
          }).eq('id', currentUserId);
        }
        await supabase.from('users').update({
          'is_f2f_verified': true,
        }).eq('id', widget.sellerId);
      } catch (f2fError) {
        debugPrint('F2F verification update skipped: $f2fError');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Handshake Successful! Transaction Completed.'),
            backgroundColor: Colors.green,
          ),
        );
        _sendMessageSystem(
            '🤝 Secure Handshake Completed! Transaction marked as finished.');
        _showLocationRatingDialog();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Handshake Error: $e')),
        );
      }
    }
  }

  void _showLocationRatingDialog() {
    int rating = 5;
    final commentController = TextEditingController();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1E263D) : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Rate Meetup Location',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('How safe did you feel at this location?'),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                    5,
                    (index) => IconButton(
                          icon: Icon(
                            index < rating
                                ? Icons.star_rounded
                                : Icons.star_outline_rounded,
                            color: Colors.amber,
                            size: 32,
                          ),
                          onPressed: () => setState(() => rating = index + 1),
                        )),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: commentController,
                decoration: InputDecoration(
                  hintText: 'Any comments about safety?',
                  hintStyle: GoogleFonts.outfit(fontSize: 13),
                ),
                maxLines: 2,
              ),
            ],
          ),
          actions: [
            ElevatedButton(
              onPressed: () async {
                final currentUserId = supabase.auth.currentUser?.id;
                if (currentUserId != null) {
                  // Link rating to the last location if possible or just log it
                  // For now, we'll just show success
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) {
                      Navigator.pop(context);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                            content: Text(
                                'Thank you! Your feedback helps the community stay safe.')),
                      );
                    }
                  });
                }
              },
              child: const Text('Submit Rating'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sendMessageSystem(String text) async {
    final currentUserId = supabase.auth.currentUser?.id;
    if (currentUserId == null) return;
    try {
      await supabase.from('messages').insert({
        'post_id': widget.postId,
        'sender_id': currentUserId,
        'receiver_id': widget.sellerId,
        'content': text,
        'is_system':
            true, // We'll assume this column exists or just send as regular message
      });
    } catch (_) {}
  }
}
