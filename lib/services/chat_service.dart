import 'package:supabase_flutter/supabase_flutter.dart';

class Message {
  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final bool isImage;
  final DateTime createdAt;

  Message({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.isImage,
    required this.createdAt,
  });

  factory Message.fromMap(Map<String, dynamic> map) {
    return Message(
      id: map['id'],
      conversationId: map['conversation_id'],
      senderId: map['sender_id'],
      content: map['content'],
      isImage: map['is_image'] ?? false,
      createdAt: DateTime.parse(map['created_at']).toLocal(),
    );
  }
}

class ChatService {
  final SupabaseClient _client = Supabase.instance.client;

  /// Fetch initial messages for a conversation
  Future<List<Message>> getMessages(String conversationId) async {
    final response = await _client
        .from('messages')
        .select()
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true);
        
    return (response as List).map((e) => Message.fromMap(e)).toList();
  }

  /// Send a text message
  Future<void> sendMessage(String conversationId, String content) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('User not logged in');

    await _client.from('messages').insert({
      'conversation_id': conversationId,
      'sender_id': user.id,
      'content': content,
      'is_image': false,
    });
  }

  /// Stream real-time messages for a conversation
  Stream<List<Message>> streamMessages(String conversationId) {
    return _client
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .order('created_at', ascending: true)
        .map((maps) => maps.map((map) => Message.fromMap(map)).toList());
  }

  /// Create a new conversation or return existing
  Future<String> getOrCreateConversation({
    required String itemId, 
    required String sellerId,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) throw Exception('User not logged in');
    
    // Check if conversation exists
    final existing = await _client
        .from('conversations')
        .select('id')
        .eq('item_id', itemId)
        .eq('buyer_id', user.id)
        .eq('seller_id', sellerId)
        .maybeSingle();
        
    if (existing != null) {
      return existing['id'];
    }
    
    // Create new
    final response = await _client.from('conversations').insert({
      'item_id': itemId,
      'buyer_id': user.id,
      'seller_id': sellerId,
    }).select('id').single();
    
    return response['id'];
  }
}
