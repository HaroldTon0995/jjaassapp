import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';
import '../models/notification_model.dart';

class NotificationService extends ChangeNotifier {
  static final NotificationService instance = NotificationService._();
  NotificationService._();

  final List<NotificationModel> _notifications = [];
  final Set<String> _shownPopupIds = {};
  RealtimeChannel? _channel;
  StreamSubscription? _streamSub;
  Timer? _pollingTimer;
  String? _activeUserId;
  bool _initialized = false;

  List<NotificationModel> get notifications => List.unmodifiable(_notifications);

  int get unreadCount => _notifications.where((n) => !n.isRead).length;

  /// Returns the newest unread `refund_confirmed` notification that hasn't
  /// popped up yet in this app session.
  NotificationModel? get nextUnreadRefundConfirmed {
    for (final n in _notifications) {
      if (!n.isRead &&
          n.type == 'refund_confirmed' &&
          !_shownPopupIds.contains(n.id)) {
        return n;
      }
    }
    return null;
  }

  void markPopupShown(String id) {
    _shownPopupIds.add(id);
  }

  void init(String? userId) {
    final cleanId = (userId ?? '').trim();
    if (cleanId.isEmpty || !AppConstants.isSupabaseConfigured) return;

    if (_initialized && _activeUserId == cleanId) {
      refresh();
      return;
    }

    resetSession(notify: false);
    _activeUserId = cleanId;
    _initialized = true;

    _subscribeRealtime(cleanId);
    _fetchNotifications(cleanId);
    // Relaxed fallback poll (Realtime handles instant notifications)
    _pollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_activeUserId != null) {
        _fetchNotifications(_activeUserId!);
      }
    });
  }

  Future<void> refresh() async {
    if (_activeUserId == null || !AppConstants.isSupabaseConfigured) return;
    await _fetchNotifications(_activeUserId!);
  }

  void _subscribeRealtime(String userId) {
    try {
      final client = Supabase.instance.client;
      _channel = client.channel('public:notifications_$userId');
      _channel!
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'notifications',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'user_id',
              value: userId,
            ),
            callback: (payload) {
              try {
                if (payload.newRecord.isNotEmpty) {
                  final notif = NotificationModel.fromJson(
                    Map<String, dynamic>.from(payload.newRecord),
                  );
                  if (_upsert([notif])) {
                    notifyListeners();
                  }
                }
              } catch (e) {
                debugPrint('Notification realtime parse error: $e');
              }
            },
          )
          .subscribe();

      _streamSub = client
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .listen(
            (rows) {
              final list = rows.map(NotificationModel.fromJson).toList();
              if (_upsert(list)) {
                notifyListeners();
              }
            },
            onError: (err) {
              debugPrint('Notification stream error: $err');
            },
          );
    } catch (e) {
      debugPrint('Notification realtime setup error: $e');
    }
  }

  Future<void> _fetchNotifications(String userId) async {
    try {
      final client = Supabase.instance.client;
      final List<dynamic> rows = await client
          .from('notifications')
          .select()
          .eq('user_id', userId)
          .order('created_at', ascending: false)
          .limit(50);
      final fetched = rows
          .map((r) => NotificationModel.fromJson(Map<String, dynamic>.from(r)))
          .toList();
      if (_upsert(fetched)) {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('Notification fetch skipped: $e');
    }
  }

  bool _upsert(List<NotificationModel> incoming) {
    bool changed = false;
    for (final n in incoming) {
      final idx = _notifications.indexWhere((e) => e.id == n.id);
      if (idx == -1) {
        _notifications.add(n);
        changed = true;
      } else if (_notifications[idx].isRead != n.isRead ||
          _notifications[idx].message != n.message ||
          _notifications[idx].title != n.title) {
        _notifications[idx] = n;
        changed = true;
      }
    }
    if (changed) {
      _notifications.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    }
    return changed;
  }

  Future<void> markAsRead(String id) async {
    final idx = _notifications.indexWhere((n) => n.id == id);
    if (idx != -1 && !_notifications[idx].isRead) {
      final cur = _notifications[idx];
      _notifications[idx] = NotificationModel(
        id: cur.id,
        userId: cur.userId,
        targetRole: cur.targetRole,
        title: cur.title,
        message: cur.message,
        type: cur.type,
        orderId: cur.orderId,
        isRead: true,
        createdAt: cur.createdAt,
      );
      _shownPopupIds.add(id);
      notifyListeners();
    }
    if (AppConstants.isSupabaseConfigured) {
      try {
        await Supabase.instance.client
            .from('notifications')
            .update({'is_read': true})
            .eq('id', id);
      } catch (e) {
        debugPrint('Notification markAsRead error: $e');
      }
    }
  }

  Future<void> markAllAsRead() async {
    bool changed = false;
    for (int i = 0; i < _notifications.length; i++) {
      if (!_notifications[i].isRead) {
        final cur = _notifications[i];
        _notifications[i] = NotificationModel(
          id: cur.id,
          userId: cur.userId,
          targetRole: cur.targetRole,
          title: cur.title,
          message: cur.message,
          type: cur.type,
          orderId: cur.orderId,
          isRead: true,
          createdAt: cur.createdAt,
        );
        _shownPopupIds.add(cur.id);
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
    if (AppConstants.isSupabaseConfigured && _activeUserId != null) {
      try {
        await Supabase.instance.client
            .from('notifications')
            .update({'is_read': true})
            .eq('user_id', _activeUserId!)
            .eq('is_read', false);
      } catch (e) {
        debugPrint('Notification markAllAsRead error: $e');
      }
    }
  }

  void resetSession({bool notify = true}) {
    _streamSub?.cancel();
    _streamSub = null;
    _channel?.unsubscribe();
    _channel = null;
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _activeUserId = null;
    _initialized = false;
    _notifications.clear();
    _shownPopupIds.clear();
    if (notify) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    resetSession(notify: false);
    super.dispose();
  }
}
