import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';
import '../models/delivery_issue_model.dart';

class DeliveryIssueService extends ChangeNotifier {
  static final DeliveryIssueService instance = DeliveryIssueService._();
  DeliveryIssueService._();

  final List<DeliveryIssueModel> _issues = [];
  List<DeliveryIssueModel> get issues => List.unmodifiable(_issues);

  RealtimeChannel? _broadcastChannel;
  RealtimeChannel? _postgresChannel;
  StreamSubscription? _streamSub;
  Timer? _pollingTimer;
  bool _initialized = false;
  bool _hasLoadedFromServer = false;

  bool get isSupabaseConfigured => AppConstants.isSupabaseConfigured;

  void init() {
    if (_initialized) return;
    _initialized = true;

    if (isSupabaseConfigured) {
      _initBroadcast();
      _listenToRealtimeStream();
      _fetchDirectIssues();
      _pollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
        _fetchDirectIssues(silent: true);
      });
    } else {
      if (_issues.isEmpty) {
        _seedInitialMockIssues();
      }
    }
  }

  void _seedInitialMockIssues() {
    if (_issues.isNotEmpty || _hasLoadedFromServer) return;
    final now = DateTime.now();
    _issues.addAll([
      DeliveryIssueModel(
        id: 'CLM-008447',
        orderId: '#ORD-008447',
        customerId: 'usr_haroldcristonborbo',
        customerName: 'haroldcristonborbo',
        customerPhone: '+63 912 345 6789',
        issueType: 'Seal Torn / Damaged',
        affectedGallonsCount: 1,
        description:
            'Cap sanitary plastic shrink seal arrived torn along the neck. Requesting replacement swap container.',
        status: 'pending',
        createdAt: now.subtract(const Duration(hours: 3)),
        isTransactionDone: false,
      ),
    ]);
  }

  void _initBroadcast() {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      _broadcastChannel = client.channel('jjaass_delivery_issues');
      _broadcastChannel!
          .onBroadcast(
            event: 'issue_updated',
            callback: (payload) {
              try {
                final issue = DeliveryIssueModel.fromJson(
                  Map<String, dynamic>.from(payload),
                );
                final idx = _issues.indexWhere((i) => i.id == issue.id);
                if (idx >= 0) {
                  _issues[idx] = issue;
                } else {
                  _issues.insert(0, issue);
                }
                _hasLoadedFromServer = true;
                notifyListeners();
              } catch (e) {
                debugPrint('Issue broadcast parse error: $e');
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('Issue broadcast init error: $e');
    }
  }

  Future<void> refresh({bool silent = true}) =>
      _fetchDirectIssues(silent: silent);

  Future<void> _fetchDirectIssues({bool silent = false}) async {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      final List<dynamic> res = await client
          .from('delivery_issues')
          .select(
            'id, order_id, customer_id, customer_name, customer_phone, issue_type, affected_gallons_count, description, status, admin_feedback, created_at, resolved_at, is_transaction_done',
          )
          .order('created_at', ascending: false)
          .limit(100);
      final fetched = res
          .map((m) => DeliveryIssueModel.fromJson(m as Map<String, dynamic>))
          .toList();

      _hasLoadedFromServer = true;
      final fetchedIds = fetched.map((f) => f.id).toSet();
      final int beforeLen = _issues.length;
      _issues.removeWhere((i) => !fetchedIds.contains(i.id));
      bool changed = _issues.length != beforeLen;

      for (var f in fetched) {
        final idx = _issues.indexWhere((i) => i.id == f.id);
        if (idx >= 0) {
          if (_issues[idx].status != f.status ||
              _issues[idx].adminFeedback != f.adminFeedback ||
              _issues[idx].isTransactionDone != f.isTransactionDone) {
            _issues[idx] = f;
            changed = true;
          }
        } else {
          _issues.add(f);
          changed = true;
        }
      }
      if (changed || !silent) {
        notifyListeners();
      }
    } catch (_) {
      // Retain local memory issues silently
    }
  }

  void _listenToRealtimeStream() {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;

      // 1. Live Postgres changes listener
      _postgresChannel = client.channel('public:delivery_issues_realtime');
      _postgresChannel!
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'delivery_issues',
            callback: (payload) {
              try {
                final record = payload.newRecord;
                if (record.isNotEmpty) {
                  final issue = DeliveryIssueModel.fromJson(record);
                  final idx = _issues.indexWhere((i) => i.id == issue.id);
                  if (idx >= 0) {
                    _issues[idx] = issue;
                  } else {
                    _issues.insert(0, issue);
                  }
                  _hasLoadedFromServer = true;
                  notifyListeners();
                } else if (payload.eventType == PostgresChangeEvent.delete) {
                  final oldRecord = payload.oldRecord;
                  final id = oldRecord['id']?.toString();
                  if (id != null) {
                    _issues.removeWhere((i) => i.id == id);
                    notifyListeners();
                  }
                }
              } catch (e) {
                debugPrint('Mobile issues realtime postgres error: $e');
              }
            },
          )
          .subscribe();

      // 2. Stream subscription backup
      _streamSub = client
          .from('delivery_issues')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .listen((data) {
            final fetched = data
                .map((m) => DeliveryIssueModel.fromJson(m))
                .toList();
            _hasLoadedFromServer = true;
            final fetchedIds = fetched.map((f) => f.id).toSet();
            _issues.removeWhere((i) => !fetchedIds.contains(i.id));
            for (var f in fetched) {
              final idx = _issues.indexWhere((i) => i.id == f.id);
              if (idx >= 0) {
                _issues[idx] = f;
              } else {
                _issues.add(f);
              }
            }
            notifyListeners();
          }, onError: (err) {
            debugPrint('Delivery issues stream error: $err');
          });
    } catch (e) {
      debugPrint('Delivery issues stream init error: $e');
    }
  }

  Future<String?> submitIssue({
    required String orderId,
    required String customerId,
    required String customerName,
    required String customerPhone,
    required String issueType,
    required int affectedGallonsCount,
    String? photoUrl,
    String? photoBase64,
    required String description,
  }) async {
    final authUid = isSupabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.id
        : null;
    final resolvedCustomerId =
        (authUid != null && authUid.isNotEmpty) ? authUid : customerId;
    final cleanId = 'CLM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final newIssue = DeliveryIssueModel(
      id: cleanId,
      orderId: orderId,
      customerId: resolvedCustomerId,
      customerName: customerName,
      customerPhone: customerPhone,
      issueType: issueType,
      affectedGallonsCount: affectedGallonsCount,
      photoUrl: photoUrl,
      photoBase64: photoBase64,
      description: description.trim(),
      status: 'pending',
      createdAt: DateTime.now(),
      isTransactionDone: false,
    );

    _issues.insert(0, newIssue);
    _hasLoadedFromServer = true;
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        _broadcastChannel?.sendBroadcastMessage(
          event: 'issue_updated',
          payload: newIssue.toJson(),
        );
      } catch (_) {}

      try {
        final client = Supabase.instance.client;
        await client.from('delivery_issues').upsert(newIssue.toJson());
      } catch (e) {
        debugPrint('Supabase insert delivery issue error: $e');
        return e.toString();
      }
    }
    return null;
  }

  Future<void> acceptIssue(String issueId, {String? adminFeedback, bool markDone = false}) async {
    final idx = _issues.indexWhere((i) => i.id == issueId);
    if (idx < 0) return;

    final updated = _issues[idx].copyWith(
      status: 'accepted',
      adminFeedback: adminFeedback ?? 'Approved for replacement swap on your next order delivery.',
      resolvedAt: DateTime.now(),
      isTransactionDone: markDone,
    );

    _issues[idx] = updated;
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        _broadcastChannel?.sendBroadcastMessage(
          event: 'issue_updated',
          payload: updated.toJson(),
        );
      } catch (_) {}

      try {
        final client = Supabase.instance.client;
        await client.from('delivery_issues').upsert(updated.toJson());
      } catch (e) {
        debugPrint('Supabase accept delivery issue error: $e');
      }
    }
  }

  Future<void> completeTransaction(String issueId) async {
    final idx = _issues.indexWhere((i) => i.id == issueId);
    if (idx < 0) return;

    final updated = _issues[idx].copyWith(
      status: 'completed',
      isTransactionDone: true,
      resolvedAt: DateTime.now(),
    );

    _issues[idx] = updated;
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        _broadcastChannel?.sendBroadcastMessage(
          event: 'issue_updated',
          payload: updated.toJson(),
        );
      } catch (_) {}

      try {
        final client = Supabase.instance.client;
        await client.from('delivery_issues').upsert(updated.toJson());
      } catch (e) {
        debugPrint('Supabase complete delivery issue error: $e');
      }
    }
  }

  Future<void> declineIssue(String issueId, String reason) async {
    final idx = _issues.indexWhere((i) => i.id == issueId);
    if (idx < 0) return;

    final updated = _issues[idx].copyWith(
      status: 'declined',
      adminFeedback: reason.trim(),
      resolvedAt: DateTime.now(),
      isTransactionDone: true,
    );

    _issues[idx] = updated;
    notifyListeners();

    if (isSupabaseConfigured) {
      try {
        _broadcastChannel?.sendBroadcastMessage(
          event: 'issue_updated',
          payload: updated.toJson(),
        );
      } catch (_) {}

      try {
        final client = Supabase.instance.client;
        await client.from('delivery_issues').upsert(updated.toJson());
      } catch (e) {
        debugPrint('Supabase decline delivery issue error: $e');
      }
    }
  }

  List<String> redeemSwap(
    String customerId,
    int gallonsCount, {
    String customerName = '',
  }) {
    final redeemedIds = <String>[];
    final normName = customerName.trim().toLowerCase();
    int remainingToRedeem = gallonsCount;
    for (int i = 0; i < _issues.length; i++) {
      final issue = _issues[i];
      final matches = (customerId.isNotEmpty && issue.customerId == customerId) ||
          (normName.isNotEmpty &&
              issue.customerName.trim().toLowerCase() == normName) ||
          (customerId.isNotEmpty && issue.customerName == customerId);
      if (matches && issue.status == 'accepted' && !issue.isTransactionDone) {
        final updated = issue.copyWith(
          status: 'redeemed',
          isTransactionDone: true,
          resolvedAt: DateTime.now(),
        );
        _issues[i] = updated;
        redeemedIds.add(updated.id);
        remainingToRedeem -= updated.affectedGallonsCount;
        if (isSupabaseConfigured) {
          try {
            _broadcastChannel?.sendBroadcastMessage(
              event: 'issue_updated',
              payload: updated.toJson(),
            );
          } catch (_) {}
          try {
            Supabase.instance.client
                .from('delivery_issues')
                .upsert(updated.toJson())
                .catchError((_) {});
          } catch (_) {}
        }
        if (remainingToRedeem <= 0) break;
      }
    }
    notifyListeners();
    return redeemedIds;
  }

  /// Restores redeemed swap claim(s) back to 'accepted' when a swap replacement order
  /// is cancelled (by Customer or Admin), so the Free Swap banner reappears in Order Water.
  Future<int> restoreSwapFromCancelledOrder({
    required String customerId,
    required String customerName,
    required String waterType,
    String? deliveryNote,
  }) async {
    final note = deliveryNote ?? '';
    final wt = waterType.toLowerCase();
    final isSwapOrder = note.contains('[SWAP CLAIM') ||
        note.contains('[SWAP_REPLACEMENT:') ||
        wt.contains('free swap') ||
        wt.contains('swap replacement');
    if (!isSwapOrder) return 0;

    final extractedIds = RegExp(r'CLM-[A-Za-z0-9_-]+')
        .allMatches(note)
        .map((m) => m.group(0)!)
        .toSet();
    final normName = customerName.trim().toLowerCase();
    int restoredGallons = 0;

    for (int i = 0; i < _issues.length; i++) {
      final issue = _issues[i];
      if (issue.status != 'redeemed') continue;
      final matchesById = extractedIds.isNotEmpty && extractedIds.contains(issue.id);
      final matchesByCustomer = extractedIds.isEmpty &&
          ((customerId.isNotEmpty && issue.customerId == customerId) ||
              (normName.isNotEmpty &&
                  issue.customerName.trim().toLowerCase() == normName));

      if (matchesById || matchesByCustomer) {
        final restored = issue.copyWith(
          status: 'accepted',
          isTransactionDone: false,
        );
        _issues[i] = restored;
        restoredGallons += restored.affectedGallonsCount;
        if (isSupabaseConfigured) {
          try {
            _broadcastChannel?.sendBroadcastMessage(
              event: 'issue_updated',
              payload: restored.toJson(),
            );
          } catch (_) {}
          try {
            await Supabase.instance.client
                .from('delivery_issues')
                .update({
                  'status': 'accepted',
                  'is_transaction_done': false,
                  'resolved_at': null,
                })
                .eq('id', restored.id);
          } catch (e) {
            debugPrint('Supabase restore swap claim error: $e');
          }
        }
        if (extractedIds.isEmpty) break;
      }
    }

    if (restoredGallons > 0) {
      notifyListeners();
    }
    return restoredGallons;
  }

  int getCustomerApprovedSwapGallons(String customerId, String customerName) {
    final normName = customerName.trim().toLowerCase();
    return _issues
        .where((i) =>
            ((customerId.isNotEmpty && i.customerId == customerId) ||
                (normName.isNotEmpty &&
                    i.customerName.trim().toLowerCase() == normName)) &&
            i.status == 'accepted' &&
            !i.isTransactionDone)
        .fold(0, (sum, i) => sum + i.affectedGallonsCount);
  }

  List<DeliveryIssueModel> getCustomerIssues(String customerId, String customerName) {
    return _issues
        .where((i) => i.customerId == customerId || i.customerName == customerName)
        .toList();
  }

  DeliveryIssueModel? getIssueByOrderId(String orderId) {
    try {
      return _issues.firstWhere(
        (i) => i.orderId == orderId || i.orderId == '#$orderId' || '#${i.orderId}' == orderId,
      );
    } catch (_) {
      return null;
    }
  }

  int getPendingCount() {
    return _issues.where((i) => i.isPending && !i.isDone).length;
  }

  int get pendingCount => getPendingCount();

  int get activeCount => _issues.where((i) => !i.isDone).length;

  List<DeliveryIssueModel> get activeIssues =>
      _issues.where((i) => !i.isDone).toList();

  List<DeliveryIssueModel> get completedIssues =>
      _issues.where((i) => i.isDone).toList();

  @override
  void dispose() {
    _streamSub?.cancel();
    _broadcastChannel?.unsubscribe();
    _postgresChannel?.unsubscribe();
    _pollingTimer?.cancel();
    super.dispose();
  }
}
