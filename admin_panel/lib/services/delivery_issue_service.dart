import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:web/web.dart' as web;
import '../core/constants/app_constants.dart';
import '../models/delivery_issue_model.dart';

class DeliveryIssueService extends ChangeNotifier {
  static final DeliveryIssueService instance = DeliveryIssueService._();
  DeliveryIssueService._();

  static const String _cacheKey = 'jjaass_delivery_issues_cache';
  final List<DeliveryIssueModel> _issues = [];
  List<DeliveryIssueModel> get issues => List.unmodifiable(_issues);

  RealtimeChannel? _broadcastChannel;
  RealtimeChannel? _postgresChannel;
  StreamSubscription? _streamSub;
  Timer? _pollingTimer;
  bool _initialized = false;
  bool _hasLoadedFromCacheOrServer = false;

  bool get isSupabaseConfigured =>
      AppConstants.supabaseUrl != 'YOUR_SUPABASE_PROJECT_URL' &&
      AppConstants.supabaseAnonKey != 'YOUR_SUPABASE_PROJECT_ANON_KEY';

  void init() {
    if (_initialized) return;
    _initialized = true;

    _loadFromCache();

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

  void _loadFromCache() {
    if (!kIsWeb) return;
    try {
      final cached = web.window.localStorage.getItem(_cacheKey);
      if (cached != null && cached.isNotEmpty) {
        final List<dynamic> list = jsonDecode(cached);
        _issues.clear();
        _issues.addAll(
          list.map((m) => DeliveryIssueModel.fromJson(m as Map<String, dynamic>)),
        );
        _hasLoadedFromCacheOrServer = true;
        notifyListeners();
      }
    } catch (e) {
      debugPrint('DeliveryIssue cache read error: $e');
    }
  }

  void _saveToCache() {
    if (!kIsWeb) return;
    try {
      final list = _issues.map((i) => i.toJson()).toList();
      web.window.localStorage.setItem(_cacheKey, jsonEncode(list));
    } catch (e) {
      debugPrint('DeliveryIssue cache write error: $e');
    }
  }

  void _seedInitialMockIssues() {
    if (_issues.isNotEmpty || _hasLoadedFromCacheOrServer) return;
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
                _hasLoadedFromCacheOrServer = true;
                _saveToCache();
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

  String? lastError;

  /// Lazy-loads the proof photo for a single issue (keeps list queries light).
  Future<String?> fetchIssuePhoto(String issueId) async {
    if (!isSupabaseConfigured || issueId.isEmpty) return null;
    try {
      final row = await Supabase.instance.client
          .from('delivery_issues')
          .select('photo_base64')
          .eq('id', issueId)
          .maybeSingle();
      return row?['photo_base64']?.toString();
    } catch (_) {
      return null;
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
          .select()
          .order('created_at', ascending: false)
          .limit(100);
      lastError = null;
      final fetched = res
          .map((m) => DeliveryIssueModel.fromJson(m as Map<String, dynamic>))
          .toList();

      _hasLoadedFromCacheOrServer = true;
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
        _saveToCache();
        notifyListeners();
      }
    } catch (e) {
      lastError = e.toString();
      // Retain local cached issues silently if offline or table pending
    }
  }

  void _listenToRealtimeStream() {
    if (!isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;

      // 1. Listen for live Postgres changes (realtime WebSockets)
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
                  _hasLoadedFromCacheOrServer = true;
                  _saveToCache();
                  notifyListeners();
                } else if (payload.eventType == PostgresChangeEvent.delete) {
                  final oldRecord = payload.oldRecord;
                  final id = oldRecord['id']?.toString();
                  if (id != null) {
                    _issues.removeWhere((i) => i.id == id);
                    _saveToCache();
                    notifyListeners();
                  }
                }
              } catch (e) {
                debugPrint('Delivery issues realtime postgres error: $e');
              }
            },
          )
          .subscribe();

      // 2. Continuous stream subscription backup
      _streamSub = client
          .from('delivery_issues')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .listen((data) {
            final fetched = data
                .map((m) => DeliveryIssueModel.fromJson(m))
                .toList();
            _hasLoadedFromCacheOrServer = true;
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
            _saveToCache();
            notifyListeners();
          }, onError: (err) {
            debugPrint('Delivery issues stream error: $err');
          });
    } catch (e) {
      debugPrint('Delivery issues stream init error: $e');
    }
  }

  Future<void> submitIssue({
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
    final cleanId = 'CLM-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final newIssue = DeliveryIssueModel(
      id: cleanId,
      orderId: orderId,
      customerId: customerId,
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
    _hasLoadedFromCacheOrServer = true;
    _saveToCache();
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
      }
    }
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
    _saveToCache();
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
        await client
            .from('delivery_issues')
            .upsert(updated.toJson());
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
    _saveToCache();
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
        await client
            .from('delivery_issues')
            .upsert(updated.toJson());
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
      isTransactionDone: true, // Once declined, the claim transaction is completed/done
    );

    _issues[idx] = updated;
    _saveToCache();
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
        await client
            .from('delivery_issues')
            .upsert(updated.toJson());
      } catch (e) {
        debugPrint('Supabase decline delivery issue error: $e');
      }
    }
  }

  void redeemSwap(String customerId, int gallonsCount) {
    int remainingToRedeem = gallonsCount;
    for (int i = 0; i < _issues.length; i++) {
      if ((_issues[i].customerId == customerId || _issues[i].customerName == customerId) &&
          _issues[i].status == 'accepted') {
        _issues[i] = _issues[i].copyWith(
          status: 'redeemed',
          isTransactionDone: true,
        );
        remainingToRedeem -= _issues[i].affectedGallonsCount;
        if (isSupabaseConfigured) {
          try {
            Supabase.instance.client
                .from('delivery_issues')
                .upsert(_issues[i].toJson())
                .catchError((_) {});
          } catch (_) {}
        }
        if (remainingToRedeem <= 0) break;
      }
    }
    _saveToCache();
    notifyListeners();
  }

  /// Restores redeemed swap claim(s) back to 'accepted' when a swap replacement order
  /// is cancelled by Admin or Customer so the Free Swap banner reappears in Order Water.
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
      _saveToCache();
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
    final normName = customerName.trim().toLowerCase();
    return _issues
        .where((i) =>
            (customerId.isNotEmpty && i.customerId == customerId) ||
            (normName.isNotEmpty &&
                i.customerName.trim().toLowerCase() == normName))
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

  Future<bool> clearAllIssues() async {
    _issues.clear();
    _hasLoadedFromCacheOrServer = true;
    _saveToCache();
    notifyListeners();
    bool success = true;
    if (isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client.from('delivery_issues').delete().neq('id', '');
      } catch (e) {
        debugPrint('Supabase clear all delivery issues error: $e');
        success = false;
      }
    }
    return success;
  }

  @override
  void dispose() {
    _streamSub?.cancel();
    _broadcastChannel?.unsubscribe();
    _postgresChannel?.unsubscribe();
    _pollingTimer?.cancel();
    super.dispose();
  }
}
