import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../shared/models/chat_model.dart';
import '../../../../shared/models/message_model.dart';
import '../../../../shared/models/user_model.dart';
import '../../data/chat_realtime_service.dart';
import '../../data/chat_repository.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository();
});

final chatRealtimeServiceProvider = Provider<ChatRealtimeService>((ref) {
  return ChatRealtimeService();
});

// --------------------------------------------------------------------
// CHAT LIST
// --------------------------------------------------------------------

class ChatListState {
  final List<ChatModel> chats;
  final bool isLoading;
  final String? error;

  const ChatListState({
    this.chats = const [],
    this.isLoading = true,
    this.error,
  });

  ChatListState copyWith({
    List<ChatModel>? chats,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      ChatListState(
        chats: chats ?? this.chats,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

class ChatListController extends StateNotifier<ChatListState> {
  ChatListController(this._repo, this._realtime, this._ref)
      : super(const ChatListState()) {
    refresh();
    _subscribe();
  }

  final ChatRepository _repo;
  final ChatRealtimeService _realtime;
  final Ref _ref;
  RealtimeChannel? _channel;
  Timer? _debounce;

  Future<void> refresh() async {
    try {
      final chats = await _repo.fetchChatList();
      state = ChatListState(chats: chats, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void _subscribe() {
    _channel = _realtime.subscribeToAnyMessage((_) {
      // Coalesce bursts: when many messages land back-to-back, we only do
      // one fetch every 300ms instead of hammering the API.
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () {
        refresh();
        _ref.invalidate(unreadCountProvider);
      });
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    final ch = _channel;
    if (ch != null) _realtime.unsubscribe(ch);
    super.dispose();
  }
}

final chatListProvider =
    StateNotifierProvider<ChatListController, ChatListState>((ref) {
  return ChatListController(
    ref.watch(chatRepositoryProvider),
    ref.watch(chatRealtimeServiceProvider),
    ref,
  );
});

// --------------------------------------------------------------------
// UNREAD COUNT
// --------------------------------------------------------------------

final unreadCountProvider = FutureProvider<int>((ref) async {
  return ref.watch(chatRepositoryProvider).fetchUnreadCount();
});

// --------------------------------------------------------------------
// MESSAGES (per chat)
// --------------------------------------------------------------------

class MessagesState {
  final List<MessageModel> messages; // newest first (index 0 = newest)
  final bool isLoading;
  final bool isLoadingMore;
  final bool isSending;
  final bool hasMore;
  final double? uploadProgress; // null if no media in flight
  final String? error;

  const MessagesState({
    this.messages = const [],
    this.isLoading = true,
    this.isLoadingMore = false,
    this.isSending = false,
    this.hasMore = true,
    this.uploadProgress,
    this.error,
  });

  MessagesState copyWith({
    List<MessageModel>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? isSending,
    bool? hasMore,
    double? uploadProgress,
    bool clearUpload = false,
    String? error,
    bool clearError = false,
  }) =>
      MessagesState(
        messages: messages ?? this.messages,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        isSending: isSending ?? this.isSending,
        hasMore: hasMore ?? this.hasMore,
        uploadProgress:
            clearUpload ? null : (uploadProgress ?? this.uploadProgress),
        error: clearError ? null : (error ?? this.error),
      );
}

class MessagesController extends StateNotifier<MessagesState> {
  MessagesController(this._repo, this._realtime, this._ref, this._chatId)
      : super(const MessagesState()) {
    _load();
    _subscribe();
    _markRead();
  }

  final ChatRepository _repo;
  final ChatRealtimeService _realtime;
  final Ref _ref;
  final String _chatId;
  RealtimeChannel? _channel;

  static const _pageSize = 30;

  Future<void> _load() async {
    try {
      final list = await _repo.fetchMessages(_chatId, offset: 0);
      if (!mounted) return;
      state = state.copyWith(
        messages: list,
        isLoading: false,
        hasMore: list.length == _pageSize,
        clearError: true,
      );
    } catch (e) {
      if (!mounted) return;
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore || state.isLoading) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final more = await _repo.fetchMessages(
        _chatId,
        offset: state.messages.length,
      );
      state = state.copyWith(
        messages: [...state.messages, ...more],
        isLoadingMore: false,
        hasMore: more.length == _pageSize,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.toString());
    }
  }

  /// Returns `true` when the message was sent, `false` on empty input or
  /// failure — lets the input bar keep the draft for retry on failure.
  Future<bool> sendText(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;
    state = state.copyWith(isSending: true);
    try {
      final msg = await _repo.sendMessage(
        chatId: _chatId,
        content: trimmed,
        type: MessageType.text,
      );
      _prepend(msg);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    } finally {
      state = state.copyWith(isSending: false);
    }
  }

  Future<void> sendMedia(XFile file, MessageType type) async {
    state = state.copyWith(uploadProgress: 0.05, isSending: true);
    try {
      // Real progress isn't exposed by supabase storage; we fake a couple
      // of ticks so the UI feels responsive.
      Future<void>.delayed(const Duration(milliseconds: 200), () {
        if (mounted && state.uploadProgress != null) {
          state = state.copyWith(uploadProgress: 0.4);
        }
      });
      final msg = await _repo.sendMessage(
        chatId: _chatId,
        type: type,
        mediaFile: file,
      );
      _prepend(msg);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      state = state.copyWith(isSending: false, clearUpload: true);
    }
  }

  Future<void> sendSharedPost(String postId) async {
    state = state.copyWith(isSending: true);
    try {
      final msg = await _repo.sendMessage(
        chatId: _chatId,
        type: MessageType.postShare,
        sharedPostId: postId,
      );
      _prepend(msg);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    } finally {
      state = state.copyWith(isSending: false);
    }
  }

  Future<void> deleteMessage(String id) async {
    try {
      await _repo.deleteMessage(id);
      final updated = state.messages
          .map((m) =>
              m.id == id ? m.copyWith(isDeleted: true, content: null) : m)
          .toList();
      state = state.copyWith(messages: updated);
    } catch (e) {
      state = state.copyWith(error: e.toString());
    }
  }

  void _prepend(MessageModel msg) {
    if (state.messages.any((m) => m.id == msg.id)) return;
    state = state.copyWith(messages: [msg, ...state.messages]);
  }

  Future<void> _markRead() async {
    await _repo.markMessagesAsRead(_chatId);
    _ref.invalidate(unreadCountProvider);
  }

  void _subscribe() {
    _channel = _realtime.subscribeToChat(
      chatId: _chatId,
      onInsert: (row) async {
        final id = row['id'] as String?;
        if (id == null) return;
        if (state.messages.any((m) => m.id == id)) return;
        // Re-fetch the row with joins so the message renders with author +
        // shared post data, not the raw insert payload.
        try {
          final list = await _repo.fetchMessages(_chatId, offset: 0, limit: 1);
          if (list.isNotEmpty) {
            final first = list.first;
            if (state.messages.any((m) => m.id == first.id)) return;
            state = state.copyWith(messages: [first, ...state.messages]);
            _markRead();
          }
        } catch (_) {}
      },
      onUpdate: (row) {
        final id = row['id'] as String?;
        if (id == null) return;
        final idx = state.messages.indexWhere((m) => m.id == id);
        if (idx == -1) return;
        final m = state.messages[idx];
        final next = [...state.messages]..[idx] = m.copyWith(
            isRead: (row['is_read'] as bool?) ?? m.isRead,
            isDeleted: (row['is_deleted'] as bool?) ?? m.isDeleted,
            content: row['content'] as String?,
          );
        state = state.copyWith(messages: next);
      },
    );
  }

  @override
  void dispose() {
    final ch = _channel;
    if (ch != null) _realtime.unsubscribe(ch);
    super.dispose();
  }
}

final messagesProvider = StateNotifierProvider.autoDispose
    .family<MessagesController, MessagesState, String>((ref, chatId) {
  return MessagesController(
    ref.watch(chatRepositoryProvider),
    ref.watch(chatRealtimeServiceProvider),
    ref,
    chatId,
  );
});

// --------------------------------------------------------------------
// MEMBERS
// --------------------------------------------------------------------

final chatMembersProvider =
    FutureProvider.family<List<UserModel>, String>((ref, chatId) async {
  return ref.watch(chatRepositoryProvider).fetchChatMembers(chatId);
});

final chatDetailProvider =
    FutureProvider.family<ChatModel?, String>((ref, chatId) async {
  return ref.watch(chatRepositoryProvider).fetchChat(chatId);
});

// --------------------------------------------------------------------
// USER SEARCH (for new chat / add member)
// --------------------------------------------------------------------

class UserSearchState {
  final String query;
  final List<UserModel> results;
  final bool isLoading;

  const UserSearchState({
    this.query = '',
    this.results = const [],
    this.isLoading = false,
  });

  UserSearchState copyWith({
    String? query,
    List<UserModel>? results,
    bool? isLoading,
  }) =>
      UserSearchState(
        query: query ?? this.query,
        results: results ?? this.results,
        isLoading: isLoading ?? this.isLoading,
      );
}

class UserSearchController extends StateNotifier<UserSearchState> {
  UserSearchController(this._repo) : super(const UserSearchState());

  final ChatRepository _repo;
  Timer? _debounce;

  void onQueryChanged(String value) {
    state = state.copyWith(query: value);
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      state = state.copyWith(results: const [], isLoading: false);
      return;
    }
    state = state.copyWith(isLoading: true);
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final list = await _repo.searchUsersForChat(trimmed);
        if (!mounted || state.query.trim() != trimmed) return;
        state = state.copyWith(results: list, isLoading: false);
      } catch (_) {
        state = state.copyWith(isLoading: false);
      }
    });
  }

  void clear() {
    _debounce?.cancel();
    state = const UserSearchState();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}

final userSearchProvider =
    StateNotifierProvider.autoDispose<UserSearchController, UserSearchState>(
        (ref) {
  return UserSearchController(ref.watch(chatRepositoryProvider));
});
