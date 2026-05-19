import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_client.dart';

typedef MessagePayloadHandler = void Function(Map<String, dynamic> newRow);

/// Thin wrapper around Supabase realtime channels. Each subscribe* call
/// returns a [RealtimeChannel] that the caller is responsible for tearing
/// down with [unsubscribe] (typically inside `ref.onDispose` or `dispose`).
class ChatRealtimeService {
  ChatRealtimeService();

  SupabaseClient get _db => SupabaseService.client;

  /// Subscribe to INSERT and UPDATE events on the messages table for a
  /// single chat. Update events let us reflect read-receipts and soft
  /// deletes in real time.
  RealtimeChannel subscribeToChat({
    required String chatId,
    required MessagePayloadHandler onInsert,
    required MessagePayloadHandler onUpdate,
  }) {
    final channel = _db.channel('chat:$chatId')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'chat_id',
          value: chatId,
        ),
        callback: (payload) => onInsert(payload.newRecord),
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.update,
        schema: 'public',
        table: 'messages',
        filter: PostgresChangeFilter(
          type: PostgresChangeFilterType.eq,
          column: 'chat_id',
          value: chatId,
        ),
        callback: (payload) => onUpdate(payload.newRecord),
      )
      ..subscribe();
    return channel;
  }

  /// Listens for any new message across all chats — the chat-list provider
  /// uses this to refresh previews and bump the unread badge.
  RealtimeChannel subscribeToAnyMessage(MessagePayloadHandler onInsert) {
    final channel = _db.channel('chat:all-messages')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'messages',
        callback: (payload) => onInsert(payload.newRecord),
      )
      ..subscribe();
    return channel;
  }

  Future<void> unsubscribe(RealtimeChannel channel) async {
    await _db.removeChannel(channel);
  }
}
