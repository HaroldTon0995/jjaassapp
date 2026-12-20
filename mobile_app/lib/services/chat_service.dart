import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';
import '../models/chat_message_model.dart';

class ChatService extends ChangeNotifier {
  static final ChatService instance = ChatService._();
  ChatService._();

  final List<ChatMessageModel> _messages = [];
  List<ChatMessageModel> get messages => List.unmodifiable(_messages);

  StreamSubscription? _streamSub;
  RealtimeChannel? _broadcastChannel;
  Timer? _pollingTimer;
  Timer? _reconnectTimer;
  bool _initialized = false;
  bool _channelHealthy = false;
  String? _activeUserId;
  String? _activeUserRole;
  DateTime? _lastSyncedAt;
  bool _hasMoreOlder = false;
  bool _isLoadingOlder = false;
  bool _hasSyncError = false;
  bool _testForceFailSend = false;
  bool _testLocalOnly = false;
  int _activeChatHolders = 0;

  bool get isSupabaseConfigured =>
      !_testLocalOnly && AppConstants.isSupabaseConfigured;
  bool get hasMoreOlder => _hasMoreOlder;
  bool get isLoadingOlder => _isLoadingOlder;
  bool get hasSyncError => _hasSyncError;

  void setActiveUser(String? userId, {String? role}) {
    final cleanId = userId?.trim();
    if (cleanId != null && cleanId.isNotEmpty && _activeUserId != cleanId) {
      _activeUserId = cleanId;
      _activeUserRole = role ?? _activeUserRole;
      _lastSyncedAt = null;
      if (_initialized && isSupabaseConfigured) {
        _fetchDirectMessages();
      }
    } else if (role != null) {
      _activeUserRole = role;
    }
  }

  void init({String? userId, String? role}) {
    if (userId != null && userId.trim().isNotEmpty) {
      _activeUserId = userId.trim();
    }
    if (role != null) {
      _activeUserRole = role;
    }
    if (_initialized) return;
    _initialized = true;

    if (isSupabaseConfigured) {
      _initBroadcastChannel();
      _listenToRealtimeStream();
      _fetchDirectMessages();
      _restartPollingTimer();
    }
  }

  void _restartPollingTimer() {
    _pollingTimer?.cancel();
    if (!isSupabaseConfigured || !_initialized) return;
    // Broadcast + Realtime deliver instant messages; polling is a low-egress safety net.
    final interval = _activeChatHolders > 0
        ? const Duration(seconds: 20)
        : const Duration(seconds: 60);
    _pollingTimer = Timer.periodic(interval, (_) {
      _fetchDirectMessages(silent: true);
    });
  }

  void _scheduleRealtimeReconnect() {
    if (!isSupabaseConfigured || !_initialized) return;
    if (_reconnectTimer?.isActive == true) return;
    _reconnectTimer = Timer(const Duration(seconds: 3), () {
      if (!isSupabaseConfigured || !_initialized) return;
      _broadcastChannel?.unsubscribe();
      _broadcastChannel = null;
      _streamSub?.cancel();
      _streamSub = null;
      _initBroadcastChannel();
      _listenToRealtimeStream();
      _fetchDirectMessages(silent: true);
    });
  }

  Future<void> ensureConnectedAndRefresh() async {
    if (!isSupabaseConfigured) return;
    if (!_initialized) {
      init();
      return;
    }
    if (!_channelHealthy || _broadcastChannel == null || _streamSub == null) {
      _broadcastChannel?.unsubscribe();
      _broadcastChannel = null;
      _streamSub?.cancel();
      _streamSub = null;
      _initBroadcastChannel();
      _listenToRealtimeStream();
    }
    await _fetchDirectMessages(silent: true);
  }

  void setActiveChatOpen(bool isOpen) {
    if (isOpen) {
      _activeChatHolders++;
      if (_activeChatHolders == 1) {
        _restartPollingTimer();
      }
      ensureConnectedAndRefresh();
    } else {
      if (_activeChatHolders > 0) {
        _activeChatHolders--;
      }
      if (_activeChatHolders == 0) {
        _restartPollingTimer();
      }
    }
  }

  Future<void> refreshMessages() async {
    await ensureConnectedAndRefresh();
  }

  void resetSession() {
    _streamSub?.cancel();
    _streamSub = null;
    _broadcastChannel?.unsubscribe();
    _broadcastChannel = null;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _initialized = false;
    _channelHealthy = false;
    _activeChatHolders = 0;
    _messages.clear();
    _lastSyncedAt = null;
    _hasMoreOlder = false;
    _isLoadingOlder = false;
    _hasSyncError = false;
    _activeUserId = null;
    _activeUserRole = null;
    notifyListeners();
  }

  static int _compareMessages(ChatMessageModel a, ChatMessageModel b) {
    final cmp = a.createdAt.compareTo(b.createdAt);
    if (cmp != 0) return cmp;
    return a.id.compareTo(b.id);
  }

  void _initBroadcastChannel() {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      _broadcastChannel = client.channel('jjaass_chat_room');
      _broadcastChannel!
          .onBroadcast(
            event: 'new_message',
            callback: (payload) {
              try {
                final msg = ChatMessageModel.fromJson(
                    Map<String, dynamic>.from(payload));
                if (_upsertMessages([msg])) {
                  notifyListeners();
                }
              } catch (e) {
                debugPrint('Chat broadcast parse error: $e');
              }
            },
          )
          .onBroadcast(
            event: 'messages_deleted',
            callback: (payload) {
              try {
                final rawIds = payload['ids'];
                final convoId = payload['conversation_id']?.toString();
                bool removed = false;
                if (rawIds is List) {
                  final idSet = rawIds.map((e) => e.toString()).toSet();
                  final before = _messages.length;
                  _messages.removeWhere((m) => idSet.contains(m.id));
                  removed = _messages.length != before;
                } else if (convoId != null && convoId.isNotEmpty) {
                  final before = _messages.length;
                  _messages.removeWhere((m) => m.conversationId == convoId);
                  removed = _messages.length != before;
                }
                if (removed) {
                  notifyListeners();
                }
              } catch (e) {
                debugPrint('Chat delete broadcast parse error: $e');
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.insert,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              try {
                final msg = ChatMessageModel.fromJson(
                  Map<String, dynamic>.from(payload.newRecord),
                );
                if (_upsertMessages([msg])) {
                  notifyListeners();
                }
              } catch (e) {
                debugPrint('Postgres INSERT parse error: $e');
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.update,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              try {
                final msg = ChatMessageModel.fromJson(
                  Map<String, dynamic>.from(payload.newRecord),
                );
                if (_upsertMessages([msg])) {
                  notifyListeners();
                }
              } catch (e) {
                debugPrint('Postgres UPDATE parse error: $e');
              }
            },
          )
          .onPostgresChanges(
            event: PostgresChangeEvent.delete,
            schema: 'public',
            table: 'chat_messages',
            callback: (payload) {
              final deletedId = payload.oldRecord['id']?.toString();
              if (deletedId != null && deletedId.isNotEmpty) {
                final before = _messages.length;
                _messages.removeWhere((m) => m.id == deletedId);
                if (_messages.length != before) {
                  notifyListeners();
                }
              } else {
                _fetchDirectMessages(silent: true);
              }
            },
          )
          .subscribe((status, [error]) {
            if (status == RealtimeSubscribeStatus.subscribed) {
              _channelHealthy = true;
            } else if (status == RealtimeSubscribeStatus.channelError ||
                status == RealtimeSubscribeStatus.timedOut ||
                status == RealtimeSubscribeStatus.closed) {
              _channelHealthy = false;
              _scheduleRealtimeReconnect();
            }
          });
    } catch (e) {
      _channelHealthy = false;
      debugPrint('Chat broadcast channel init error: $e');
    }
  }

  bool _upsertMessages(List<ChatMessageModel> fetched) {
    bool changed = false;
    for (final m in fetched) {
      if (m.id.startsWith('msg_seed_')) continue;
      if (_lastSyncedAt == null || m.createdAt.isAfter(_lastSyncedAt!)) {
        _lastSyncedAt = m.createdAt;
      }
      final idx = _messages.indexWhere((existing) => existing.id == m.id);
      if (idx == -1) {
        _messages.add(m);
        changed = true;
      } else if (_messages[idx].isRead != m.isRead ||
          _messages[idx].sendStatus != ChatSendStatus.sent ||
          _messages[idx].createdAt != m.createdAt) {
        _messages[idx] = m;
        changed = true;
      }
    }
    if (changed) {
      _messages.sort(_compareMessages);
    }
    return changed;
  }

  String? get _effectiveUserId {
    if (_activeUserId != null && _activeUserId!.isNotEmpty) {
      return _activeUserId;
    }
    if (!isSupabaseConfigured) return null;
    try {
      return Supabase.instance.client.auth.currentUser?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> _fetchDirectMessages({bool silent = false}) async {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      const pageSize = 100;
      var query = client.from('chat_messages').select();

      final uid = _effectiveUserId;
      if (uid != null && uid.isNotEmpty && _activeUserRole != 'admin') {
        query = query.or(
          'sender_id.eq.$uid,receiver_id.eq.$uid,conversation_id.ilike.%$uid%',
        );
      }

      final List<dynamic> res = await query
          .order('created_at', ascending: false)
          .limit(pageSize);
      _hasMoreOlder = res.length >= pageSize;

      final fetched = res
          .map((m) => ChatMessageModel.fromJson(m as Map<String, dynamic>))
          .toList();

      final changed = _upsertMessages(fetched);
      final wasError = _hasSyncError;
      _hasSyncError = false;
      if (changed || wasError || !silent) {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Chat fetch failed: $e');
      if (!_hasSyncError) {
        _hasSyncError = true;
        notifyListeners();
      }
    }
  }

  Future<bool> loadOlderMessages() async {
    if (!isSupabaseConfigured || _isLoadingOlder || !_hasMoreOlder) {
      return false;
    }
    if (_messages.isEmpty) return false;
    _isLoadingOlder = true;
    notifyListeners();
    try {
      final client = Supabase.instance.client;
      const pageSize = 100;
      final oldest = _messages.first.createdAt.toUtc().toIso8601String();
      var query = client.from('chat_messages').select().lt('created_at', oldest);

      final uid = _effectiveUserId;
      if (uid != null && uid.isNotEmpty && _activeUserRole != 'admin') {
        query = query.or(
          'sender_id.eq.$uid,receiver_id.eq.$uid,conversation_id.ilike.%$uid%',
        );
      }

      final List<dynamic> res = await query
          .order('created_at', ascending: false)
          .limit(pageSize);
      _hasMoreOlder = res.length >= pageSize;

      final fetched = res
          .map((m) => ChatMessageModel.fromJson(m as Map<String, dynamic>))
          .toList();
      final changed = _upsertMessages(fetched);
      _isLoadingOlder = false;
      notifyListeners();
      return changed;
    } catch (e) {
      debugPrint('Load older chat messages failed: $e');
      _isLoadingOlder = false;
      notifyListeners();
      return false;
    }
  }

  void _listenToRealtimeStream() {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      _streamSub = client
          .from('chat_messages')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: true)
          .listen((data) {
            final fetched = data
                .map((m) => ChatMessageModel.fromJson(m))
                .toList();
            if (_upsertMessages(fetched)) {
              notifyListeners();
            }
          }, onError: (err) {
            debugPrint('Chat Realtime stream error: $err');
            _scheduleRealtimeReconnect();
          }, onDone: () {
            _scheduleRealtimeReconnect();
          });
    } catch (e) {
      debugPrint('Chat Realtime stream setup failed: $e');
    }
  }

  Future<bool> sendMessage({
    required String conversationId,
    String? orderId,
    required String senderId,
    required String senderName,
    required String senderRole,
    String? receiverId,
    String? receiverName,
    String? receiverRole,
    required String text,
  }) async {
    final clean = text.trim();
    if (clean.isEmpty) return false;

    final authUid = isSupabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    final resolvedSenderId =
        (senderRole != 'admin' && authUid != null && authUid.isNotEmpty)
            ? authUid
            : senderId;

    final now = DateTime.now();
    final optimisticCreatedAt =
        (_messages.isNotEmpty && _messages.last.createdAt.isAfter(now))
            ? _messages.last.createdAt.add(const Duration(milliseconds: 1))
            : now;

    final newMsg = ChatMessageModel(
      id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
      conversationId: conversationId,
      orderId: orderId,
      senderId: resolvedSenderId,
      senderName: senderName,
      senderRole: senderRole,
      receiverId: receiverId,
      receiverName: receiverName,
      receiverRole: receiverRole,
      message: clean,
      createdAt: optimisticCreatedAt,
      sendStatus:
          isSupabaseConfigured ? ChatSendStatus.sending : ChatSendStatus.sent,
    );

    _messages.add(newMsg);
    _messages.sort(_compareMessages);
    notifyListeners();

    return _persistAndBroadcast(newMsg);
  }

  Future<bool> retryMessage(String messageId) async {
    final idx = _messages.indexWhere((m) => m.id == messageId);
    if (idx == -1) return false;
    final msg = _messages[idx].copyWith(sendStatus: ChatSendStatus.sending);
    _messages[idx] = msg;
    notifyListeners();
    return _persistAndBroadcast(msg);
  }

  Future<bool> _persistAndBroadcast(ChatMessageModel msg) async {
    if (_testForceFailSend) {
      _updateMessageStatus(msg.id, ChatSendStatus.failed);
      return false;
    }
    if (!isSupabaseConfigured) return true;

    try {
      final client = Supabase.instance.client;
      ChatMessageModel finalMsg = msg.copyWith(sendStatus: ChatSendStatus.sent);
      try {
        final inserted = await client
            .from('chat_messages')
            .insert(msg.toInsertJson())
            .select()
            .single();
        finalMsg = ChatMessageModel.fromJson(
          Map<String, dynamic>.from(inserted),
        );
      } catch (_) {
        await client.from('chat_messages').insert(msg.toInsertJson());
      }
      _upsertMessages([finalMsg]);
      notifyListeners();
      try {
        _broadcastChannel?.sendBroadcastMessage(
          event: 'new_message',
          payload: finalMsg.toJson(),
        );
      } catch (e) {
        debugPrint('Supabase broadcast send failed: $e');
      }
      return true;
    } catch (e) {
      debugPrint('Supabase insert chat message failed: $e');
      _updateMessageStatus(msg.id, ChatSendStatus.failed);
      return false;
    }
  }

  void _updateMessageStatus(String id, ChatSendStatus status) {
    final idx = _messages.indexWhere((m) => m.id == id);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(sendStatus: status);
      notifyListeners();
    }
  }

  @visibleForTesting
  void addTestMessage(ChatMessageModel msg) {
    _messages.add(msg);
    _messages.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    notifyListeners();
  }

  @visibleForTesting
  void setTestMode({bool localOnly = false, bool forceFailSend = false}) {
    _testLocalOnly = localOnly;
    _testForceFailSend = forceFailSend;
  }

  @visibleForTesting
  void resetForTest() {
    _messages.clear();
    _lastSyncedAt = null;
    _hasMoreOlder = false;
    _isLoadingOlder = false;
    _activeUserId = null;
    _activeUserRole = null;
    _testLocalOnly = false;
    _testForceFailSend = false;
    notifyListeners();
  }

  List<ChatMessageModel> getConversationMessages(String conversationId) {
    return _messages
        .where((m) => m.conversationId == conversationId)
        .toList()
      ..sort(_compareMessages);
  }

  int getUnreadCount(String currentUserId, String currentRole) {
    return _messages.where((m) {
      if (m.isRead) return false;
      if (m.senderRole == currentRole) return false;
      if (currentRole == 'admin') return true;
      if (m.receiverId == currentUserId ||
          m.conversationId.contains(currentUserId) ||
          m.senderId == currentUserId) {
        return true;
      }
      return false;
    }).length;
  }

  void markConversationAsRead(String conversationId, String currentRole) {
    bool updated = false;
    for (int i = 0; i < _messages.length; i++) {
      if (_messages[i].conversationId == conversationId &&
          _messages[i].senderRole != currentRole &&
          !_messages[i].isRead) {
        _messages[i] = ChatMessageModel(
          id: _messages[i].id,
          conversationId: _messages[i].conversationId,
          orderId: _messages[i].orderId,
          senderId: _messages[i].senderId,
          senderName: _messages[i].senderName,
          senderRole: _messages[i].senderRole,
          receiverId: _messages[i].receiverId,
          receiverName: _messages[i].receiverName,
          receiverRole: _messages[i].receiverRole,
          message: _messages[i].message,
          isRead: true,
          createdAt: _messages[i].createdAt,
        );
        updated = true;
      }
    }
    if (updated) {
      notifyListeners();
      if (isSupabaseConfigured) {
        try {
          final client = Supabase.instance.client;
          client
              .from('chat_messages')
              .update({'is_read': true})
              .eq('conversation_id', conversationId)
              .neq('sender_role', currentRole)
              .catchError((_) {});
        } catch (_) {}
      }
    }
  }

  Future<bool> deleteMessagesByIds(List<String> ids) async {
    if (ids.isEmpty) return true;
    final idSet = ids.toSet();
    final backup = List<ChatMessageModel>.from(_messages);
    _messages.removeWhere((m) => idSet.contains(m.id));
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client.from('chat_messages').delete().inFilter('id', ids);
        try {
          _broadcastChannel?.sendBroadcastMessage(
            event: 'messages_deleted',
            payload: {'ids': ids},
          );
        } catch (_) {}
      } catch (e) {
        debugPrint('Supabase delete selected chat messages failed: $e');
        _messages
          ..clear()
          ..addAll(backup);
        notifyListeners();
        return false;
      }
    }
    return true;
  }

  Future<bool> deleteConversationMessages(String conversationId) async {
    final backup = List<ChatMessageModel>.from(_messages);
    _messages.removeWhere((m) => m.conversationId == conversationId);
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('chat_messages')
            .delete()
            .eq('conversation_id', conversationId);
        try {
          _broadcastChannel?.sendBroadcastMessage(
            event: 'messages_deleted',
            payload: {'conversation_id': conversationId},
          );
        } catch (_) {}
      } catch (e) {
        debugPrint('Supabase delete conversation messages failed: $e');
        _messages
          ..clear()
          ..addAll(backup);
        notifyListeners();
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _broadcastChannel?.unsubscribe();
    _pollingTimer?.cancel();
    _reconnectTimer?.cancel();
    super.dispose();
  }
}
