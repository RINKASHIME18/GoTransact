import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:qr_flutter/qr_flutter.dart';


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
  List<Map<String, dynamic>> _messages = [];
  bool _isTyping = false;
  bool _isUploadingImage = false;
  StreamSubscription? _subscription;

  @override
  void initState() {
    super.initState();
    _loadMessages();
    _subscribeToMessages();
  }

  @override
  void dispose() {
    _messageController.dispose();
    _scrollController.dispose();
    _subscription?.cancel();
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

  void _scrollToBottom() {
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
            Future.delayed(const Duration(milliseconds: 50), () {
              if (context.mounted) Navigator.pop(context);
            });
          },
        ),
        title: Row(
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
                      fontSize: 15,
                    ),
                  ),
                  Text(
                    widget.itemTitle,
                    style: GoogleFonts.outfit(
                      color: isDark ? Colors.white38 : Colors.black38,
                      fontSize: 12,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.handshake_rounded, color: Color(0xFF0091D5)),
            onPressed: _showHandshakeDialog,
            tooltip: 'Secure Handshake',
          ),
        ],
      ),
      body: Column(
        children: [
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

          // Input Row
          Container(
            padding: EdgeInsets.only(
              left: 16,
              right: 16,
              top: 12,
              bottom: MediaQuery.of(context).viewInsets.bottom + 16,
            ),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E263D) : Colors.white,
              border: Border(
                top: BorderSide(
                  color: isDark ? Colors.white10 : Colors.black12,
                ),
              ),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => _pickImage(ImageSource.camera),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF2D3548)
                          : const Color(0xFFF1F3F6),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.camera_alt_outlined,
                      color: isDark ? Colors.white70 : Colors.black54,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => _pickImage(ImageSource.gallery),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF2D3548)
                          : const Color(0xFFF1F3F6),
                      shape: BoxShape.circle,
                    ),
                    child: _isUploadingImage
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(
                            Icons.image_outlined,
                            color: isDark ? Colors.white70 : Colors.black54,
                            size: 24,
                          ),
                  ),
                ),
                const SizedBox(width: 8),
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
                      controller: _messageController,
                      style: GoogleFonts.outfit(
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Message ${widget.sellerName}...',
                        hintStyle: GoogleFonts.outfit(
                          color: isDark ? Colors.white38 : Colors.black38,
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
                  onTap: () => WidgetsBinding.instance
                      .addPostFrameCallback((_) => _sendMessage()),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF0091D5), Color(0xFF00C6FF)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0091D5).withValues(alpha: 0.4),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: const Icon(Icons.send_rounded,
                        color: Colors.white, size: 22),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(Map<String, dynamic> msg, bool isMe, bool isDark) {
    final time = DateTime.parse(msg['created_at']).toLocal();
    final timeStr =
        '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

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
                    gradient: isMe
                        ? const LinearGradient(
                            colors: [Color(0xFF0091D5), Color(0xFF00C6FF)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isMe
                        ? null
                        : (isDark ? const Color(0xFF2D3548) : Colors.white),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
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
                      if (msg['content'] != null &&
                          msg['content'].toString().isNotEmpty &&
                          msg['content'] != 'Sent an image 📸')
                        Text(
                          msg['content'] ?? '',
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

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? const Color(0xFF1E263D)
            : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          isSeller ? 'Generate Handshake QR' : 'Scan Handshake QR',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSeller) ...[
              const Text('Show this QR code to the buyer to complete the transaction.'),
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
              const Text('Scan the seller\'s QR code to confirm you have received the item.'),
              const SizedBox(height: 20),
                            SizedBox(
                width: 250,
                height: 250,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: Container(
                    color: Colors.black12,
                    child: const Center(child: Text('Scanner not available on Windows')),
                  ),
                  /*
                  child: MobileScanner(
                    onDetect: (capture) {
                      final List<Barcode> barcodes = capture.barcodes;
                      for (final barcode in barcodes) {
                        if (barcode.rawValue != null &&
                            barcode.rawValue!.startsWith('handshake:')) {
                           final parts = barcode.rawValue!.split(':');
                           if (parts.length >= 3 && parts[1] == widget.postId) {
                             Navigator.pop(context);
                             _completeHandshake();
                           }
                        }
                      }
                    },
                  ),
                  */
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _completeHandshake() async {
    try {
      // 1. Mark post as completed
      await supabase.from('posts').update({
        'is_completed': true,
      }).eq('id', widget.postId);

      // 2. Add Karma Points to Seller
      // (This would ideally be a RPC or handled by a trigger, but we'll do a simple update for now)
      final sellerResponse = await supabase
          .from('users')
          .select('karma_points')
          .eq('id', widget.sellerId)
          .single();
      
      final currentKarma = sellerResponse['karma_points'] ?? 0;
      await supabase.from('users').update({
        'karma_points': currentKarma + 10,
      }).eq('id', widget.sellerId);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Handshake Successful! Transaction Completed.'),
            backgroundColor: Colors.green,
          ),
        );
        _sendMessageSystem('🤝 Secure Handshake Completed! Transaction marked as finished.');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Handshake Error: $e')),
        );
      }
    }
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
        'is_system': true, // We'll assume this column exists or just send as regular message
      });
    } catch (_) {}
  }
}
