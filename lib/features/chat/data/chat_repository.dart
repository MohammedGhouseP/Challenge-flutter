import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/supabase/supabase_client.dart';
import '../../../core/utils/input_sanitizer.dart';
import '../../../core/utils/rate_limiter.dart';
import '../../../shared/models/chat_model.dart';
import '../../../shared/models/message_model.dart';
import '../../../shared/models/user_model.dart';
import '../../../shared/utils/search_utils.dart';

class ChatException implements Exception {
  final String message;
  ChatException(this.message);
  @override
  String toString() => message;
}

class ChatRepository {
  ChatRepository();

  static const _bucket = AppConstants.bucketChatMedia;
  static const _avatarBucket = AppConstants.bucketAvatars;
  static const _uuid = Uuid();

  SupabaseClient get _db => SupabaseService.client;
  String? get _uid => SupabaseService.currentUserId;

  // ------------------------------------------------------------------
  // Chat list
  // ------------------------------------------------------------------

  Future<List<ChatModel>> fetchChatList() async {
    final rows = await _db.rpc('fn_user_chat_list') as List<dynamic>;
    return rows.cast<Map<String, dynamic>>().map(_buildChat).toList();
  }

  Future<int> fetchUnreadCount() async {
    final result = await _db.rpc('fn_unread_message_count');
    if (result is int) return result;
    if (result is num) return result.toInt();
    return 0;
  }

  ChatModel _buildChat(Map<String, dynamic> row) {
    final me = _uid;
    final membersRaw = row['members'];
    final members = <UserModel>[];
    if (membersRaw is List) {
      for (final m in membersRaw) {
        if (m is Map<String, dynamic>) {
          members.add(UserModel.fromJson(m));
        }
      }
    }

    MessageModel? lastMessage;
    final lastId = row['last_message_id'];
    if (lastId != null) {
      lastMessage = MessageModel(
        id: lastId as String,
        chatId: row['chat_id'] as String,
        senderId: row['last_message_sender_id'] as String? ?? '',
        content: row['last_message_content'] as String?,
        type: MessageModel.fromJson({
          'id': lastId,
          'chat_id': row['chat_id'],
          'sender_id': row['last_message_sender_id'] ?? '',
          'type': row['last_message_type'],
          'created_at': row['last_message_created_at'],
        }).type,
        isDeleted: (row['last_message_is_deleted'] as bool?) ?? false,
        createdAt: DateTime.parse(row['last_message_created_at'] as String),
      );
    }

    final chat = ChatModel.fromJson({
      'id': row['chat_id'],
      'type': row['type'],
      'name': row['name'],
      'avatar_url': row['avatar_url'],
      'created_by': row['created_by'],
      'created_at': row['created_at'],
    });

    return chat.copyWith(
      members: members.where((m) => me == null || m.id != me).toList(),
      lastMessage: lastMessage,
      unreadCount: (row['unread_count'] as int?) ?? 0,
    );
  }

  // ------------------------------------------------------------------
  // Direct + group creation
  // ------------------------------------------------------------------

  Future<String> fetchOrCreateDirectChat(String otherUserId) async {
    try {
      final id = await _db.rpc(
        'fn_find_or_create_direct_chat',
        params: {'p_other': otherUserId},
      );
      return id as String;
    } on PostgrestException catch (e) {
      throw ChatException(e.message);
    }
  }

  Future<String> createGroupChat({
    required String name,
    String? avatarUrl,
    required List<String> memberIds,
  }) async {
    final uid = _uid;
    if (uid == null) throw ChatException('Not signed in');
    final trimmedName = InputSanitizer.sanitizeText(name, maxLength: 80);
    if (trimmedName.isEmpty) {
      throw ChatException('Group name is required');
    }

    final chat = await _db
        .from('chats')
        .insert({
          'type': 'group',
          'name': trimmedName,
          'avatar_url': avatarUrl,
          'created_by': uid,
        })
        .select()
        .single();

    final chatId = chat['id'] as String;
    final allMemberIds = {uid, ...memberIds};
    final memberRows =
        allMemberIds.map((id) => {'chat_id': chatId, 'user_id': id}).toList();
    await _db.from('chat_members').insert(memberRows);
    return chatId;
  }

  Future<ChatModel?> fetchChat(String chatId) async {
    final row = await _db.from('chats').select().eq('id', chatId).maybeSingle();
    if (row == null) return null;
    final members = await fetchChatMembers(chatId);
    return ChatModel.fromJson(row).copyWith(members: members);
  }

  // ------------------------------------------------------------------
  // Messages
  // ------------------------------------------------------------------

  Future<List<MessageModel>> fetchMessages(
    String chatId, {
    int offset = 0,
    int limit = 30,
  }) async {
    final rows = await _db
        .from('messages')
        .select(
          '*, '
          'profiles:sender_id (*), '
          'shared_post:shared_post_id (*, profiles:user_id (*), '
          'post_tags!post_tags_post_id_fkey('
          'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
          '))',
        )
        .eq('chat_id', chatId)
        .order('created_at', ascending: false)
        .range(offset, offset + limit - 1);

    return rows.map((r) => MessageModel.fromJson(_normalize(r))).toList();
  }

  Future<MessageModel> sendMessage({
    required String chatId,
    String? content,
    required MessageType type,
    XFile? mediaFile,
    String? sharedPostId,
  }) async {
    final uid = _uid;
    if (uid == null) throw ChatException('Not signed in');

    if (!RateLimiter.check(RateLimiter.actionSendMessage)) {
      throw const RateLimitException();
    }

    final cleanContent = content == null
        ? null
        : InputSanitizer.sanitizeText(content, maxLength: 4000);
    if (type == MessageType.text &&
        (cleanContent == null || cleanContent.isEmpty)) {
      throw ChatException('Message cannot be empty');
    }

    String? mediaUrl;
    if (mediaFile != null) {
      mediaUrl =
          await _uploadMedia(chatId: chatId, file: mediaFile, type: type);
    }

    try {
      final row = await _db
          .from('messages')
          .insert({
            'chat_id': chatId,
            'sender_id': uid,
            'content': cleanContent,
            'type': MessageModel.typeToWire(type),
            'media_url': mediaUrl,
            'shared_post_id': sharedPostId,
          })
          .select(
            '*, '
            'profiles:sender_id (*), '
            'shared_post:shared_post_id (*, profiles:user_id (*), '
            'post_tags!post_tags_post_id_fkey('
            'tagged_user:profiles!post_tags_tagged_user_id_fkey(*)'
            '))',
          )
          .single();

      return MessageModel.fromJson(_normalize(row));
    } on PostgrestException catch (e) {
      throw ChatException(e.message);
    }
  }

  Future<String> _uploadMedia({
    required String chatId,
    required XFile file,
    required MessageType type,
  }) async {
    final uid = _uid!;
    final length = await file.length();
    if (!InputSanitizer.validateFileBytes(length, maxMB: 50)) {
      throw ChatException('File is larger than 50MB');
    }
    final sourceName = file.name.isNotEmpty ? file.name : file.path;
    final ext = p.extension(sourceName).toLowerCase().replaceFirst('.', '');
    final safeExt =
        ext.isEmpty ? (type == MessageType.video ? 'mp4' : 'jpg') : ext;
    if (!InputSanitizer.allowedMediaExts.contains(safeExt)) {
      throw ChatException('Unsupported file type: .$safeExt');
    }
    final bytes = await file.readAsBytes();
    final header = bytes.length > 16 ? bytes.sublist(0, 16) : bytes;
    final sniffed = lookupMimeType(sourceName, headerBytes: header);
    if (sniffed != null &&
        !InputSanitizer.allowedMediaMimePrefixes
            .any((p) => sniffed.startsWith(p))) {
      throw ChatException('Unsupported file content type: $sniffed');
    }
    // First path segment must be auth.uid() to satisfy storage RLS.
    final path = '$uid/$chatId/${_uuid.v4()}.$safeExt';
    final contentType =
        sniffed ?? (type == MessageType.video ? 'video/mp4' : 'image/jpeg');

    try {
      await _db.storage.from(_bucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: false),
          );
      // Bucket is private — use a signed URL with a long TTL.
      return _db.storage.from(_bucket).createSignedUrl(path, 60 * 60 * 24 * 30);
    } on StorageException catch (e) {
      throw ChatException(e.message);
    }
  }

  Future<void> markMessagesAsRead(String chatId) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _db
          .from('messages')
          .update({'is_read': true})
          .eq('chat_id', chatId)
          .neq('sender_id', uid)
          .eq('is_read', false);
    } catch (_) {
      // Read-receipts are best-effort; never surface this error to the user.
    }
  }

  /// Soft delete — empty out the content and flip `is_deleted`. The row
  /// stays so chat ordering and the deleted-placeholder UI remain correct.
  Future<void> deleteMessage(String messageId) async {
    final uid = _uid;
    if (uid == null) throw ChatException('Not signed in');
    await _db
        .from('messages')
        .update({
          'content': null,
          'media_url': null,
          'is_deleted': true,
        })
        .eq('id', messageId)
        .eq('sender_id', uid);
  }

  // ------------------------------------------------------------------
  // Members / search
  // ------------------------------------------------------------------

  Future<List<UserModel>> searchUsersForChat(String query) async {
    final uid = _uid;
    final trimmed = InputSanitizer.sanitizeText(query, maxLength: 60);
    if (trimmed.isEmpty) return const [];
    if (!RateLimiter.check(RateLimiter.actionSearch)) {
      throw const RateLimitException();
    }
    final safe = sanitizeSearchQuery(trimmed);
    if (safe.isEmpty) return const [];
    final pattern = '%$safe%';

    var filter = _db
        .from('profiles')
        .select()
        .or('username.ilike.$pattern,display_name.ilike.$pattern');
    if (uid != null) {
      filter = filter.neq('id', uid);
    }
    final rows = await filter.limit(10);
    return rows.map<UserModel>(UserModel.fromJson).toList();
  }

  Future<List<UserModel>> fetchChatMembers(String chatId) async {
    final rows = await _db
        .from('chat_members')
        .select('profiles:user_id (*)')
        .eq('chat_id', chatId);

    final out = <UserModel>[];
    for (final r in rows) {
      final p = r['profiles'];
      if (p is Map<String, dynamic>) {
        out.add(UserModel.fromJson(p));
      }
    }
    return out;
  }

  Future<void> updateGroupChat({
    required String chatId,
    String? name,
    String? avatarUrl,
  }) async {
    final update = <String, dynamic>{};
    if (name != null) {
      final cleaned = InputSanitizer.sanitizeText(name, maxLength: 80);
      if (cleaned.isEmpty) {
        throw ChatException('Group name cannot be empty');
      }
      update['name'] = cleaned;
    }
    if (avatarUrl != null) update['avatar_url'] = avatarUrl;
    if (update.isEmpty) return;
    await _db.from('chats').update(update).eq('id', chatId);
  }

  /// Uploads a group avatar to the public avatars bucket and returns a
  /// cache-busted public URL. The path is rooted at the uploader's uid so
  /// the existing avatars-bucket storage RLS (first folder == auth.uid())
  /// permits it; pair with [updateGroupChat] to persist the URL.
  Future<String> uploadGroupPhoto(String chatId, XFile file) async {
    final uid = _uid;
    if (uid == null) throw ChatException('Not signed in');
    final length = await file.length();
    if (!InputSanitizer.validateFileBytes(length, maxMB: 10)) {
      throw ChatException('Image must be smaller than 10MB');
    }
    final sourceName = file.name.isNotEmpty ? file.name : file.path;
    final ext = p.extension(sourceName).toLowerCase().replaceFirst('.', '');
    final safeExt = ext.isEmpty ? 'jpg' : ext;
    const allowed = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'heic', 'heif'];
    if (!allowed.contains(safeExt)) {
      throw ChatException('Group photo must be an image');
    }
    final bytes = await file.readAsBytes();
    final header = bytes.length > 16 ? bytes.sublist(0, 16) : bytes;
    final sniffed = lookupMimeType(sourceName, headerBytes: header);
    if (sniffed != null && !sniffed.startsWith('image/')) {
      throw ChatException('Group photo must be an image');
    }
    final path = '$uid/group_$chatId.$safeExt';
    final contentType = sniffed ?? 'image/jpeg';
    try {
      await _db.storage.from(_avatarBucket).uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: contentType, upsert: true),
          );
    } on StorageException catch (e) {
      throw ChatException(e.message);
    }
    final base = _db.storage.from(_avatarBucket).getPublicUrl(path);
    return '$base?v=${DateTime.now().millisecondsSinceEpoch}';
  }

  Future<void> addMemberToGroup(String chatId, String userId) async {
    await _db.from('chat_members').insert({
      'chat_id': chatId,
      'user_id': userId,
    });
  }

  Future<void> removeMemberFromGroup(String chatId, String userId) async {
    await _db
        .from('chat_members')
        .delete()
        .eq('chat_id', chatId)
        .eq('user_id', userId);
  }

  Future<void> deleteChat(String chatId) async {
    // Membership-cascade: removing the user from chat_members effectively
    // hides the chat from their list. Owner-only group deletion is left for
    // future work.
    final uid = _uid;
    if (uid == null) return;
    await _db
        .from('chat_members')
        .delete()
        .eq('chat_id', chatId)
        .eq('user_id', uid);
  }

  // ------------------------------------------------------------------
  // helpers
  // ------------------------------------------------------------------

  Map<String, dynamic> _normalize(Map<String, dynamic> row) {
    final profile = row['profiles'];
    if (profile is List && profile.isNotEmpty) {
      row['profiles'] = profile.first;
    }
    final shared = row['shared_post'];
    if (shared is Map<String, dynamic>) {
      final inner = shared['profiles'];
      if (inner is List && inner.isNotEmpty) {
        shared['profiles'] = inner.first;
      }
    }
    return row;
  }
}
