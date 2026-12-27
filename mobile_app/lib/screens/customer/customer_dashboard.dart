import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/constants/app_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/helpers.dart';
import '../../models/order_model.dart';
import '../../providers/auth_provider.dart';
import '../../providers/order_provider.dart';
import '../../services/api_service.dart';
import '../../services/payment_service.dart';
import '../../services/psgc_service.dart';
import '../../services/ai_support_service.dart';
import '../../services/customer_location_storage.dart';
import '../../services/reverse_geocoder_service.dart';
import '../../services/compliance_permit_service.dart';
import '../../widgets/water_widgets.dart';
import '../../widgets/google_map_widget.dart';
import '../../widgets/gcash_payment_modal.dart';
import '../../widgets/change_password_dialog.dart';
import '../../widgets/appearance_settings_card.dart';
import '../../services/profile_avatar_service.dart';
import '../../widgets/profile_avatar_widgets.dart';
import '../../widgets/draggable_chat_fab.dart';
import '../../widgets/location_picker_modal.dart';
import '../../services/chat_service.dart';
import '../../widgets/realtime_chat_modal.dart';
import '../../models/delivery_issue_model.dart';
import '../../models/notification_model.dart';
import '../../services/delivery_issue_service.dart';
import '../../services/notification_service.dart';
import '../../widgets/report_delivery_issue_modal.dart';
import '../../widgets/app_download_qr_card.dart';
import '../../widgets/live_rider_tracker_card.dart';
import '../../widgets/past_delivery_detail_sheet.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'customer_styles.dart';

class CustomerDashboard extends StatefulWidget {
  const CustomerDashboard({super.key});

  @override
  State<CustomerDashboard> createState() => _CustomerDashboardState();
}

class _CustomerDashboardState extends State<CustomerDashboard>
    with WidgetsBindingObserver {
  final ApiService _apiService = ApiService();
  final PaymentService _paymentService = PaymentService();
  bool _isLoading = true;
  bool _isVerifyingPendingGcash = false;
  DateTime? _lastBackPressed;
  int _selectedTab = 0;
  int _activeSidebarMenu = 0;
  int _selectedSettingsPage = 0;

  // Order Water Form States
  String _selectedWaterType = 'Purified Water';
  int _slimQuantity = 1;
  int _roundQuantity = 0;

  // Borrowing Container States
  bool _isBorrowingContainers = false;
  int _borrowedSlimQty = 0;
  int _borrowedRoundQty = 0;
  bool _isSelectProductMode = false;
  bool _applySwapCredit = false;

  int get _totalOrderQuantity => _slimQuantity + _roundQuantity;

  // Selected Add-ons & Accessories Map (itemId -> quantity)
  final Map<String, int> _selectedAddonQuantities = {};

  double _calculateAddonsTotal(OrderProvider orderProvider) {
    double total = 0.0;
    _selectedAddonQuantities.forEach((itemId, qty) {
      if (qty > 0) {
        final item = orderProvider.inventoryItems.firstWhere(
          (i) => i['id'] == itemId,
          orElse: () => <String, dynamic>{},
        );
        if (item.isNotEmpty) {
          total += ((item['price'] as num?)?.toDouble() ?? 0.0) * qty;
        }
      }
    });
    return total;
  }

  String get _jugSelectionSummary {
    if (_slimQuantity > 0 && _roundQuantity > 0) {
      return '$_slimQuantity Slim, $_roundQuantity Round';
    } else if (_slimQuantity > 0) {
      return '$_slimQuantity Slim';
    } else if (_roundQuantity > 0) {
      return '$_roundQuantity Round';
    }
    return '0 Jugs';
  }
  String? _selectedProvince = 'Albay';
  String? _selectedCityCode = '050501000';
  String? _selectedBarangayCode;
  List<PsgcPlace> _cities = List<PsgcPlace>.from(
    PsgcService.albayFirstDistrictMunicipalities,
  );
  List<PsgcPlace> _barangays = [];
  bool _loadingBarangays = false;
  final TextEditingController _deliveryNoteController = TextEditingController();
  final TextEditingController _orderAddressController = TextEditingController();
  LatLng? _pinnedLocation;
  String? _resolvedPlaceLabel;
  bool _isResolvingPinBarangay = false;
  bool _showManualAddressFields = false;
  String _selectedPaymentMethod = 'Cash on Delivery';

  // Support Chat States
  final List<Map<String, dynamic>> _chatMessages = [
    {
      'sender': 'AquaBot',
      'message':
          "Hello! I'm AquaBot, your JJAASS Water Market virtual assistant.\n\nTap any inquiry topic in the Quick Inquiry Guide above or type your question below for instant detailed assistance!",
    },
  ];
  final TextEditingController _chatInputController = TextEditingController();
  final ScrollController _chatScrollController = ScrollController();
  final ScrollController _faqScrollController = ScrollController();
  bool _isChatLoading = false;

  // Station Admin Direct Chat States (Decoupled direct communication)
  int _supportSubTab = 0; // 0 = AquaBot AI, 1 = Station Admin Direct
  final TextEditingController _adminChatInputController = TextEditingController();
  final ScrollController _adminChatScrollController = ScrollController();

  // Settings profile fields (persisted across rebuilds and sessions until changed again)
  static String _savedProfileName = '';
  static String _savedProfilePhone = '+63 912 345 6789';
  late TextEditingController _profileNameController;
  late TextEditingController _profilePhoneController;

  // Live Delivery Issue Resolution Notification Tracking (active session only)
  final Map<String, String> _knownIssueStatuses = {};
  final Set<String> _notifiedIssueEvents = {};
  bool _isRefundPopupShowing = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    ChatService.instance.init(
      userId: auth.currentUser?.id,
      role: 'customer',
    );
    NotificationService.instance.init(auth.currentUser?.id);
    NotificationService.instance.addListener(_onNotificationsChanged);
    DeliveryIssueService.instance.init();
    CompliancePermitService.instance.loadPermits();
    ProfileAvatarService.loadAvatar();
    final initialName = auth.currentUser?.name.isNotEmpty == true
        ? auth.currentUser!.name
        : (_savedProfileName.isNotEmpty ? _savedProfileName : 'Customer User');
    final initialPhone = _savedProfilePhone.isNotEmpty
        ? _savedProfilePhone
        : auth.currentPhone;
    _savedProfileName = initialName;
    _savedProfilePhone = initialPhone;

    _profileNameController = TextEditingController(text: initialName);
    _profilePhoneController = TextEditingController(text: initialPhone);

    // Seed existing issue statuses so offline-resolved claims do not popup on login
    for (final issue in DeliveryIssueService.instance.issues) {
      _knownIssueStatuses[issue.id] = issue.status.toLowerCase();
    }
    DeliveryIssueService.instance.addListener(_onDeliveryIssuesChanged);

    // Initialize selected water type dynamically from OrderProvider catalog
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);
      if (orderProvider.waterProducts.isNotEmpty) {
        setState(() {
          _selectedWaterType =
              orderProvider.waterProducts.first['name'] as String;
        });
      }
    });

    _loadDashboardData();
    _loadSavedCustomerLocation();
    _onCityChanged('050501000');
  }

  void _onDeliveryIssuesChanged() {
    if (!mounted) return;
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final userId = auth.currentUser?.id.trim() ?? '';
    final userName = auth.currentUser?.name.trim().toLowerCase() ?? '';

    for (final issue in DeliveryIssueService.instance.issues) {
      final matchesUser =
          (userId.isNotEmpty && issue.customerId.trim() == userId) ||
          (userName.isNotEmpty &&
              issue.customerName.trim().toLowerCase() == userName);
      if (!matchesUser) continue;

      final currentStatus = issue.status.toLowerCase();
      final prevStatus = _knownIssueStatuses[issue.id];
      _knownIssueStatuses[issue.id] = currentStatus;

      final isResolvedNow = currentStatus == 'accepted' ||
          currentStatus == 'approved' ||
          currentStatus == 'declined';
      if (!isResolvedNow) continue;

      final resolvedWhileLoggedIn = prevStatus == 'pending' ||
          (prevStatus == null &&
              issue.resolvedAt != null &&
              DateTime.now().difference(issue.resolvedAt!).inSeconds <= 90);

      if (resolvedWhileLoggedIn &&
          _notifiedIssueEvents.add('${issue.id}_$currentStatus')) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            _showIssueResolutionDialog(issue);
          }
        });
      }
    }
  }

  void _showIssueResolutionDialog(DeliveryIssueModel issue) {
    final isAccepted = issue.status.toLowerCase() == 'accepted' ||
        issue.status.toLowerCase() == 'approved';
    final accentColor =
        isAccepted ? const Color(0xFF10B981) : const Color(0xFFEF4444);
    final feedbackText = (issue.adminFeedback != null &&
            issue.adminFeedback!.trim().isNotEmpty)
        ? issue.adminFeedback!.trim()
        : (isAccepted
            ? 'Your defect/swap claim has been approved! You can now redeem ${issue.affectedGallonsCount} replacement gallon(s) on your next order.'
            : 'Your reported issue was declined by the Station Admin. Please reach out to Support if you have questions.');

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isAccepted
                    ? Icons.check_circle_rounded
                    : Icons.cancel_rounded,
                color: accentColor,
                size: 26,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAccepted
                        ? 'Issue Report Accepted!'
                        : 'Issue Report Declined',
                    style: TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.textOf(context),
                    ),
                  ),
                  Text(
                    '${issue.orderId} • ${issue.id}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: accentColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.subtleBgOf(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Issue: ${issue.issueType} (${issue.affectedGallonsCount} gallon(s))',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textOf(context),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Station Admin Message:',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    feedbackText,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: AppTheme.textOf(context),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(ctx).pop();
              setState(() {
                _selectedTab = 2;
                _activeSidebarMenu = 2;
              });
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: accentColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
            ),
            icon: const Icon(Icons.local_shipping_rounded, size: 16),
            label: const Text(
              'View Deliveries',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }

  void _onNotificationsChanged() {
    if (!mounted || _isRefundPopupShowing) return;
    final pendingRefundNotif =
        NotificationService.instance.nextUnreadRefundConfirmed;
    if (pendingRefundNotif == null) return;
    _isRefundPopupShowing = true;
    NotificationService.instance.markPopupShown(pendingRefundNotif.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        _isRefundPopupShowing = false;
        return;
      }
      _showRefundConfirmedPopup(pendingRefundNotif);
    });
  }

  Future<void> _showRefundConfirmedPopup(NotificationModel notif) async {
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return AlertDialog(
            backgroundColor: AppTheme.surfaceOf(ctx),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.successBgOf(ctx),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_rounded,
                    color: AppTheme.successTextOf(ctx),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'GCash Refund Confirmed',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.headingOf(ctx),
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (notif.orderId != null && notif.orderId!.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBgOf(ctx),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Order ${notif.orderId}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? const Color(0xFF7DD3FC)
                            : const Color(0xFF0369A1),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                Text(
                  notif.message,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: AppTheme.textOf(ctx),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.successBgOf(ctx),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppTheme.success.withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.verified_rounded,
                        size: 18,
                        color: AppTheme.successTextOf(ctx),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Open your GCash app to verify that the refunded balance has arrived.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.successTextOf(ctx),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  NotificationService.instance.markAsRead(notif.id);
                  Navigator.pop(ctx);
                  RealtimeChatModal.show(context);
                },
                icon: const Icon(Icons.support_agent_rounded, size: 16),
                label: const Text('Need Help? Chat Admin'),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  NotificationService.instance.markAsRead(notif.id);
                  Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF059669),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.check_circle_rounded, size: 16),
                label: const Text('Got It, Checked GCash'),
              ),
            ],
          );
        },
      );
    } finally {
      _isRefundPopupShowing = false;
    }
  }

  Widget _buildNotificationBellButton({required bool onDarkAppBar}) {
    return ListenableBuilder(
      listenable: NotificationService.instance,
      builder: (context, _) {
        final unread = NotificationService.instance.unreadCount;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            IconButton(
              tooltip: 'Notifications',
              onPressed: _showCustomerNotificationsDialog,
              icon: Icon(
                unread > 0
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: onDarkAppBar ? Colors.white : AppTheme.headingOf(context),
              ),
            ),
            if (unread > 0)
              Positioned(
                right: 6,
                top: 6,
                child: IgnorePointer(
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: const BoxDecoration(
                      color: Colors.redAccent,
                      shape: BoxShape.circle,
                    ),
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    child: Center(
                      child: Text(
                        unread > 9 ? '9+' : '$unread',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  void _showCustomerNotificationsDialog() {
    NotificationService.instance.refresh();
    showDialog<void>(
      context: context,
      builder: (ctx) {
        return ListenableBuilder(
          listenable: NotificationService.instance,
          builder: (dialogCtx, _) {
            final items = NotificationService.instance.notifications;
            final unread = NotificationService.instance.unreadCount;
            final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
            return AlertDialog(
              backgroundColor: AppTheme.surfaceOf(dialogCtx),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  Icon(
                    Icons.notifications_rounded,
                    color: AppTheme.primaryColor,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Notifications',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(dialogCtx),
                      ),
                    ),
                  ),
                  if (unread > 0)
                    TextButton(
                      onPressed: () =>
                          NotificationService.instance.markAllAsRead(),
                      child: const Text(
                        'Mark All Read',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              content: SizedBox(
                width: 420,
                height: 360,
                child: items.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.notifications_off_outlined,
                              size: 40,
                              color: AppTheme.mutedOf(dialogCtx),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No notifications yet.',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.mutedOf(dialogCtx),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: items.length,
                        separatorBuilder: (_, _) =>
                            Divider(height: 1, color: AppTheme.borderOf(dialogCtx)),
                        itemBuilder: (_, idx) {
                          final n = items[idx];
                          final isRefundConfirmed =
                              n.type == 'refund_confirmed';
                          final isRefundProcessing =
                              n.type == 'refund_processing';
                          final accentColor = isRefundConfirmed
                              ? const Color(0xFF059669)
                              : (isRefundProcessing
                                  ? const Color(0xFF2563EB)
                                  : AppTheme.primaryColor);
                          final timeLabel = Helpers.formatDateTime12h(n.createdAt);

                          return InkWell(
                            onTap: () {
                              NotificationService.instance.markAsRead(n.id);
                              if (isRefundConfirmed) {
                                Navigator.pop(dialogCtx);
                                _showRefundConfirmedPopup(n);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 10,
                              ),
                              color: n.isRead
                                  ? Colors.transparent
                                  : accentColor.withValues(
                                      alpha: isDark ? 0.14 : 0.06,
                                    ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    backgroundColor:
                                        accentColor.withValues(alpha: 0.14),
                                    child: Icon(
                                      isRefundConfirmed
                                          ? Icons.account_balance_wallet_rounded
                                          : (isRefundProcessing
                                              ? Icons.hourglass_top_rounded
                                              : Icons.notifications_rounded),
                                      size: 17,
                                      color: accentColor,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                n.title,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: n.isRead
                                                      ? FontWeight.w600
                                                      : FontWeight.w800,
                                                  color: AppTheme.headingOf(
                                                    dialogCtx,
                                                  ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              timeLabel,
                                              style: TextStyle(
                                                fontSize: 10,
                                                color:
                                                    AppTheme.mutedOf(dialogCtx),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          n.message,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            height: 1.35,
                                            color: AppTheme.textOf(dialogCtx),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Close'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ChatService.instance.refreshMessages();
      NotificationService.instance.refresh();
      _autoVerifyPendingGcashOrders();
    }
  }

  Future<void> _autoVerifyPendingGcashOrders() async {
    if (_isVerifyingPendingGcash || !mounted) return;
    _isVerifyingPendingGcash = true;
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);
      final userId = auth.currentUser?.id ?? '';
      final candidates = orderProvider
          .getCustomerOrders(userId)
          .where(
            (o) =>
                o.paymentStatus == 'Pending' &&
                o.paymentMethod == 'GCash' &&
                o.orderStatus != OrderStatus.cancelled &&
                (o.txnId.startsWith('ewc:') || o.txnId.startsWith('inv:')),
          )
          .toList();
      if (candidates.isEmpty) return;

      var anyPaid = false;
      for (final order in candidates) {
        final paid = await _paymentService.checkPaymentStatus(
          order.txnId,
          orderId: order.id,
        );
        if (paid) anyPaid = true;
      }
      if (anyPaid && mounted) {
        await orderProvider.fetchSupabaseOrders(silent: false);
      }
    } catch (e) {
      debugPrint('Auto-verify GCash error: $e');
    } finally {
      _isVerifyingPendingGcash = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    DeliveryIssueService.instance.removeListener(_onDeliveryIssuesChanged);
    NotificationService.instance.removeListener(_onNotificationsChanged);
    _orderAddressController.dispose();
    _deliveryNoteController.dispose();
    _chatInputController.dispose();
    _chatScrollController.dispose();
    _faqScrollController.dispose();
    _adminChatInputController.dispose();
    _adminChatScrollController.dispose();
    _profileNameController.dispose();
    _profilePhoneController.dispose();
    super.dispose();
  }

  String _normalizeBarangayKey(String input) {
    var s = input.toLowerCase().trim();
    // Strip trailing ", Bacacay" / ", Albay" if present
    s = s.split(',').first.trim();
    s = s.replaceAll(RegExp(r'^(brgy\.?|barangay)\s+'), '');
    s = s.replaceAll(RegExp(r'\s*\(.*?\)\s*'), ' ');
    s = s.replaceAll(RegExp(r'[^a-z0-9]'), '');
    return s;
  }

  String? _matchBarangayCodeFromLabel(String? label) {
    if (label == null || label.trim().isEmpty || _barangays.isEmpty) {
      return null;
    }
    final target = _normalizeBarangayKey(label);
    if (target.isEmpty) return null;

    // 1. Exact normalized match
    for (final b in _barangays) {
      if (_normalizeBarangayKey(b.name) == target) {
        return b.code;
      }
    }
    // 2. Partial/contains match for hyphenated or alternate names (e.g. "Vinisitahan-Basud")
    for (final b in _barangays) {
      final candidate = _normalizeBarangayKey(b.name);
      if (candidate.length >= 4 &&
          target.length >= 4 &&
          (candidate.contains(target) || target.contains(candidate))) {
        return b.code;
      }
    }
    return null;
  }

  bool _isGenericPinnedLabel(String? label) {
    final l = (label ?? '').trim().toLowerCase();
    return l.isEmpty ||
        l == 'pinned location' ||
        l == 'pinned gps delivery' ||
        l.startsWith('pinned gps delivery') ||
        l.startsWith('gps pin');
  }

  String _formatResolvedBarangayLabel({
    String? matchedCode,
    String? fallbackLabel,
  }) {
    if (matchedCode != null) {
      final brgyMatch = _barangays.where((b) => b.code == matchedCode);
      if (brgyMatch.isNotEmpty) {
        final cityMatch = _cities.where((c) => c.code == _selectedCityCode);
        final cityName =
            cityMatch.isNotEmpty ? cityMatch.first.name : 'Bacacay';
        final brgyName = brgyMatch.first.name;
        final formattedBrgy = RegExp(
          r'^(brgy\.?|barangay)\s+',
          caseSensitive: false,
        ).hasMatch(brgyName)
            ? brgyName
            : 'Brgy. $brgyName';
        return '$formattedBrgy, $cityName';
      }
    }
    if (fallbackLabel != null && !_isGenericPinnedLabel(fallbackLabel)) {
      return fallbackLabel.trim();
    }
    return '';
  }

  Future<void> _resolveAndFillBarangayForPin(
    LatLng coord, {
    String? landmark,
    bool saveToStorage = true,
  }) async {
    if (mounted) {
      setState(() => _isResolvingPinBarangay = true);
    }
    try {
      final rawPlace = await ReverseGeocoderService.resolvePlaceName(
        coord.latitude,
        coord.longitude,
      );
      if (!mounted) return;
      // Ignore if the pin moved while resolving
      if (_pinnedLocation == null ||
          (_pinnedLocation!.latitude - coord.latitude).abs() > 0.0001 ||
          (_pinnedLocation!.longitude - coord.longitude).abs() > 0.0001) {
        setState(() => _isResolvingPinBarangay = false);
        return;
      }

      final matchedCode = _matchBarangayCodeFromLabel(rawPlace);
      final formatted = _formatResolvedBarangayLabel(
        matchedCode: matchedCode,
        fallbackLabel: rawPlace,
      );

      setState(() {
        if (matchedCode != null) {
          _selectedBarangayCode = matchedCode;
        }
        if (formatted.isNotEmpty) {
          _resolvedPlaceLabel = formatted;
        }
        _isResolvingPinBarangay = false;
      });

      if (saveToStorage && formatted.isNotEmpty) {
        final auth = Provider.of<AuthProvider>(context, listen: false);
        await CustomerLocationStorage.savePinnedLocation(
          latitude: coord.latitude,
          longitude: coord.longitude,
          addressLabel: formatted,
          landmark: landmark ??
              (_deliveryNoteController.text.trim().isNotEmpty
                  ? _deliveryNoteController.text.trim()
                  : null),
          userId: auth.currentUser?.id,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isResolvingPinBarangay = false);
      }
    }
  }

  Future<void> _loadSavedCustomerLocation() async {
    try {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final saved = await CustomerLocationStorage.loadPinnedLocation(
        userId: auth.currentUser?.id,
      );
      if (saved != null && mounted) {
        final coord = LatLng(saved.latitude, saved.longitude);
        final savedLabel =
            !_isGenericPinnedLabel(saved.addressLabel)
                ? saved.addressLabel!.trim()
                : null;
        final matchedCode = _matchBarangayCodeFromLabel(savedLabel);
        setState(() {
          _pinnedLocation = coord;
          if (savedLabel != null) {
            _resolvedPlaceLabel = savedLabel;
          }
          if (matchedCode != null) {
            _selectedBarangayCode = matchedCode;
          }
          if (saved.landmark != null &&
              saved.landmark!.isNotEmpty &&
              _deliveryNoteController.text.trim().isEmpty) {
            _deliveryNoteController.text = saved.landmark!;
          }
        });
        if (savedLabel == null || matchedCode == null) {
          unawaited(
            _resolveAndFillBarangayForPin(
              coord,
              landmark: saved.landmark,
              saveToStorage: savedLabel == null,
            ),
          );
        }
      }
    } catch (_) {}
  }

  Future<void> _updatePinnedLocation(LatLng newCoord, {String? landmark}) async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final effectiveLandmark = landmark ??
        (_deliveryNoteController.text.trim().isNotEmpty
            ? _deliveryNoteController.text.trim()
            : null);
    setState(() {
      _pinnedLocation = newCoord;
      _resolvedPlaceLabel = null;
      _isResolvingPinBarangay = true;
    });
    await CustomerLocationStorage.savePinnedLocation(
      latitude: newCoord.latitude,
      longitude: newCoord.longitude,
      landmark: effectiveLandmark,
      userId: auth.currentUser?.id,
    );
    await _resolveAndFillBarangayForPin(
      newCoord,
      landmark: effectiveLandmark,
      saveToStorage: true,
    );
  }

  Future<void> _clearPinnedLocation() async {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    setState(() {
      _pinnedLocation = null;
      _resolvedPlaceLabel = null;
      _isResolvingPinBarangay = false;
    });
    await CustomerLocationStorage.clearPinnedLocation(
      userId: auth.currentUser?.id,
    );
  }

  Future<void> _loadDashboardData() async {
    setState(() {
      _isLoading = true;
    });

    try {
      final orderProvider = Provider.of<OrderProvider>(context, listen: false);
      await Future.wait([
        _apiService.getCustomerDashboardData(),
        orderProvider.fetchSupabaseInventory(silent: true),
        orderProvider.fetchSupabaseOrders(silent: true),
      ]);
      await _autoVerifyPendingGcashOrders();
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        Helpers.showSnackBar(
          context,
          'Failed to load statistics.',
          isError: true,
        );
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  InputDecoration _boxedInputDecoration({String? hint, String? label}) {
    OutlineInputBorder border(Color color, [double width = 1.2]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: AppTheme.mutedOf(context), fontSize: 13.5),
      labelText: label,
      labelStyle: TextStyle(
        color: AppTheme.headingOf(context),
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: AppTheme.subtleBgOf(context),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: border(const Color(0xFFCBD5E1)),
      enabledBorder: border(const Color(0xFFCBD5E1)),
      focusedBorder: border(AppTheme.navyColor, 2),
    );
  }

  Future<void> _onCityChanged(String? cityCode) async {
    if (cityCode == null) return;
    setState(() {
      _selectedCityCode = cityCode;
      _selectedBarangayCode = null;
      _barangays = [];
      _loadingBarangays = true;
    });
    try {
      final barangays = await PsgcService.getBarangays(cityCode);
      if (!mounted || _selectedCityCode != cityCode) return;
      setState(() {
        _barangays = barangays;
        _loadingBarangays = false;
        if (_selectedBarangayCode == null &&
            _resolvedPlaceLabel != null &&
            !_isGenericPinnedLabel(_resolvedPlaceLabel)) {
          _selectedBarangayCode =
              _matchBarangayCodeFromLabel(_resolvedPlaceLabel);
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingBarangays = false);
      Helpers.showSnackBar(
        context,
        'Could not load barangays. Check your internet connection.',
        isError: true,
      );
    }
  }

  String _composeAddress() {
    // Coordinates are stored strictly in orders.latitude / orders.longitude
    // so Admin views always display the clean Barangay / Place name.
    if (_selectedProvince != null &&
        _selectedCityCode != null &&
        _selectedBarangayCode != null) {
      final cityMatch = _cities.where((c) => c.code == _selectedCityCode);
      final cityName =
          cityMatch.isNotEmpty ? cityMatch.first.name : 'Bacacay';
      final brgyMatch = _barangays.where((b) => b.code == _selectedBarangayCode);
      final barangayName =
          brgyMatch.isNotEmpty ? brgyMatch.first.name : _selectedBarangayCode!;
      final houseOrLandmark = _orderAddressController.text.trim();
      final formattedBrgy = RegExp(
        r'^(brgy\.?|barangay)\s+',
        caseSensitive: false,
      ).hasMatch(barangayName)
          ? barangayName
          : 'Brgy. $barangayName';
      final brgyPart = '$formattedBrgy, $cityName, $_selectedProvince';
      if (houseOrLandmark.isNotEmpty) {
        return '$houseOrLandmark, $brgyPart';
      }
      return brgyPart;
    }

    // If customer used map pin and PSGC barangay wasn't matched yet
    if (_pinnedLocation != null) {
      final houseOrLandmark = _orderAddressController.text.trim().isNotEmpty
          ? _orderAddressController.text.trim()
          : _deliveryNoteController.text.trim();

      String detectedPlace = _formatResolvedBarangayLabel(
        matchedCode: _selectedBarangayCode,
        fallbackLabel: _resolvedPlaceLabel ??
            ReverseGeocoderService.getCached(
              _pinnedLocation!.latitude,
              _pinnedLocation!.longitude,
            ),
      );

      if (detectedPlace.isNotEmpty) {
        final fullPlace = houseOrLandmark.isNotEmpty
            ? '$houseOrLandmark, $detectedPlace'
            : detectedPlace;
        return fullPlace.toLowerCase().contains('albay')
            ? fullPlace
            : '$fullPlace, Albay';
      }

      if (houseOrLandmark.isNotEmpty) {
        return '$houseOrLandmark, Bacacay, Albay';
      }
      return 'Bacacay, Albay';
    }

    return 'Pending Delivery Pin';
  }

  void _resetOrderForm(OrderProvider orderProvider) {
    _isSelectProductMode = false;
    _selectedWaterType = 'Purified Water';
    _slimQuantity = 1;
    _roundQuantity = 0;
    _isBorrowingContainers = false;
    _borrowedSlimQty = 0;
    _borrowedRoundQty = 0;
    _selectedAddonQuantities.clear();
    _selectedProvince = 'Albay';
    _selectedCityCode = '050501000';
    _selectedBarangayCode = null;
    _cities = List<PsgcPlace>.from(
      PsgcService.albayFirstDistrictMunicipalities,
    );
    _loadingBarangays = false;
    if (_barangays.isEmpty) {
      _onCityChanged('050501000');
    }
    _orderAddressController.clear();
    _deliveryNoteController.clear();
    // Do NOT clear _pinnedLocation: customer's permanent pinned location is retained!
    _selectedPaymentMethod = 'Cash on Delivery';
  }

  void _submitWaterOrder() async {
    // If GPS pin is NOT set, require manual address fields
    if (_pinnedLocation == null) {
      if (_selectedProvince == null) {
        Helpers.showSnackBar(
          context,
          'Please pin your delivery location on the map or select a province.',
          isError: true,
        );
        return;
      }
      if (_selectedCityCode == null) {
        Helpers.showSnackBar(
          context,
          'Please select a city / municipality.',
          isError: true,
        );
        return;
      }
      if (_selectedBarangayCode == null) {
        Helpers.showSnackBar(context, 'Please select a barangay.', isError: true);
        return;
      }
      if (_orderAddressController.text.trim().isEmpty) {
        Helpers.showSnackBar(
          context,
          'Please enter your house no. / street or pin your location.',
          isError: true,
        );
        return;
      }
    }

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final user = auth.currentUser;

    final int availableSwap = _applySwapCredit
        ? DeliveryIssueService.instance
            .getCustomerApprovedSwapGallons(user?.id ?? '', user?.name ?? '')
        : 0;
    final totalStationItemsCount = _selectedAddonQuantities.values.fold<int>(0, (sum, count) => sum + count);
    if (_totalOrderQuantity < 1 && totalStationItemsCount < 1 && availableSwap < 1) {
      Helpers.showSnackBar(
        context,
        'Please select at least 1 container, product, or claim an approved free swap to order.',
        isError: true,
      );
      return;
    }

    double pricePerJug = 0.0;
    String waterTypeName = '';

    if (_totalOrderQuantity > 0) {
      if (orderProvider.waterProducts.isEmpty) {
        Helpers.showSnackBar(
          context,
          'No water products currently available for ordering.',
          isError: true,
        );
        return;
      }

      final match = orderProvider.waterProducts.firstWhere(
        (p) => p['name'] == _selectedWaterType,
        orElse: () => orderProvider.waterProducts.isNotEmpty
            ? orderProvider.waterProducts.first
            : <String, dynamic>{'name': 'Purified Water', 'price': 30.0},
      );

      if (_slimQuantity > 150 || _roundQuantity > 150) {
        Helpers.showSnackBar(
          context,
          'Maximum allowed order is 150 units per item type.',
          isError: true,
        );
        return;
      }

      pricePerJug = (match['price'] as num?)?.toDouble() ?? 30.0;
      waterTypeName = (match['name'] as String?) ?? 'Purified Water';

      final lowerWaterName = waterTypeName.toLowerCase();
      final isCompleteSetOrder = lowerWaterName.contains('complete set') ||
          lowerWaterName.contains('set a') ||
          lowerWaterName.contains('new container');
      if (isCompleteSetOrder) {
        final brandNewSlimIdx = orderProvider.inventoryItems.indexWhere(
          (i) => i['id'] == 'brand_new_slim',
        );
        final brandNewRoundIdx = orderProvider.inventoryItems.indexWhere(
          (i) => i['id'] == 'brand_new_round',
        );
        final brandNewSlimStock = brandNewSlimIdx != -1
            ? (orderProvider.inventoryItems[brandNewSlimIdx]['stock'] as num?)
                    ?.toInt() ??
                0
            : 0;
        final brandNewRoundStock = brandNewRoundIdx != -1
            ? (orderProvider.inventoryItems[brandNewRoundIdx]['stock'] as num?)
                    ?.toInt() ??
                0
            : 0;

        if (_slimQuantity > 0 && _slimQuantity > brandNewSlimStock) {
          Helpers.showSnackBar(
            context,
            'Only $brandNewSlimStock Brand New 5-Gallon Slim container${brandNewSlimStock == 1 ? '' : 's'} available for Complete Set.',
            isError: true,
          );
          return;
        }
        if (_roundQuantity > 0 && _roundQuantity > brandNewRoundStock) {
          Helpers.showSnackBar(
            context,
            'Only $brandNewRoundStock Brand New 5-Gallon Round container${brandNewRoundStock == 1 ? '' : 's'} available for Complete Set.',
            isError: true,
          );
          return;
        }

        // Also validate required Plastic Seals stock (Slim: Faucet + Big Cap + Small Cap; Round: Round Cap)
        int stockOfId(String id) {
          final idx = orderProvider.inventoryItems.indexWhere(
            (i) => i['id'] == id,
          );
          if (idx == -1) return 0;
          return (orderProvider.inventoryItems[idx]['stock'] as num?)?.toInt() ??
              0;
        }

        if (_slimQuantity > 0) {
          final requiredSeals = [
            ('seal_faucet', 'Faucet Seal (Slim)'),
            ('seal_big_cap', 'Big Cap Seal (Slim)'),
            ('seal_small_cap', 'Small Cap Seal (Slim)'),
          ];
          for (final entry in requiredSeals) {
            final available = stockOfId(entry.$1);
            if (_slimQuantity > available) {
              Helpers.showSnackBar(
                context,
                'Insufficient ${entry.$2} stock ($available left) for $_slimQuantity Slim Complete Set${_slimQuantity == 1 ? '' : 's'}.',
                isError: true,
              );
              return;
            }
          }
        }
        if (_roundQuantity > 0) {
          final available = stockOfId('seal_round_cap');
          if (_roundQuantity > available) {
            Helpers.showSnackBar(
              context,
              'Insufficient Round Jug Cap Seal stock ($available left) for $_roundQuantity Round Complete Set${_roundQuantity == 1 ? '' : 's'}.',
              isError: true,
            );
            return;
          }
        }
      }
    }

    final submittedPaymentMethod = _selectedPaymentMethod;

    final customerName = _savedProfileName.isNotEmpty
        ? _savedProfileName
        : (user?.name ?? 'Customer');
    final customerPhone = _savedProfilePhone.isNotEmpty
        ? _savedProfilePhone
        : '+63 912 345 6789';

    final jugDescription = _totalOrderQuantity > 0
        ? (_slimQuantity > 0 && _roundQuantity > 0
            ? '($_slimQuantity Slim, $_roundQuantity Round)'
            : (_slimQuantity > 0 ? '($_slimQuantity Slim)' : '($_roundQuantity Round)'))
        : '';

    final itemNames = <String>[];
    _selectedAddonQuantities.forEach((id, qty) {
      if (qty > 0) {
        final item = orderProvider.inventoryItems.firstWhere((i) => i['id'] == id, orElse: () => {});
        if (item.isNotEmpty) {
          itemNames.add('$qty x ${item['name']}');
        }
      }
    });

    String orderTitle;
    if (_totalOrderQuantity > 0 && itemNames.isNotEmpty) {
      orderTitle = '$waterTypeName $jugDescription + ${itemNames.join(', ')}';
    } else if (_totalOrderQuantity > 0) {
      orderTitle = '$waterTypeName $jugDescription';
    } else if (itemNames.isNotEmpty) {
      orderTitle = itemNames.join(', ');
    } else {
      orderTitle = '';
    }

    final addonsTotal = _calculateAddonsTotal(orderProvider);
    final double subtotal = (_totalOrderQuantity * pricePerJug) + addonsTotal;
    final bool isFreeSwapOnly =
        _totalOrderQuantity == 0 &&
        totalStationItemsCount == 0 &&
        (_applySwapCredit && availableSwap > 0);
    final String composedAddress = _composeAddress();
    final double mainlandFee = isFreeSwapOnly
        ? 0.0
        : AppConstants.mainlandDeliveryFee;
    final double islandFee = AppConstants.calculateIslandAreaFee(
      deliveryAddress: composedAddress,
      lat: _pinnedLocation?.latitude,
      lng: _pinnedLocation?.longitude,
      isFreeSwap: isFreeSwapOnly,
    );
    final double grandTotal = subtotal + mainlandFee + islandFee;

    int redeemedSwapCount = 0;
    String finalDeliveryNote = _deliveryNoteController.text.trim();
    if (mainlandFee > 0) {
      final feeTag = '[DELIVERY_FEE:${mainlandFee.toStringAsFixed(0)}]';
      finalDeliveryNote = finalDeliveryNote.isNotEmpty
          ? '$finalDeliveryNote • $feeTag'
          : feeTag;
    }
    if (islandFee > 0) {
      final feeTag = '[ISLAND_FEE:${islandFee.toStringAsFixed(0)}]';
      finalDeliveryNote = finalDeliveryNote.isNotEmpty
          ? '$finalDeliveryNote • $feeTag'
          : feeTag;
    }
    if (_applySwapCredit && availableSwap > 0) {
      redeemedSwapCount = availableSwap;
      final redeemedIds = DeliveryIssueService.instance.redeemSwap(
        user?.id ?? '',
        redeemedSwapCount,
        customerName: user?.name ?? '',
      );
      final claimTag = redeemedIds.isNotEmpty
          ? ' #${redeemedIds.join(', #')}'
          : '';
      final swapTag =
          '[SWAP CLAIM$claimTag: $redeemedSwapCount Gallons Free Replacement]';
      final swapLabel =
          '$redeemedSwapCount Free Swap Refill${redeemedSwapCount > 1 ? 's' : ''} (₱0)';
      if (orderTitle.isEmpty) {
        orderTitle = 'Free Swap Replacement ($redeemedSwapCount Gallon${redeemedSwapCount > 1 ? 's' : ''})';
      } else {
        orderTitle = '$orderTitle + $swapLabel';
      }
      finalDeliveryNote = finalDeliveryNote.isNotEmpty
          ? '$finalDeliveryNote • $swapTag'
          : swapTag;
      _applySwapCredit = false;
    }

    final effectiveBorrowedSlim = _isBorrowingContainers
        ? (_borrowedSlimQty > 0 ? _borrowedSlimQty : _slimQuantity)
        : 0;
    final effectiveBorrowedRound = _isBorrowingContainers
        ? (_borrowedRoundQty > 0 ? _borrowedRoundQty : _roundQuantity)
        : 0;

    final newOrder = await orderProvider.placeOrder(
      customerId: user?.id ?? '',
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: _composeAddress(),
      waterType: orderTitle,
      quantity: _totalOrderQuantity > 0
          ? _totalOrderQuantity
          : (totalStationItemsCount > 0
              ? totalStationItemsCount
              : redeemedSwapCount),
      pricePerUnit: _totalOrderQuantity > 0
          ? pricePerJug
          : (totalStationItemsCount > 0
              ? (grandTotal / totalStationItemsCount)
              : 0.0),
      customTotalAmount: grandTotal,
      addonItems: Map.from(_selectedAddonQuantities),
      paymentMethod: submittedPaymentMethod,
      deliveryNote: finalDeliveryNote,
      latitude: _pinnedLocation?.latitude,
      longitude: _pinnedLocation?.longitude,
      isBorrowingContainers: _isBorrowingContainers,
      borrowedSlimQty: effectiveBorrowedSlim,
      borrowedRoundQty: effectiveBorrowedRound,
    );

    if (mounted) {
      Helpers.showSnackBar(
        context,
        'Order ${newOrder.id} placed successfully!',
      );
      setState(() {
        _resetOrderForm(orderProvider);
        _selectedTab = 2; // Route directly to My Deliveries
        _activeSidebarMenu = 2;
      });

      if (submittedPaymentMethod == 'GCash') {
        _showGcashPaymentDialog(
          newOrder,
          Theme.of(context).brightness == Brightness.dark,
        );
      }
    }
  }

  void _showGcashPaymentDialog(OrderModel order, bool isDark) {
    GCashPaymentModal.show(
      context,
      order: order,
      paymentService: _paymentService,
      isDark: isDark,
      role: 'customer',
      onPaymentSuccess: () {
        if (mounted) {
          setState(() {
            _selectedTab = 1; // Return to Order Water page
            _activeSidebarMenu = 1;
          });
        }
      },
    );
  }

  Future<void> _showCancelOrderDialog(OrderModel order) async {
    final reasons = <String>[
      'Pinned wrong location on map',
      'Entered wrong delivery address',
      'Want to change water/jug type or quantity',
      'Changed my mind',
    ];
    String selectedReason = reasons.first;

    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              backgroundColor: AppTheme.surfaceOf(context),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: const Icon(
                      Icons.cancel_outlined,
                      color: Color(0xFFDC2626),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Cancel Order ${order.id}?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.subtleBgOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            order.itemsSummary,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: AppTheme.headingOf(context),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            order.displayAddress,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Select a reason for cancelling:',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...reasons.map((reason) {
                      final isSelected = selectedReason == reason;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: InkWell(
                          onTap: () {
                            setDialogState(() {
                              selectedReason = reason;
                            });
                          },
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? const Color(0xFFFEF2F2)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(AppRadius.md),
                              border: Border.all(
                                color: isSelected
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFFCBD5E1),
                                width: isSelected ? 1.6 : 1.0,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  isSelected
                                      ? Icons.radio_button_checked_rounded
                                      : Icons.radio_button_off_rounded,
                                  size: 18,
                                  color: isSelected
                                      ? const Color(0xFFDC2626)
                                      : const Color(0xFF94A3B8),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    reason,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: isSelected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: AppTheme.textOf(context),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(null),
                  child: Text(
                    'Keep Order',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppTheme.mutedOf(context),
                    ),
                  ),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(dialogContext).pop('reorder'),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.primaryColor),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: const Text(
                    'Cancel & Re-Order',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(dialogContext).pop('cancel'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                  ),
                  child: const Text(
                    'Cancel Order',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 12.5,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (action == null || !mounted) return;

    final bool wasPaid = order.paymentStatus == 'Paid';
    final bool wasSwapOrder =
        (order.deliveryNote ?? '').contains('[SWAP CLAIM') ||
            (order.deliveryNote ?? '').contains('[SWAP_REPLACEMENT:') ||
            order.waterType.toLowerCase().contains('free swap') ||
            order.waterType.toLowerCase().contains('swap replacement');
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final success = await orderProvider.cancelCustomerOrder(
      orderId: order.id,
      reason: selectedReason,
    );

    if (!mounted) return;
    if (success) {
      if (wasPaid) {
        await _triggerCustomerXenditAutoRefund(order, orderProvider);
      } else {
        Helpers.showSnackBar(
          context,
          wasSwapOrder
              ? 'Order ${order.id} cancelled. Your free swap gallon credit has been restored in Order Water!'
              : 'Order ${order.id} has been cancelled ($selectedReason).',
        );
      }
      if (!mounted) return;
      if (action == 'reorder') {
        setState(() {
          _selectedTab = 1; // Switch directly to Order Water tab
          _activeSidebarMenu = 1;
        });
      }
    } else {
      Helpers.showSnackBar(
        context,
        'Could not cancel order ${order.id}. It may already be completed or cancelled.',
        isError: true,
      );
    }
  }

  Future<void> _triggerCustomerXenditAutoRefund(
    OrderModel order,
    OrderProvider orderProvider,
  ) async {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => Center(
        child: Card(
          color: AppTheme.surfaceOf(context),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                const SizedBox(width: 14),
                Text(
                  'Processing Xendit GCash refund...',
                  style: TextStyle(
                    color: AppTheme.headingOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    final result = await PaymentService.requestXenditRefund(order.id);
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await orderProvider.fetchSupabaseOrders(silent: false);
    if (!mounted) return;

    if (result.refunded) {
      Helpers.showSnackBar(
        context,
        'Refunded ₱${order.totalAmount.toStringAsFixed(2)} automatically via Xendit for ${order.id}!',
      );
    } else if (result.processing) {
      Helpers.showSnackBar(
        context,
        'Xendit accepted your refund for ${order.id} (Processing). It will settle to your GCash shortly.',
      );
    } else {
      Helpers.showSnackBar(
        context,
        'Order ${order.id} cancelled. Refund request queued for Admin review.',
      );
    }
  }

  Future<void> _verifyPendingGcash(OrderModel order) async {
    Helpers.showSnackBar(context, 'Checking GCash payment status...');
    final paid = await _paymentService.checkPaymentStatus(
      order.txnId,
      orderId: order.id,
    );
    if (!mounted) return;
    if (paid) {
      await Provider.of<OrderProvider>(context, listen: false)
          .fetchSupabaseOrders(silent: false);
      if (!mounted) return;
      Helpers.showSnackBar(
        context,
        'GCash payment confirmed for ${order.id}!',
      );
    } else {
      Helpers.showSnackBar(
        context,
        'Payment not confirmed on Xendit yet. Complete payment in GCash and try again.',
        isError: true,
      );
    }
  }

  Future<void> _showRequestRefundDialog(OrderModel order) async {
    final noteController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceOf(context),
        title: Text(
          'Request Money Refund',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppTheme.headingOf(context),
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Order ${order.id} (₱${order.totalAmount.toStringAsFixed(2)}) was paid via ${order.paymentMethod}. We will automatically process your refund via Xendit (or forward to Admin if manual review is needed).',
              style: TextStyle(fontSize: 13, color: AppTheme.textOf(context)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLines: 2,
              style: TextStyle(color: AppTheme.textOf(context)),
              decoration: const InputDecoration(
                labelText: 'GCash number / note (optional)',
                hintText: 'e.g. 09XX XXX XXXX or reason',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
            ),
            child: const Text('Request Auto-Refund'),
          ),
        ],
      ),
    );
    final noteText = noteController.text.trim();
    noteController.dispose();

    if (confirmed != true || !mounted) return;
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final ok = await orderProvider.requestCustomerRefund(
      orderId: order.id,
      reason: noteText.isEmpty ? null : noteText,
    );
    if (!mounted) return;
    if (ok) {
      await _triggerCustomerXenditAutoRefund(order, orderProvider);
    } else {
      Helpers.showSnackBar(
        context,
        'Could not submit refund request. Please try again or contact Live Chat.',
        isError: true,
      );
    }
  }

  void _sendSupportMessage(String text) async {
    if (text.trim().isEmpty) return;
    if (_isChatLoading) return; // Prevent multiple requests at once
    final userQuery = text.trim();

    setState(() {
      _chatMessages.add({'sender': 'Customer', 'message': userQuery});
      _chatInputController.clear();
      _isChatLoading = true;
      _chatMessages.add({'sender': 'AquaBot', 'message': 'Thinking...'});
    });

    _scrollToBottom();

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final orderProvider = Provider.of<OrderProvider>(context, listen: false);
    final user = auth.currentUser;

    try {
      final res = await AiSupportService.getChatResponseWithEscalation(
        query: userQuery,
        isDriver: false,
        isAdmin: false,
        userId: user?.id ?? '',
        userName: user?.name ?? 'Customer',
        orderProvider: orderProvider,
      );

      if (res.shouldEscalateToAdmin) {
        final custId = user?.id ?? 'customer';
        final custName = user?.name ?? 'Customer';
        await ChatService.instance.sendMessage(
          conversationId: 'support_$custId',
          senderId: custId,
          senderName: custName,
          senderRole: 'customer',
          receiverId: 'admin',
          receiverName: 'Station Admin',
          receiverRole: 'admin',
          text: '[Forwarded from AquaBot] $userQuery',
        );
      }

      if (mounted) {
        setState(() {
          if (_chatMessages.isNotEmpty &&
              _chatMessages.last['message'] == 'Thinking...') {
            _chatMessages.removeLast();
          }
          _chatMessages.add({'sender': 'AquaBot', 'message': res.text});
          _isChatLoading = false;
        });
        _scrollToBottom();
      }
    } catch (e) {
      final custId = user?.id ?? 'customer';
      final custName = user?.name ?? 'Customer';
      await ChatService.instance.sendMessage(
        conversationId: 'support_$custId',
        senderId: custId,
        senderName: custName,
        senderRole: 'customer',
        receiverId: 'admin',
        receiverName: 'Station Admin',
        receiverRole: 'admin',
        text: '[Forwarded from AquaBot] $userQuery',
      );
      if (mounted) {
        setState(() {
          if (_chatMessages.isNotEmpty &&
              _chatMessages.last['message'] == 'Thinking...') {
            _chatMessages.removeLast();
          }
          _chatMessages.add({
            'sender': 'AquaBot',
            'message':
                'Your inquiry could not be processed automatically and has been forwarded directly to the Station Admin.',
          });
          _isChatLoading = false;
        });
        _scrollToBottom();
      }
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chatScrollController.hasClients) {
        _chatScrollController.animateTo(
          _chatScrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _sendAdminChatMessage(String text) async {
    if (text.trim().isEmpty) return;
    final msg = text.trim();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final custId = user?.id ?? 'customer';
    final custName = user?.name ?? 'Customer';

    _adminChatInputController.clear();

    await ChatService.instance.sendMessage(
      conversationId: 'support_$custId',
      senderId: custId,
      senderName: custName,
      senderRole: 'customer',
      receiverId: 'admin',
      receiverName: 'Station Admin',
      receiverRole: 'admin',
      text: msg,
    );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_adminChatScrollController.hasClients) {
        _adminChatScrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _handleLogout() async {
    ChatService.instance.resetSession();
    NotificationService.instance.resetSession();
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    await authProvider.logout();
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(AppRoutes.login);
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isWide = media.size.width >= 1100;
    final isDark = AppTheme.isDark(context);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_selectedTab != 0) {
          setState(() {
            _selectedTab = 0;
            _activeSidebarMenu = 0;
          });
          return;
        }
        final now = DateTime.now();
        if (_lastBackPressed == null ||
            now.difference(_lastBackPressed!) > const Duration(seconds: 2)) {
          _lastBackPressed = now;
          Helpers.showSnackBar(context, 'Press back again to exit');
          return;
        }
        SystemNavigator.pop();
      },
      child: Scaffold(
      backgroundColor: AppTheme.bgOf(context),
      drawer: (!isWide)
          ? Drawer(
              backgroundColor: AppTheme.surfaceOf(context),
              child: _buildSidebar(isDark, isDrawer: true),
            )
          : null,
      appBar: isWide
          ? null
          : AppBar(
              backgroundColor: AppTheme.navyColor,
              foregroundColor: Colors.white,
              elevation: 2,
              titleSpacing: 8,
              title: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _getTabTitle(),
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const Text(
                          'JJAASS Water Market',
                          style: TextStyle(
                            color: Color(0xFFBFDBFE),
                            fontWeight: FontWeight.w600,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                _buildNotificationBellButton(onDarkAppBar: true),
                Padding(
                  padding: const EdgeInsets.only(right: 12.0),
                  child: Consumer<AuthProvider>(
                    builder: (context, auth, _) {
                      final initial = (auth.currentUser?.name ?? 'C')
                          .substring(0, 1)
                          .toUpperCase();
                      return Center(
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.75),
                              width: 1.5,
                            ),
                          ),
                          child: ProfileAvatarView(
                            fallbackInitial: initial,
                            radius: 17,
                            onTap: () {
                              setState(() {
                                _profileNameController.text = _savedProfileName;
                                _profilePhoneController.text =
                                    _savedProfilePhone;
                                _selectedTab = 5;
                                _activeSidebarMenu = 5;
                              });
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
      body: DraggableChatFab(
        role: 'customer',
        tooltip: 'Live Chat (Station & Driver)',
        child: Row(
          children: [
          if (isWide) _buildSidebar(isDark),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: AppTheme.navyColor),
                  )
                : Column(
                    children: [
                      if (isWide) _buildDesktopHeader(isDark),
                      Expanded(
                        child: RefreshIndicator(
                          color: AppTheme.navyColor,
                          onRefresh: _loadDashboardData,
                          child: _buildSelectedTabContent(
                            isDark,
                            media.size.width,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
        ),
      ),
    ),
    );
  }

  Widget _buildDesktopHeader(bool isDark) {
    final auth = Provider.of<AuthProvider>(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 14.0),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        border: Border(
          bottom: BorderSide(color: Color(0xFFCBD5E1), width: 1.0),
        ),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _getTabTitle(),
                style: TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.w900,
                  color: AppTheme.headingOf(context),
                ),
              ),
              Row(
                children: [
                  Text(
                    'Welcome back, ',
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.mutedOf(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  Text(
                    '${auth.currentUser?.name ?? "Customer"}!',
                    style: const TextStyle(
                      fontSize: 13,
                      color: AppTheme.primaryColor,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const Spacer(),
          Container(
            width: 300,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.bgOf(context),
              borderRadius: BorderRadius.circular(AppRadius.md),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: TextField(
              textAlignVertical: TextAlignVertical.center,
              style: TextStyle(
                color: AppTheme.headingOf(context),
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: 'Search orders, services...',
                hintStyle: TextStyle(
                  color: AppTheme.mutedOf(context),
                  fontSize: 13,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppTheme.primaryColor,
                  size: 19,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              ),
            ),
          ),
          const SizedBox(width: 20),
          _buildNotificationBellButton(onDarkAppBar: false),
          ListenableBuilder(
            listenable: ChatService.instance,
            builder: (context, _) {
              final userId = auth.currentUser?.id ?? '';
              final unread = ChatService.instance.getUnreadCount(userId, 'customer');
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'Live Chat Support & Driver',
                    onPressed: () => RealtimeChatModal.show(context),
                    icon: Icon(
                      Icons.chat_bubble_outline_rounded,
                      color: AppTheme.headingOf(context),
                    ),
                  ),
                  if (unread > 0)
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(
                          color: Colors.redAccent,
                          shape: BoxShape.circle,
                        ),
                        constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                        child: Center(
                          child: Text(
                            '$unread',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(width: 12),
          InkWell(
            onTap: () {
              setState(() {
                _profileNameController.text = _savedProfileName;
                _profilePhoneController.text = _savedProfilePhone;
                _selectedTab = 5;
                _activeSidebarMenu = 5;
              });
            },
            borderRadius: BorderRadius.circular(20),
            child: ProfileAvatarView(
              fallbackInitial:
                  (auth.currentUser?.name ?? 'C').substring(0, 1).toUpperCase(),
              radius: 19,
            ),
          ),
        ],
      ),
    );
  }

  String _getTabTitle() {
    switch (_selectedTab) {
      case 0:
        return 'Customer Portal Dashboard';
      case 1:
        return 'Order Fresh Water Delivery';
      case 2:
        return 'My Deliveries Status';
      case 3:
        return 'Payment Transactions History';
      case 4:
        return 'AquaBot Support Desk';
      case 5:
        return 'Profile Settings';
      default:
        return 'Customer Dashboard';
    }
  }

  Widget _buildSidebar(bool isDark, {bool isDrawer = false}) {
    final menuItems = [
      {'title': 'Dashboard', 'icon': Icons.home_rounded},
      {'title': 'Order Water', 'icon': Icons.local_drink_rounded},
      {'title': 'My Deliveries', 'icon': Icons.local_shipping_rounded},
      {'title': 'Payment History', 'icon': Icons.payment_rounded},
      {'title': 'AI Chat Support', 'icon': Icons.chat_rounded},
      {'title': 'Settings', 'icon': Icons.settings_rounded},
    ];

    return Container(
      width: 260,
      height: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        border: Border(
          right: BorderSide(
            color: isDark ? AppTheme.darkBorder : AppTheme.borderColor,
            width: 1,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.only(
              left: 20,
              top: 24,
              right: 20,
              bottom: 18,
            ),
            decoration: BoxDecoration(
              color: isDark
                  ? AppTheme.darkSurfaceElevated
                  : const Color(0xFFF8FAFC),
              border: Border(
                bottom: BorderSide(
                  color: isDark ? AppTheme.darkBorder : AppTheme.borderSubtle,
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: AppTheme.secondaryColor.withValues(alpha: 0.4),
                      width: 1.5,
                    ),
                  ),
                  child: const WaterDropletLogo(size: 40),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'JJAASS',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppTheme.headingOf(context),
                        letterSpacing: 1.4,
                      ),
                    ),
                    Text(
                      'WATER MARKET',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primaryColor,
                        letterSpacing: 1.6,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView.builder(
              itemCount: menuItems.length,
              itemBuilder: (context, index) {
                final item = menuItems[index];
                final bool isSelected = _activeSidebarMenu == index;
                return _SidebarItemTile(
                  icon: item['icon'] as IconData,
                  title: item['title'] as String,
                  isSelected: isSelected,
                  onTap: () {
                    setState(() {
                      if (index == 5) {
                        _profileNameController.text = _savedProfileName;
                        _profilePhoneController.text = _savedProfilePhone;
                      }
                      _activeSidebarMenu = index;
                      _selectedTab = index;
                    });
                    if (isDrawer) {
                      Navigator.of(context).pop();
                    }
                  },
                );
              },
            ),
          ),
          _SidebarItemTile(
            icon: Icons.logout_rounded,
            title: 'Log Out',
            isSelected: false,
            textColor: const Color(0xFFDC2626),
            onTap: _handleLogout,
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  Widget _buildSelectedTabContent(bool isDark, double width) {
    switch (_selectedTab) {
      case 0:
        return _buildOverviewTab(isDark, width);
      case 1:
        return _buildOrderWaterTab(isDark);
      case 2:
        return _buildDeliveriesTab(isDark);
      case 3:
        return _buildPaymentHistoryTab(isDark);
      case 4:
        return _buildAiSupportTab(isDark);
      case 5:
        return _buildSettingsTab(isDark);
      default:
        return _buildOverviewTab(isDark, width);
    }
  }

  // TAB 0: DASHBOARD / OVERVIEW
  Widget _buildOverviewTab(bool isDark, double width) {
    final isDesktop = width >= 1100;
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);
    final user = auth.currentUser;
    final customerId = user?.id ?? '';

    final myOrders = orderProvider.getCustomerOrders(customerId);
    final activeOrdersCount = myOrders
        .where(
          (o) =>
              o.orderStatus != OrderStatus.completed &&
              o.orderStatus != OrderStatus.cancelled,
        )
        .length;

    final pendingGcashOrders = myOrders
        .where(
          (o) =>
              o.paymentStatus == 'Pending' &&
              o.paymentMethod == 'GCash' &&
              o.orderStatus != OrderStatus.cancelled,
        )
        .toList();

    final isSmall = MediaQuery.of(context).size.width < 600;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isSmall ? 12.0 : 20.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (pendingGcashOrders.isNotEmpty) ...[
            InkWell(
              onTap: () =>
                  _showGcashPaymentDialog(pendingGcashOrders.first, isDark),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                decoration: CustomerDecorations.gcashBanner,
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.account_balance_wallet_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Unpaid Order ${pendingGcashOrders.first.id}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          Text(
                            'Total: ₱${pendingGcashOrders.first.totalAmount.toStringAsFixed(2)} • Tap to open GCash checkout',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.bolt_rounded,
                            size: 14,
                            color: Color(0xFF007DFE),
                          ),
                          SizedBox(width: 2),
                          Text(
                            'Pay Now',
                            style: TextStyle(
                              color: Color(0xFF007DFE),
                              fontWeight: FontWeight.w900,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          Wrap(
            spacing: 16,
            runSpacing: 16,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: _buildStatCard(
                  'Active Orders',
                  '$activeOrdersCount',
                  'Current deliveries',
                  Icons.local_drink_rounded,
                  isDark ? const Color(0xFF38BDF8) : AppTheme.primaryColor,
                  isDark,
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: _buildBorrowedGallonsStatusCard(
                  orderProvider,
                  customerId,
                  user?.name ?? _savedProfileName,
                  isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 5,
                  child: Column(children: [_buildTransactionsCard(isDark)]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  flex: 3,
                  child: Column(
                    children: [
                      _buildQuickActionsCard(isDark),
                      const SizedBox(height: 16),
                      _buildMiniAiSupportCard(isDark),
                      const SizedBox(height: 16),
                      _buildStationComplianceCard(isDark),
                    ],
                  ),
                ),
              ],
            )
          else
            Column(
              children: [
                _buildTransactionsCard(isDark),
                const SizedBox(height: 16),
                _buildQuickActionsCard(isDark),
                const SizedBox(height: 16),
                _buildMiniAiSupportCard(isDark),
                const SizedBox(height: 16),
                _buildStationComplianceCard(isDark),
              ],
            ),
          const SizedBox(height: 18),
          AppDownloadQrCard(isDark: isDark),
        ],
      ),
    );
  }

  Widget _buildStatCard(
    String title,
    String value,
    String subtitle,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return CustomerStatCard(
      title: title,
      value: value,
      subtitle: subtitle,
      icon: icon,
      color: color,
      isDark: isDark,
    );
  }

  Widget _buildBorrowedGallonsStatusCard(
    OrderProvider orderProvider,
    String customerId,
    String customerName,
    bool isDark,
  ) {
    final myBorrows = orderProvider.customerBorrows.where((b) {
      final bId = (b['customerId'] ?? '').toString().trim();
      final bName = (b['customerName'] ?? '').toString().trim().toLowerCase();
      return (customerId.isNotEmpty && bId == customerId) ||
          (customerName.isNotEmpty && bName == customerName.trim().toLowerCase());
    }).toList();

    int remainingSlim = 0;
    int remainingRound = 0;
    int returnedTotal = 0;

    for (final b in myBorrows) {
      final qty = (b['quantity'] as num?)?.toInt() ?? 0;
      final isReturned = b['isReturned'] == true;
      final gType = (b['gallonType'] ?? '').toString();
      if (isReturned) {
        returnedTotal += qty;
      } else if (gType.toLowerCase().contains('round')) {
        remainingRound += qty;
      } else {
        remainingSlim += qty;
      }
    }

    final int remainingTotal = remainingSlim + remainingRound;
    final bool hasHistory = myBorrows.isNotEmpty;
    final Color statusColor = remainingTotal > 0
        ? const Color(0xFF0284C7)
        : const Color(0xFF10B981);

    String statusSubtitle;
    if (remainingTotal > 0) {
      final parts = <String>[];
      if (remainingSlim > 0) parts.add('$remainingSlim Slim');
      if (remainingRound > 0) parts.add('$remainingRound Round');
      statusSubtitle = '${parts.join(' • ')} remaining on loan (Admin/Driver records return)';
    } else if (hasHistory && returnedTotal > 0) {
      statusSubtitle = 'All $returnedTotal borrowed gallon(s) returned';
    } else {
      statusSubtitle = 'No borrowed gallons currently on loan';
    }

    return Container(
      padding: const EdgeInsets.all(18.0),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: statusColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              remainingTotal > 0
                  ? Icons.inventory_2_rounded
                  : Icons.verified_rounded,
              color: statusColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Borrowed Gallons',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.mutedOf(context),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        remainingTotal > 0 ? '$remainingTotal Remaining' : 'All Returned',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  remainingTotal > 0 ? '$remainingTotal Gallon(s) on You' : '0 Remaining',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusSubtitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionsCard(bool isDark) {
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);
    final user = auth.currentUser;
    final myOrders = orderProvider.getCustomerOrders(user?.id ?? '');

    return Container(
      padding: const EdgeInsets.all(20.0),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Recent Transactions',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _selectedTab = 3),
                child: Text(
                  'View All',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : AppTheme.primaryColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          myOrders.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Center(
                    child: Text(
                      'No transactions yet.',
                      style: TextStyle(
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : Colors.grey.shade600,
                      ),
                    ),
                  ),
                )
              : ListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: min(myOrders.length, 4),
                  itemBuilder: (context, index) {
                    final tx = myOrders[index];
                    final isCancelled = tx.orderStatus == OrderStatus.cancelled;
                    // Customer can only cancel while Pending; once Confirmed by Admin, only Admin can cancel.
                    final canCancel = tx.orderStatus == OrderStatus.pending;
                    final isCompleted =
                        tx.orderStatus == OrderStatus.completed ||
                        tx.paymentStatus == 'Paid';
                    final color = isCancelled
                        ? const Color(0xFFDC2626)
                        : isCompleted
                        ? (isDark
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF0284C7))
                        : (isDark
                              ? const Color(0xFFFBBF24)
                              : const Color(0xFFD97706));

                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6.0),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => PastDeliveryDetailSheet.show(
                          context,
                          order: tx,
                          isDriver: false,
                          onOrderAgain: () => setState(() {
                            _selectedTab = 1;
                            _activeSidebarMenu = 1;
                          }),
                        ),
                        child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: color.withValues(
                                  alpha: isDark ? 0.2 : 0.08,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                isCancelled
                                    ? Icons.cancel_rounded
                                    : Icons.payment_rounded,
                                color: color,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    tx.txnId.isNotEmpty
                                        ? tx.txnId
                                        : (tx.id.startsWith('#') ? tx.id : 'Order #${tx.id}'),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF1E293B),
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${tx.id.startsWith('#') ? tx.id : 'Order #${tx.id}'} • ${Helpers.formatDateTime12h(tx.createdAt)}',
                                    style: TextStyle(
                                      color: isDark
                                          ? const Color(0xFF94A3B8)
                                          : const Color(0xFF475569),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  tx.formattedTotal,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: isDark
                                        ? const Color(0xFF38BDF8)
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(
                                      alpha: isDark ? 0.22 : 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                    border: Border.all(
                                      color: color.withValues(
                                        alpha: isDark ? 0.45 : 0.2,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    isCancelled
                                        ? 'Cancelled'
                                        : tx.paymentStatus,
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                if (canCancel) ...[
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () => _showCancelOrderDialog(tx),
                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFFEF2F2),
                                        borderRadius: BorderRadius.circular(AppRadius.sm),
                                        border: Border.all(
                                          color: const Color(0xFFFECACA),
                                        ),
                                      ),
                                      child: const Text(
                                        'Cancel Order',
                                        style: TextStyle(
                                          color: Color(0xFFDC2626),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      ),
                    );
                  },
                ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard(bool isDark) {
    final actions = [
      {
        'title': 'Order Water',
        'icon': Icons.local_drink_rounded,
        'color': AppTheme.navyColor,
        'tab': 1,
      },
      {
        'title': 'Track Deliveries',
        'icon': Icons.local_shipping_rounded,
        'color': AppTheme.primaryColor,
        'tab': 2,
      },
      {
        'title': 'Chat Support',
        'icon': Icons.support_agent_rounded,
        'color': AppTheme.accentColor,
        'tab': 4,
      },
      {
        'title': 'Profile Settings',
        'icon': Icons.manage_accounts_rounded,
        'color': const Color(0xFF059669),
        'tab': 5,
      },
    ];

    return Container(
      padding: const EdgeInsets.all(20.0),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick Actions',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: AppTheme.headingOf(context),
            ),
          ),
          const SizedBox(height: 14),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: actions.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 1.4,
            ),
            itemBuilder: (context, index) {
              final act = actions[index];
              final color = act['color'] as Color;
              return InkWell(
                onTap: () {
                  setState(() {
                    _selectedTab = act['tab'] as int;
                    _activeSidebarMenu = act['tab'] as int;
                  });
                },
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: color.withValues(alpha: 0.25),
                      width: 1.2,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(act['icon'] as IconData, color: color, size: 24),
                      const SizedBox(height: 6),
                      Text(
                        act['title'] as String,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMiniAiSupportCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20.0),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.psychology_rounded,
                color: AppTheme.primaryColor,
                size: 22,
              ),
              SizedBox(width: 8),
              Text(
                'AI Chat Support',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.headingOf(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12.0),
            decoration: BoxDecoration(
              color: AppTheme.infoBgOf(context),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(12),
                bottomLeft: Radius.circular(12),
                bottomRight: Radius.circular(12),
              ),
              border: Border.all(
                color: AppTheme.secondaryColor.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 13,
                  backgroundColor: AppTheme.navyColor,
                  child: Icon(Icons.adb_rounded, size: 13, color: Colors.white),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'AquaBot',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Hello! I\'m AquaBot 💧 How can I help you today?',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.textOf(context),
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBgOf(context),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: TextField(
                    controller: _chatInputController,
                    onSubmitted: (val) {
                      _sendSupportMessage(val);
                      setState(() {
                        _selectedTab = 4; // Route to full support tab
                        _activeSidebarMenu = 4;
                      });
                    },
                    style: TextStyle(
                      fontSize: 13,
                      color: AppTheme.headingOf(context),
                      fontWeight: FontWeight.w600,
                    ),
                    decoration: InputDecoration(
                      hintText: 'Type your message...',
                      hintStyle: TextStyle(
                        color: AppTheme.mutedOf(context),
                        fontSize: 12.5,
                      ),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      contentPadding: EdgeInsets.only(bottom: 10),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppTheme.navyColor,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: IconButton(
                  onPressed: () {
                    _sendSupportMessage(_chatInputController.text);
                    setState(() {
                      _selectedTab = 4; // Route to full support tab
                      _activeSidebarMenu = 4;
                    });
                  },
                  icon: const Icon(
                    Icons.send_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStationComplianceCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(18.0),
      decoration: CustomerDecorations.card(isDark: isDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.verified_user_rounded,
                  color: Color(0xFF10B981),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Water Safety & Quality Certifications',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    Text(
                      'Official government & DOH certified licenses',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppTheme.mutedOf(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ListenableBuilder(
            listenable: CompliancePermitService.instance,
            builder: (context, _) {
              final permits = CompliancePermitService.instance.permits;
              return Column(
                children: permits.map((permit) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 2),
                      dense: true,
                      leading: permit.imageData != null &&
                              permit.imageData!.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              child: Image.memory(
                                base64Decode(permit.imageData!.contains(',')
                                    ? permit.imageData!.split(',')[1]
                                    : permit.imageData!),
                                width: 36,
                                height: 36,
                                fit: BoxFit.cover,
                                errorBuilder: (context, error, stackTrace) =>
                                    const Icon(Icons.verified_rounded,
                                        color: Color(0xFF10B981), size: 24),
                              ),
                            )
                          : const Icon(
                              Icons.verified_rounded,
                              color: Color(0xFF10B981),
                              size: 24,
                            ),
                      title: Text(
                        permit.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                      subtitle: Text(
                        'Expiry: ${permit.expiryDate} • PNSDW Standards',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.mutedOf(context),
                        ),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color:
                              const Color(0xFF10B981).withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: const Text(
                          'Verified',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF10B981),
                          ),
                        ),
                      ),
                      onTap: () => _showCustomerPermitModal(permit, isDark),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  void _showCustomerPermitModal(CompliancePermitModel permit, bool isDark) {
    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.verified_rounded,
                    color: Color(0xFF10B981), size: 22),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      permit.title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                    const Text(
                      'Official Station Certificate',
                      style: TextStyle(
                          fontSize: 11,
                          color: Color(0xFF10B981),
                          fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (permit.imageData != null &&
                      permit.imageData!.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      constraints: const BoxConstraints(maxHeight: 320),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        child: Image.memory(
                          base64Decode(permit.imageData!.contains(',')
                              ? permit.imageData!.split(',')[1]
                              : permit.imageData!),
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) =>
                              const Center(
                            child: Padding(
                              padding: EdgeInsets.all(20),
                              child:
                                  Icon(Icons.description_rounded, size: 40),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Category: ${permit.category}',
                            style: const TextStyle(
                                fontSize: 12, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text('Valid Until: ${permit.expiryDate}',
                            style: TextStyle(
                                fontSize: 11, color: AppTheme.mutedOf(context))),
                        const SizedBox(height: 6),
                        const Row(
                          children: [
                            Icon(Icons.check_circle_rounded,
                                size: 14, color: Color(0xFF10B981)),
                            SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Meets Philippine National Standards for Drinking Water (PNSDW)',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              style:
                  ElevatedButton.styleFrom(backgroundColor: AppTheme.navyColor),
              child: const Text('Close',
                  style: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  // TAB 1: ORDER WATER FORM
  Widget _buildOrderWaterTab(bool isDark) {
    final orderProvider = Provider.of<OrderProvider>(context);
    final screenWidth = MediaQuery.of(context).size.width;
    final isMobile = screenWidth < 600;
    final screenPadding = isMobile ? 12.0 : 24.0;
    final cardPadding = isMobile ? 14.0 : 24.0;

    return SingleChildScrollView(
      padding: EdgeInsets.all(screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Place a Fresh Water Order',
            style: TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w900,
              color: AppTheme.headingOf(context),
            ),
          ),
          const SizedBox(height: 16),

          // Approved Replacement Swap Available Credit Banner
          ListenableBuilder(
            listenable: DeliveryIssueService.instance,
            builder: (context, _) {
              final auth = Provider.of<AuthProvider>(context, listen: false);
              final user = auth.currentUser;
              final approvedSwapGallons = DeliveryIssueService.instance
                  .getCustomerApprovedSwapGallons(user?.id ?? '', user?.name ?? '');

              if (approvedSwapGallons <= 0) return const SizedBox.shrink();

              return Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.successBgOf(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppTheme.success.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.green.withValues(alpha: 0.08),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppTheme.success.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.swap_horizontal_circle_rounded,
                        color: AppTheme.successTextOf(context),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Approved Replacement Swap: $approvedSwapGallons Free Gallon${approvedSwapGallons > 1 ? "s" : ""}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: AppTheme.successTextOf(context),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _applySwapCredit
                                ? '✓ Added +$approvedSwapGallons Free Swap Refill (₱0)! Place as free swap alone or add paid items below.'
                                : 'Admin approved your swap claim. Tap Claim Swap to add your free ₱0 replacement (alone or with any order).',
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: AppTheme.successTextOf(context),
                              fontWeight: _applySwapCredit
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (_applySwapCredit)
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFF059669),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Claimed',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 4),
                          InkWell(
                            onTap: () {
                              setState(() {
                                _applySwapCredit = false;
                              });
                              Helpers.showSnackBar(
                                context,
                                'Free swap claim removed from this order.',
                              );
                            },
                            child: Text(
                              'Remove',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.successTextOf(context),
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      ElevatedButton(
                        onPressed: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (dialogCtx) => AlertDialog(
                              backgroundColor: AppTheme.surfaceOf(context),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              title: Row(
                                children: [
                                  const Icon(
                                    Icons.swap_horizontal_circle_rounded,
                                    color: Color(0xFF059669),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Confirm Free Swap Claim',
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.headingOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              content: Text(
                                'Include your $approvedSwapGallons approved free replacement gallon${approvedSwapGallons > 1 ? "s" : ""} (₱0) in this delivery?\n\nYou can order this free swap on its own OR add any regular refill, set, or bottled product below.\n\nPlease prepare the defective gallon${approvedSwapGallons > 1 ? "s" : ""} to swap with the rider.',
                                style: TextStyle(
                                  fontSize: 13,
                                  height: 1.4,
                                  color: AppTheme.textOf(context),
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () =>
                                      Navigator.pop(dialogCtx, false),
                                  child: const Text('Cancel'),
                                ),
                                ElevatedButton.icon(
                                  onPressed: () =>
                                      Navigator.pop(dialogCtx, true),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF059669),
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Confirm Claim'),
                                ),
                              ],
                            ),
                          );
                          if (confirmed == true && context.mounted) {
                            setState(() {
                              _applySwapCredit = true;
                            });
                            Helpers.showSnackBar(
                              context,
                              'Free swap confirmed (+$approvedSwapGallons gallon(s) at ₱0)! Order alone or add any paid items below.',
                            );
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF059669),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                          elevation: 0,
                        ),
                        child: const Text(
                          'Claim Swap',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
          Container(
            padding: EdgeInsets.all(cardPadding),
            decoration: CustomerDecorations.card(isDark: isDark),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Order Type Mode Switcher: Purified Water Only vs Select Product
                Text(
                  'Order Type',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _isSelectProductMode = false;
                            _selectedWaterType = 'Purified Water';
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: !_isSelectProductMode
                                ? AppTheme.navyColor
                                : AppTheme.subtleBgOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: !_isSelectProductMode
                                  ? AppTheme.primaryColor
                                  : AppTheme.borderOf(context),
                              width: !_isSelectProductMode ? 1.8 : 1.2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Refill',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: !_isSelectProductMode
                                      ? Colors.white
                                      : AppTheme.headingOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Water Refill (Own / Borrow Jugs)',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: !_isSelectProductMode
                                      ? Colors.white70
                                      : AppTheme.mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _isSelectProductMode = true;
                            final setProd = orderProvider.waterProducts.firstWhere(
                              (p) => (p['id']?.toString() == 'prod_set_a') ||
                                  p['name'].toString().toLowerCase().contains('complete set') ||
                                  p['name'].toString().toLowerCase().contains('set a') ||
                                  p['name'].toString().toLowerCase().contains('new container'),
                              orElse: () => orderProvider.waterProducts.isNotEmpty
                                  ? orderProvider.waterProducts.last
                                  : <String, dynamic>{'name': 'Complete Set'},
                            );
                            _selectedWaterType = setProd['name'] as String;
                            _isBorrowingContainers = false;
                          });
                        },
                        borderRadius: BorderRadius.circular(12),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                          decoration: BoxDecoration(
                            color: _isSelectProductMode
                                ? AppTheme.navyColor
                                : AppTheme.subtleBgOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _isSelectProductMode
                                  ? AppTheme.primaryColor
                                  : AppTheme.borderOf(context),
                              width: _isSelectProductMode ? 1.8 : 1.2,
                            ),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Select Product',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: _isSelectProductMode
                                      ? Colors.white
                                      : AppTheme.headingOf(context),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Complete Set & Station Items',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w500,
                                  color: _isSelectProductMode
                                      ? Colors.white70
                                      : AppTheme.mutedOf(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Product / Order Option Details (No decorative logo, full multi-line description visible)
                Text(
                  _isSelectProductMode ? 'Products' : 'Water Refill',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(height: 10),
                if (orderProvider.waterProducts.isEmpty)
                  Container(
                    padding: const EdgeInsets.all(16),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.amber.withValues(alpha: 0.3),
                      ),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline_rounded, color: Colors.amber, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'No water products currently available for ordering. Please check back shortly.',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF78350F),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Builder(
                    builder: (context) {
                      final allWaterList = orderProvider.refillProducts.isNotEmpty
                          ? orderProvider.refillProducts
                          : orderProvider.waterProducts;
                      final filteredList = allWaterList.where((prod) {
                        final id = prod['id']?.toString() ?? '';
                        final nameLower = (prod['name']?.toString() ?? '').toLowerCase();
                        final isSetProduct = id == 'prod_set_a' ||
                            nameLower.contains('complete set') ||
                            nameLower.contains('set a') ||
                            nameLower.contains('new container');
                        return _isSelectProductMode ? isSetProduct : !isSetProduct;
                      }).toList();
                      final waterList = filteredList.isNotEmpty ? filteredList : allWaterList;

                      if (!waterList.any((p) => p['name'] == _selectedWaterType)) {
                        final firstValid = waterList.first;
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted && _selectedWaterType != firstValid['name']) {
                            setState(() {
                              _selectedWaterType = firstValid['name'] as String;
                            });
                          }
                        });
                      }

                      return Column(
                        children: waterList.map((prod) {
                          final name = prod['name'] as String;
                          final price = (prod['price'] as num).toDouble();
                          final desc = (prod['description'] as String?) ?? '';
                          final imageUrl =
                              (prod['image_url']?.toString() ?? '').trim();
                          final isSelected = _selectedWaterType == name;

                          Widget? buildWaterThumb() {
                            if (imageUrl.isEmpty) return null;
                            if (imageUrl.startsWith('data:image')) {
                              try {
                                return Image.memory(
                                  base64Decode(
                                    imageUrl
                                        .split(',')
                                        .last
                                        .replaceAll(RegExp(r'\s+'), ''),
                                  ),
                                  fit: BoxFit.cover,
                                  width: 48,
                                  height: 48,
                                );
                              } catch (_) {
                                return null;
                              }
                            }
                            if (imageUrl.startsWith('http')) {
                              return Image.network(
                                imageUrl,
                                fit: BoxFit.cover,
                                width: 48,
                                height: 48,
                                errorBuilder: (_, _, _) =>
                                    const SizedBox.shrink(),
                              );
                            }
                            return null;
                          }

                          final waterThumb = buildWaterThumb();

                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () {
                                setState(() {
                                  _selectedWaterType = name;
                                });
                              },
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.primaryColor.withValues(alpha: isDark ? 0.16 : 0.08)
                                      : AppTheme.subtleBgOf(context),
                                  borderRadius: BorderRadius.circular(AppRadius.lg),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.primaryColor
                                        : AppTheme.borderOf(context),
                                    width: isSelected ? 2.0 : 1.2,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (waterThumb != null) ...[
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(AppRadius.md),
                                        child: waterThumb,
                                      ),
                                      const SizedBox(width: 12),
                                    ],
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            name,
                                            style: TextStyle(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.headingOf(context),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            desc.isNotEmpty
                                                ? desc
                                                : (name.toLowerCase().contains('complete set') ||
                                                        name.toLowerCase().contains('set a') ||
                                                        name.toLowerCase().contains('new container')
                                                    ? 'Brand new 5-gallon container filled with pure purified water. Ready to use, no exchange container needed.'
                                                    : 'Pure, safe, and refreshing purified drinking water refill.'),
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: AppTheme.mutedOf(context),
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          '₱${price.toStringAsFixed(2)}',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                            color: AppTheme.headingOf(context),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          isSelected
                                              ? Icons.check_circle_rounded
                                              : Icons.radio_button_unchecked_rounded,
                                          color: isSelected
                                              ? (AppTheme.isDark(context)
                                                  ? AppTheme.secondaryColor
                                                  : AppTheme.navyColor)
                                              : const Color(0xFF94A3B8),
                                          size: 20,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }).toList(),
                      );
                    },
                  ),
                const SizedBox(height: 14),

                // Jug Type Selection with Dedicated Quantities (Max 150 per item for all items)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      _isSelectProductMode
                          ? 'Select Set Container Type & Quantity'
                          : 'Select Jug Types & Quantity',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppTheme.infoBgOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text(
                        'Max: 150 per item',
                        style: TextStyle(
                          fontSize: 10.5,
                          color: AppTheme.headingOf(context),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Builder(
                  builder: (context) {
                    const int maxSlim = 150;
                    const int maxRound = 150;

                    return SizedBox(
                      height: 205,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(),
                        children: [
                          SizedBox(
                            width: isMobile ? 150.0 : 180.0,
                            child: _buildJugTypeOptionCard(
                              title: '5-Gallon Slim',
                              subtitle: 'Faucet & Handle',
                              imageAsset: 'assets/images/slim_container.jpg',
                              quantity: _slimQuantity,
                              maxLimit: maxSlim,
                              onDecrement: () {
                                if (_slimQuantity > 0) {
                                  setState(() {
                                    _slimQuantity--;
                                    if (_isBorrowingContainers) _borrowedSlimQty = _slimQuantity;
                                  });
                                }
                              },
                              onIncrement: () {
                                if (_slimQuantity < maxSlim) {
                                  setState(() {
                                    _slimQuantity++;
                                    if (_isBorrowingContainers) _borrowedSlimQty = _slimQuantity;
                                  });
                                }
                              },
                              onSetQuantity: (val) {
                                setState(() {
                                  _slimQuantity = val;
                                  if (_isBorrowingContainers) _borrowedSlimQty = _slimQuantity;
                                });
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            width: isMobile ? 150.0 : 180.0,
                            child: _buildJugTypeOptionCard(
                              title: '5-Gallon Round',
                              subtitle: 'For Dispenser',
                              imageAsset: 'assets/images/round_container.jpg',
                              quantity: _roundQuantity,
                              maxLimit: maxRound,
                              onDecrement: () {
                                if (_roundQuantity > 0) {
                                  setState(() {
                                    _roundQuantity--;
                                    if (_isBorrowingContainers) _borrowedRoundQty = _roundQuantity;
                                  });
                                }
                              },
                              onIncrement: () {
                                if (_roundQuantity < maxRound) {
                                  setState(() {
                                    _roundQuantity++;
                                    if (_isBorrowingContainers) _borrowedRoundQty = _roundQuantity;
                                  });
                                }
                              },
                              onSetQuantity: (val) {
                                setState(() {
                                  _roundQuantity = val;
                                  if (_isBorrowingContainers) _borrowedRoundQty = _roundQuantity;
                                });
                              },
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 14),

                if (!_isSelectProductMode && _totalOrderQuantity > 0) ...[
                  _buildContainerExchangeSection(isDark, isMobile),
                  const SizedBox(height: 14),
                ],

                // Station Products & Items (Always shown when active products exist)
                Builder(
                  builder: (context) {
                    final stationItems = orderProvider.standaloneProducts;

                    // Prune any deleted addon items from active cart selections
                    final validStationIds = stationItems.map((i) => i['id']?.toString() ?? '').toSet();
                    final staleAddons = _selectedAddonQuantities.keys
                        .where((id) => !validStationIds.contains(id) && (_selectedAddonQuantities[id] ?? 0) > 0)
                        .toList();
                    if (staleAddons.isNotEmpty) {
                      WidgetsBinding.instance.addPostFrameCallback((_) {
                        if (mounted) {
                          setState(() {
                            for (final id in staleAddons) {
                              _selectedAddonQuantities.remove(id);
                            }
                          });
                        }
                      });
                    }

                    if (stationItems.isEmpty) return const SizedBox.shrink();

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            Text(
                              'Bottled Water & Station Products',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: AppTheme.headingOf(context),
                              ),
                            ),
                            Text(
                              '${stationItems.length} available • Order alone or with refill',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.mutedOf(context),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 176,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            physics: const BouncingScrollPhysics(),
                            itemCount: stationItems.length,
                            separatorBuilder: (_, _) => const SizedBox(width: 10),
                            itemBuilder: (context, idx) {
                              final item = stationItems[idx];
                              final id = item['id'] as String;
                              final name = item['name'] as String;
                              final price = (item['price'] as num?)?.toDouble() ?? 0.0;
                              final stock = (item['stock'] as num?)?.toDouble() ?? 0.0;
                              final unit = (item['unit']?.toString() ?? 'Units');
                              final availableStock = stock.floor();
                              final isOut = availableStock <= 0;
                              final rawQty = _selectedAddonQuantities[id] ?? 0;
                              final maxAddon = availableStock < 150 ? availableStock : 150;
                              final qty = rawQty > maxAddon ? maxAddon : rawQty;
                              if (rawQty > maxAddon) {
                                WidgetsBinding.instance.addPostFrameCallback((_) {
                                  if (mounted) {
                                    setState(() {
                                      if (maxAddon <= 0) {
                                        _selectedAddonQuantities.remove(id);
                                      } else {
                                        _selectedAddonQuantities[id] = maxAddon;
                                      }
                                    });
                                  }
                                });
                              }
                              final isSelected = qty > 0;
                              final Color color = item['color'] as Color? ?? Colors.teal;
                              final IconData icon = item['icon'] as IconData? ?? Icons.inventory_2_rounded;
                              final String imageUrl = (item['image_url']?.toString() ?? '').trim();
                              final String imageAsset = (item['image']?.toString() ?? '').trim();

                              Widget buildProductThumb() {
                                if (imageUrl.isNotEmpty) {
                                  if (imageUrl.startsWith('data:image')) {
                                    try {
                                      return Image.memory(
                                        base64Decode(
                                          imageUrl
                                              .split(',')
                                              .last
                                              .replaceAll(RegExp(r'\s+'), ''),
                                        ),
                                        fit: BoxFit.cover,
                                        width: double.infinity,
                                        height: double.infinity,
                                        errorBuilder: (_, _, _) => Icon(icon, color: color, size: 22),
                                      );
                                    } catch (_) {}
                                  } else if (imageUrl.startsWith('http')) {
                                    return Image.network(
                                      imageUrl,
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      height: double.infinity,
                                      errorBuilder: (_, _, _) => Icon(icon, color: color, size: 22),
                                    );
                                  }
                                }
                                if (imageAsset.isNotEmpty) {
                                  return Image.asset(
                                    imageAsset,
                                    fit: BoxFit.cover,
                                    width: double.infinity,
                                    height: double.infinity,
                                    errorBuilder: (_, _, _) => Icon(icon, color: color, size: 22),
                                  );
                                }
                                return Icon(icon, color: color, size: 22);
                              }

                              return Container(
                                width: 165,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.primaryColor.withValues(alpha: isDark ? 0.16 : 0.06)
                                      : (isDark
                                          ? AppTheme.darkSurfaceElevated
                                          : (isOut ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC))),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.primaryColor
                                        : (isOut
                                            ? Colors.red.withValues(alpha: 0.3)
                                            : AppTheme.borderOf(context)),
                                    width: isSelected ? 1.8 : 1.0,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 52,
                                          height: 52,
                                          decoration: BoxDecoration(
                                            color: color.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(8),
                                          ),
                                          clipBehavior: Clip.antiAlias,
                                          child: buildProductThumb(),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.end,
                                            children: [
                                              Text(
                                                '₱${price.toStringAsFixed(price.truncateToDouble() == price ? 0 : 2)}',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.w900,
                                                  fontSize: 13.5,
                                                  color: AppTheme.headingOf(context),
                                                ),
                                              ),
                                              if (isOut)
                                                const Text(
                                                  'Out of stock',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: Colors.red,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: isOut
                                            ? AppTheme.mutedOf(context)
                                            : AppTheme.headingOf(context),
                                      ),
                                    ),
                                    Text(
                                      isOut
                                          ? '0 $unit left'
                                          : '$availableStock $unit in stock',
                                      style: TextStyle(
                                        fontSize: 10,
                                        color: isOut
                                            ? Colors.redAccent
                                            : (availableStock <= 10
                                                ? Colors.orange.shade700
                                                : AppTheme.mutedOf(context)),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const Spacer(),
                                    if (isOut)
                                      Center(
                                        child: Text(
                                          'Unavailable',
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: AppTheme.mutedOf(context),
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      )
                                    else
                                      Builder(
                                        builder: (context) {
                                          return Row(
                                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                            children: [
                                              InkWell(
                                                onTap: qty > 0
                                                    ? () {
                                                        setState(() {
                                                          if (qty == 1) {
                                                            _selectedAddonQuantities.remove(id);
                                                          } else {
                                                            _selectedAddonQuantities[id] = qty - 1;
                                                          }
                                                        });
                                                      }
                                                    : null,
                                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                                child: Container(
                                                  width: 26,
                                                  height: 26,
                                                  decoration: BoxDecoration(
                                                    color: qty > 0
                                                        ? AppTheme.subtleBgOf(context)
                                                        : AppTheme.bgOf(context),
                                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                                    border: Border.all(
                                                      color: AppTheme.borderSubtleOf(context),
                                                    ),
                                                  ),
                                                  child: Icon(
                                                    Icons.remove_rounded,
                                                    size: 14,
                                                    color: qty > 0
                                                        ? AppTheme.headingOf(context)
                                                        : AppTheme.mutedOf(context),
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                onTap: () => _showQuantityInputDialog(
                                                  context: context,
                                                  itemName: name,
                                                  currentQuantity: qty,
                                                  maxLimit: maxAddon,
                                                  onQuantityChanged: (newVal) {
                                                    setState(() {
                                                      if (newVal <= 0) {
                                                        _selectedAddonQuantities.remove(id);
                                                      } else {
                                                        _selectedAddonQuantities[id] = newVal;
                                                      }
                                                    });
                                                  },
                                                ),
                                                borderRadius: BorderRadius.circular(4),
                                                child: Tooltip(
                                                  message: 'Tap to type custom quantity (up to $maxAddon)',
                                                  child: Padding(
                                                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                                    child: Text(
                                                      '$qty',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight: FontWeight.bold,
                                                        color: qty > 0 ? AppTheme.navyColor : Colors.grey.shade600,
                                                        decoration: TextDecoration.underline,
                                                        decorationStyle: TextDecorationStyle.dotted,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                              InkWell(
                                                onTap: qty < maxAddon
                                                    ? () {
                                                        setState(() {
                                                          _selectedAddonQuantities[id] = qty + 1;
                                                        });
                                                      }
                                                    : null,
                                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                                child: Container(
                                                  width: 26,
                                                  height: 26,
                                                  decoration: BoxDecoration(
                                                    color: qty < maxAddon
                                                        ? AppTheme.primaryColor
                                                        : AppTheme.borderSubtleOf(context),
                                                  borderRadius: BorderRadius.circular(AppRadius.sm),
                                                ),
                                                child: Icon(
                                                  Icons.add_rounded,
                                                  size: 14,
                                                  color: qty < maxAddon
                                                      ? Colors.white
                                                      : AppTheme.mutedOf(context),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 6),

                // Delivery Location Section
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Delivery Location',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.headingOf(context),
                      ),
                    ),
                    if (_pinnedLocation != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFDCFCE7),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF15803D)),
                            SizedBox(width: 4),
                            Text(
                              'Permanent Pin Active',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),

                // Primary Address Summary Badge (when Pinned)
                if (_pinnedLocation != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF86EFAC), width: 1.2),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: const Color(0xFF22C55E).withValues(alpha: 0.15),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.location_on_rounded,
                                color: Color(0xFF16A34A),
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    'Exact Pin Location',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: Color(0xFF15803D),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isResolvingPinBarangay
                                        ? 'Detecting barangay...'
                                        : (_formatResolvedBarangayLabel(
                                                  matchedCode:
                                                      _selectedBarangayCode,
                                                  fallbackLabel:
                                                      _resolvedPlaceLabel,
                                                ).isNotEmpty
                                            ? _formatResolvedBarangayLabel(
                                                matchedCode:
                                                    _selectedBarangayCode,
                                                fallbackLabel:
                                                    _resolvedPlaceLabel,
                                              )
                                            : 'Map pin saved for delivery'),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF166534),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            ElevatedButton.icon(
                              onPressed: () async {
                                final result = await LocationPickerModal.show(
                                  context,
                                  initialLocation: _pinnedLocation,
                                );
                                if (result != null) {
                                  await _updatePinnedLocation(result);
                                  if (!mounted) return;
                                  Helpers.showSnackBar(
                                    context,
                                    'Permanent pin updated and saved successfully!',
                                  );
                                }
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF16A34A),
                                foregroundColor: Colors.white,
                                elevation: 0,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                visualDensity: VisualDensity.compact,
                              ),
                              icon: const Icon(Icons.edit_location_alt_rounded, size: 14),
                              label: const Text(
                                'Edit Pin',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFBBF7D0)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF15803D)),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  _isResolvingPinBarangay
                                      ? 'Auto-filling your barangay from your map pin...'
                                      : (_formatResolvedBarangayLabel(
                                                matchedCode:
                                                    _selectedBarangayCode,
                                                fallbackLabel:
                                                    _resolvedPlaceLabel,
                                              ).isNotEmpty
                                          ? 'Detected: ${_formatResolvedBarangayLabel(matchedCode: _selectedBarangayCode, fallbackLabel: _resolvedPlaceLabel)}'
                                          : 'Delivery is set to your map pin! Tap Change to pick barangay.'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Color(0xFF166534),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              InkWell(
                                onTap: () => setState(
                                  () => _showManualAddressFields =
                                      !_showManualAddressFields,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.only(left: 8),
                                  child: Text(
                                    _showManualAddressFields ? 'Done' : 'Change',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF15803D),
                                      decoration: TextDecoration.underline,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Builder(
                          builder: (context) {
                            final addr = _composeAddress();
                            final isIsland = AppConstants.isIslandAreaLocation(
                              deliveryAddress: addr,
                              lat: _pinnedLocation?.latitude,
                              lng: _pinnedLocation?.longitude,
                            );
                            final detectingZone =
                                _isResolvingPinBarangay && !isIsland;
                            final mainland = AppConstants.mainlandDeliveryFee;
                            final island = isIsland
                                ? AppConstants.islandAreaFee
                                : 0.0;
                            final totalFee = mainland + island;
                            final feeLabel = totalFee <= 0
                                ? 'FREE'
                                : (isIsland && mainland > 0
                                    ? '₱${mainland.toStringAsFixed(0)} + ₱${island.toStringAsFixed(0)} Island = ₱${totalFee.toStringAsFixed(2)}'
                                    : '₱${totalFee.toStringAsFixed(2)}');
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: isIsland
                                    ? AppTheme.warningBgOf(context)
                                    : AppTheme.infoBgOf(context),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: (isIsland
                                          ? const Color(0xFFD97706)
                                          : AppTheme.primaryColor)
                                      .withValues(alpha: 0.35),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    isIsland
                                        ? Icons.waves_rounded
                                        : Icons.local_shipping_rounded,
                                    size: 14,
                                    color: isIsland
                                        ? AppTheme.warningTextOf(context)
                                        : AppTheme.infoTextOf(context),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      detectingZone
                                          ? 'Detecting zone & delivery fee...'
                                          : (isIsland
                                              ? 'Island Area (Sula+) • Fee: $feeLabel'
                                              : 'Mainland Bacacay • Delivery Fee: $feeLabel'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isIsland
                                            ? AppTheme.warningTextOf(context)
                                            : AppTheme.infoTextOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Optional House / Landmark field
                  Text(
                    'Landmark or House Note (optional)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    controller: _orderAddressController,
                    maxLines: 1,
                    style: TextStyle(color: AppTheme.textOf(context)),
                    decoration: _boxedInputDecoration(
                      hint: 'e.g. Near blue gate, Purok 4, 2nd floor...',
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Toggle to enter manual address if customer wants to override
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _showManualAddressFields = !_showManualAddressFields;
                        });
                      },
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        foregroundColor: const Color(0xFF475569),
                      ),
                      icon: Icon(
                        _showManualAddressFields
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                      ),
                      label: Text(
                        _showManualAddressFields
                            ? 'Hide manual address dropdowns'
                            : 'Or specify province / city manually (optional)',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ] else ...[
                  // When NOT pinned yet: Prompt to pin on map first (Recommended)
                  InkWell(
                    onTap: () async {
                      final result = await LocationPickerModal.show(
                        context,
                        initialLocation: _pinnedLocation,
                      );
                      if (result != null) {
                        await _updatePinnedLocation(result);
                        if (!mounted) return;
                        Helpers.showSnackBar(
                          context,
                          'Permanent delivery location saved! Address section auto-completed.',
                        );
                      }
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryColor.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.primaryColor.withValues(alpha: 0.3), width: 1.2),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.add_location_alt_rounded,
                              color: AppTheme.primaryColor,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Pin Delivery Location on Map (Recommended)',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Tap map to set your house once — permanent & no typing needed!',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppTheme.mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          ElevatedButton(
                            onPressed: () async {
                              final result = await LocationPickerModal.show(
                                context,
                                initialLocation: _pinnedLocation,
                              );
                              if (result != null) {
                                await _updatePinnedLocation(result);
                                if (!mounted) return;
                                Helpers.showSnackBar(
                                  context,
                                  'Permanent delivery location saved! Address section auto-completed.',
                                );
                              }
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primaryColor,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('Set Pin', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],

                // Always show Barangay dropdown so customers immediately see their
                // auto-filled Barangay after dropping a pin (and can adjust it anytime).
                if (true) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppTheme.infoBgOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: AppTheme.secondaryColor.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.location_city_rounded,
                          size: 16,
                          color: AppTheme.headingOf(context),
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Service Area: Bacacay, Albay (Mainland & Island Barangays)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.headingOf(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Barangay (Bacacay Mainland & Island)',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.mutedOf(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    key: ValueKey(
                      'brgy_${_selectedCityCode}_${_barangays.length}_$_selectedBarangayCode',
                    ),
                    initialValue: _selectedBarangayCode,
                    isExpanded: true,
                    decoration: _boxedInputDecoration(
                      hint: _loadingBarangays
                          ? 'Loading barangays...'
                          : (_isResolvingPinBarangay
                              ? 'Detecting barangay from pin...'
                              : 'Select Barangay'),
                    ),
                    items: _barangays
                        .map(
                          (b) => DropdownMenuItem(
                            value: b.code,
                            child: Text(b.name, overflow: TextOverflow.ellipsis),
                          ),
                        )
                        .toList(),
                    onChanged: _barangays.isEmpty
                        ? null
                        : (val) => setState(() => _selectedBarangayCode = val),
                  ),
                  if (_pinnedLocation != null &&
                      _selectedBarangayCode == null &&
                      !_isResolvingPinBarangay) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Could not auto-match your pin to a Bacacay barangay — please select it above once.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.warningTextOf(context),
                      ),
                    ),
                  ],
                  if (_pinnedLocation == null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'House No. / Street / Purok',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.mutedOf(context),
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _orderAddressController,
                      maxLines: 2,
                      style: TextStyle(color: AppTheme.textOf(context)),
                      decoration: _boxedInputDecoration(
                        hint: 'House no., street, purok / landmark',
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 20),

                // Delivery Note / Preference
                Text(
                  'Delivery Note / Preference (optional)',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _deliveryNoteController,
                  maxLines: 3,
                  maxLength: 200,
                  style: TextStyle(color: AppTheme.headingOf(context)),
                  decoration: _boxedInputDecoration(
                    hint:
                        'e.g. Leave at the gate, call upon arrival, deliver after 5 PM...',
                  ),
                ),
                const SizedBox(height: 12),

                // Payment Method
                Text(
                  'Payment Method',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(height: 8),
                LayoutBuilder(
                  builder: (ctx, box) => PopupMenuButton<String>(
                    position: PopupMenuPosition.under,
                    color: AppTheme.surfaceOf(ctx),
                    constraints: BoxConstraints(
                      minWidth: box.maxWidth,
                      maxWidth: box.maxWidth,
                    ),
                    onSelected: (val) {
                      setState(() {
                        _selectedPaymentMethod = val;
                      });
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem<String>(
                        value: 'Cash on Delivery',
                        child: Text(
                          'Cash on Delivery (COD)',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppTheme.textOf(context)),
                        ),
                      ),
                      PopupMenuItem<String>(
                        value: 'GCash',
                        child: Text(
                          'GCash Mobile Payment',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: AppTheme.textOf(context)),
                        ),
                      ),
                    ],
                    child: InputDecorator(
                      decoration: _boxedInputDecoration().copyWith(
                        suffixIcon: const Icon(Icons.arrow_drop_down_rounded),
                      ),
                      child: Text(
                        _selectedPaymentMethod == 'GCash'
                            ? 'GCash Mobile Payment'
                            : 'Cash on Delivery (COD)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: AppTheme.headingOf(context),
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 24),

                // Grand Total Summary Card placed directly above Confirm Order Delivery button
                Builder(
                  builder: (context) {
                    final match = orderProvider.waterProducts.firstWhere(
                      (p) => p['name'] == _selectedWaterType,
                      orElse: () => orderProvider.waterProducts.isNotEmpty
                          ? orderProvider.waterProducts.first
                          : {'price': 30.0},
                    );
                    final pricePerJug = (match['price'] as num?)?.toDouble() ?? 30.0;
                    final waterTotal = _totalOrderQuantity * pricePerJug;
                    final addonsTotal = _calculateAddonsTotal(orderProvider);
                    final auth = Provider.of<AuthProvider>(context, listen: false);
                    final claimedSwapCount = _applySwapCredit
                        ? DeliveryIssueService.instance.getCustomerApprovedSwapGallons(
                            auth.currentUser?.id ?? '',
                            auth.currentUser?.name ?? '',
                          )
                        : 0;
                    final totalStationItemsCount = _selectedAddonQuantities.values.fold<int>(0, (sum, count) => sum + count);
                    final hasValidOrder = _totalOrderQuantity > 0 ||
                        totalStationItemsCount > 0 ||
                        claimedSwapCount > 0;
                    final isFreeSwapOnly = _totalOrderQuantity == 0 &&
                        totalStationItemsCount == 0 &&
                        claimedSwapCount > 0;
                    final subtotal = (waterTotal + addonsTotal)
                        .clamp(0.0, double.infinity);
                    final composedAddress = _composeAddress();
                    final mainlandFee = (hasValidOrder && !isFreeSwapOnly)
                        ? AppConstants.mainlandDeliveryFee
                        : 0.0;
                    final islandFee = hasValidOrder
                        ? AppConstants.calculateIslandAreaFee(
                            deliveryAddress: composedAddress,
                            lat: _pinnedLocation?.latitude,
                            lng: _pinnedLocation?.longitude,
                            isFreeSwap: isFreeSwapOnly,
                          )
                        : 0.0;
                    final grandTotal = subtotal + mainlandFee + islandFee;

                    String breakdownText;
                    if (_totalOrderQuantity > 0 && totalStationItemsCount > 0) {
                      breakdownText = '$_totalOrderQuantity ${_totalOrderQuantity == 1 ? 'container' : 'containers'} ($_jugSelectionSummary) + $totalStationItemsCount ${totalStationItemsCount == 1 ? 'product' : 'products'}';
                    } else if (_totalOrderQuantity > 0) {
                      breakdownText = '$_totalOrderQuantity ${_totalOrderQuantity == 1 ? 'container' : 'containers'} ($_jugSelectionSummary) • $_selectedWaterType';
                    } else if (totalStationItemsCount > 0) {
                      breakdownText = '$totalStationItemsCount station ${totalStationItemsCount == 1 ? 'product' : 'products'} selected';
                    } else if (claimedSwapCount > 0) {
                      breakdownText = '$claimedSwapCount Free Swap Refill${claimedSwapCount > 1 ? 's' : ''} (₱0)';
                    } else {
                      breakdownText = 'Please select at least 1 container, product, or claim a free swap';
                    }
                    if (claimedSwapCount > 0 &&
                        (_totalOrderQuantity > 0 || totalStationItemsCount > 0)) {
                      breakdownText =
                          '$breakdownText + $claimedSwapCount Free Swap Refill${claimedSwapCount > 1 ? 's' : ''} (₱0)';
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          decoration: BoxDecoration(
                            color: hasValidOrder
                                ? AppTheme.infoBgOf(context)
                                : AppTheme.dangerBgOf(context),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasValidOrder
                                  ? AppTheme.primaryColor.withValues(alpha: 0.35)
                                  : AppTheme.danger.withValues(alpha: 0.5),
                              width: 1.4,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (hasValidOrder) ...[
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Subtotal',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.mutedOf(context),
                                      ),
                                    ),
                                    Text(
                                      '₱${subtotal.toStringAsFixed(2)}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.textOf(context),
                                      ),
                                    ),
                                  ],
                                ),
                                if (mainlandFee > 0) ...[
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Delivery Fee (Bacacay)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.mutedOf(context),
                                        ),
                                      ),
                                      Text(
                                        '₱${mainlandFee.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.textOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (islandFee > 0) ...[
                                  const SizedBox(height: 5),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Island Area Fee (Sula / Island)',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color: AppTheme.mutedOf(context),
                                        ),
                                      ),
                                      Text(
                                        '₱${islandFee.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: AppTheme.textOf(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  child: Divider(
                                    height: 1,
                                    color: AppTheme.primaryColor.withValues(alpha: 0.2),
                                  ),
                                ),
                              ],
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'GRAND TOTAL',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: 0.6,
                                            color: hasValidOrder
                                                ? (AppTheme.isDark(context)
                                                    ? const Color(0xFF7DD3FC)
                                                    : const Color(0xFF0369A1))
                                                : AppTheme.dangerTextOf(context),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          breakdownText,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: hasValidOrder
                                                ? AppTheme.textOf(context)
                                                : AppTheme.dangerTextOf(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    '₱${grandTotal.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w900,
                                      color: hasValidOrder
                                          ? AppTheme.headingOf(context)
                                          : AppTheme.dangerTextOf(context),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_totalOrderQuantity > 20) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppTheme.infoBgOf(context),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: const Color(0xFFBFDBFE)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.local_shipping_rounded, color: Color(0xFF1D4ED8), size: 18),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Bulk Order ($_totalOrderQuantity containers): Multi-rider dispatch or batch delivery will be assigned automatically.',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1E40AF)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),

                // Submit Button
                ElevatedButton(
                  onPressed: _submitWaterOrder,
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(double.infinity, 52),
                    backgroundColor: AppTheme.navyColor,
                  ),
                  child: const Text(
                    'Confirm Order Delivery',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 76),
        ],
      ),
    );
  }

  // Quick Dialog to type quantity directly for high volume (up to 150)
  void _showQuantityInputDialog({
    required BuildContext context,
    required String itemName,
    required int currentQuantity,
    required int maxLimit,
    required ValueChanged<int> onQuantityChanged,
  }) {
    final controller = TextEditingController(text: currentQuantity > 0 ? '$currentQuantity' : '');
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppTheme.darkSurface : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primaryColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: const Icon(Icons.edit_note_rounded, color: AppTheme.primaryColor, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Set Quantity',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.headingOf(context)),
                  ),
                  Text(
                    itemName,
                    style: TextStyle(fontSize: 12, color: AppTheme.mutedOf(context), fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter quantity (1 to $maxLimit):',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppTheme.textOf(context)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: AppTheme.headingOf(context)),
              decoration: InputDecoration(
                hintText: 'e.g. 5, 25, 50, $maxLimit',
                prefixIcon: const Icon(Icons.numbers_rounded),
                suffixText: 'units',
                helperText: 'Max allowable: $maxLimit units per item',
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [1, 5, 10, 25, 50, 100, 150]
                  .where((preset) => preset <= maxLimit)
                  .map((preset) => ActionChip(
                        label: Text('+$preset', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                        onPressed: () {
                          controller.text = '$preset';
                        },
                      ))
                  .toList(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final val = int.tryParse(controller.text.trim()) ?? 0;
              final safeVal = val.clamp(0, maxLimit);
              onQuantityChanged(safeVal);
              Navigator.of(ctx).pop();
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primaryColor),
            child: const Text('Set Quantity', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildContainerExchangeSection(bool isDark, bool isMobile) {
    final int effectiveSlim = _borrowedSlimQty > 0 ? _borrowedSlimQty : _slimQuantity;
    final int effectiveRound = _borrowedRoundQty > 0 ? _borrowedRoundQty : _roundQuantity;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: _isBorrowingContainers
              ? const Color(0xFF0284C7)
              : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
          width: _isBorrowingContainers ? 1.5 : 1.0,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.swap_horiz_rounded,
                  size: 18,
                  color: Color(0xFF0284C7),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Container',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: isDark ? Colors.white : AppTheme.navyColor,
                      ),
                    ),
                    Text(
                      'Select whether you will provide your own jugs or borrow from the station.',
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              // Option 1: Own Jugs
              Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _isBorrowingContainers = false;
                    });
                  },
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: !_isBorrowingContainers
                          ? const Color(0xFF10B981).withValues(alpha: 0.12)
                          : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: !_isBorrowingContainers
                            ? const Color(0xFF10B981)
                            : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                        width: !_isBorrowingContainers ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 16,
                              color: !_isBorrowingContainers
                                  ? const Color(0xFF10B981)
                                  : const Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Own Jugs',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: !_isBorrowingContainers
                                    ? const Color(0xFF10B981)
                                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Use my own containers',
                          style: TextStyle(
                            fontSize: 10,
                            color: !_isBorrowingContainers
                                ? const Color(0xFF059669)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              // Option 2: Borrow Jugs from JJAASS
              Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      _isBorrowingContainers = true;
                      _borrowedSlimQty = _slimQuantity;
                      _borrowedRoundQty = _roundQuantity;
                    });
                  },
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
                    decoration: BoxDecoration(
                      color: _isBorrowingContainers
                          ? const Color(0xFF0284C7).withValues(alpha: 0.12)
                          : (isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC)),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(
                        color: _isBorrowingContainers
                            ? const Color(0xFF0284C7)
                            : (isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                        width: _isBorrowingContainers ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.pan_tool_rounded,
                              size: 16,
                              color: _isBorrowingContainers
                                  ? const Color(0xFF0284C7)
                                  : const Color(0xFF94A3B8),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'Borrow Jugs',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: _isBorrowingContainers
                                    ? const Color(0xFF0284C7)
                                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          'Free loan (return later)',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: _isBorrowingContainers
                                ? const Color(0xFF0284C7)
                                : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (_isBorrowingContainers) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF0F9FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? Colors.white12 : const Color(0xFFBAE6FD)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, size: 15, color: Color(0xFF0284C7)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Holding ${(effectiveSlim > 0 ? "$effectiveSlim Slim" : "")}${(effectiveSlim > 0 && effectiveRound > 0 ? " & " : "")}${(effectiveRound > 0 ? "$effectiveRound Round" : "")} gallon(s). Free loan tracked by JJAASS Water Market.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF0369A1),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Jugs to Borrow:',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.textOf(context)),
                      ),
                      Row(
                        children: [
                          if (_slimQuantity > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                'Slim: $_slimQuantity',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                              ),
                            ),
                          if (_roundQuantity > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                                borderRadius: BorderRadius.circular(AppRadius.sm),
                                border: Border.all(color: const Color(0xFFCBD5E1)),
                              ),
                              child: Text(
                                'Round: $_roundQuantity',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF6366F1)),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJugTypeOptionCard({
    required String title,
    required String subtitle,
    required String imageAsset,
    required int quantity,
    required int maxLimit,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
    required ValueChanged<int> onSetQuantity,
  }) {
    final isSelected = quantity > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: isSelected
            ? AppTheme.primaryColor.withValues(alpha: 0.08)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isSelected ? AppTheme.navyColor : const Color(0xFFCBD5E1),
          width: isSelected ? 1.8 : 1.0,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Stack(
            children: [
              Container(
                width: double.infinity,
                height: 80,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                ),
                child: Image.asset(imageAsset, fit: BoxFit.contain),
              ),
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                  decoration: BoxDecoration(
                    color: isSelected ? AppTheme.navyColor : Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    isSelected ? '$quantity' : '0',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: AppTheme.headingOf(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 1),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.mutedOf(context),
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),

          // Stepper Quantity Row for this Jug Type (Supports Direct Tap-to-Type)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppTheme.surfaceOf(context)
                  : AppTheme.subtleBgOf(context),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: isSelected
                    ? AppTheme.primaryColor
                    : AppTheme.borderOf(context),
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                InkWell(
                  onTap: quantity > 0 ? onDecrement : null,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: Icon(
                      Icons.remove_circle_outline,
                      size: 20,
                      color: quantity > 0
                          ? AppTheme.headingOf(context)
                          : AppTheme.mutedOf(context),
                    ),
                  ),
                ),
                InkWell(
                  onTap: () => _showQuantityInputDialog(
                    context: context,
                    itemName: title,
                    currentQuantity: quantity,
                    maxLimit: maxLimit,
                    onQuantityChanged: onSetQuantity,
                  ),
                  borderRadius: BorderRadius.circular(4),
                  child: Tooltip(
                    message: 'Tap to type custom quantity (up to $maxLimit)',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Text(
                        '$quantity',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: isSelected
                              ? AppTheme.headingOf(context)
                              : AppTheme.mutedOf(context),
                          decoration: TextDecoration.underline,
                          decorationStyle: TextDecorationStyle.dotted,
                        ),
                      ),
                    ),
                  ),
                ),
                InkWell(
                  onTap: quantity < maxLimit ? onIncrement : null,
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Padding(
                    padding: const EdgeInsets.all(2.0),
                    child: Icon(
                      Icons.add_circle_outline,
                      size: 20,
                      color: quantity < maxLimit
                          ? AppTheme.headingOf(context)
                          : AppTheme.mutedOf(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Helper: Visual Division Header for Order and Payment Groupings
  Widget _buildDivisionHeader(
    String title,
    IconData icon,
    Color color,
    int count,
  ) {
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 8),
          Text(
            title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Text(
              '$count',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Individual Customer Order Card with Inquire Admin Action
  Widget _buildCustomerOrderItem(OrderModel order, bool isDark) {
    final isDone = order.orderStatus == OrderStatus.completed;
    final isCancelled = order.orderStatus == OrderStatus.cancelled;
    final canCancel = order.orderStatus == OrderStatus.pending;
    final bool isSwapOrder =
        (order.deliveryNote ?? '').contains('[SWAP CLAIM') ||
            (order.deliveryNote ?? '').contains('[SWAP_REPLACEMENT:') ||
            order.waterType.toLowerCase().contains('free swap') ||
            order.waterType.toLowerCase().contains('swap replacement');
    final Color orderIdColor =
        isDark ? const Color(0xFF38BDF8) : AppTheme.primaryColor;
    final Color statusBadgeBg = order.orderStatus.color.withValues(
      alpha: isDark ? 0.18 : 0.10,
    );
    final Color statusBadgeBorder = order.orderStatus.color.withValues(
      alpha: isDark ? 0.45 : 0.30,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppTheme.borderOf(context),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.22 : 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(15.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: statusBadgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isDone
                        ? Icons.check_circle_rounded
                        : isCancelled
                        ? Icons.cancel_rounded
                        : Icons.local_shipping_rounded,
                    color: order.orderStatus.color,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              order.id,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: orderIdColor,
                                fontSize: 13,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3.5,
                            ),
                            decoration: BoxDecoration(
                              color: statusBadgeBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: statusBadgeBorder),
                            ),
                            child: Text(
                              order.statusDisplayLabel,
                              style: TextStyle(
                                color: order.orderStatus.color,
                                fontWeight: FontWeight.w800,
                                fontSize: 10.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      if (order.isUnsuccessful) ...[
                        const SizedBox(height: 6),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerBgOf(context),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: AppTheme.dangerTextOf(context)
                                  .withValues(alpha: 0.30),
                            ),
                          ),
                          child: Text(
                            'Delivery Unsuccessful: ${order.unsuccessfulReason}'
                            '${order.unsuccessfulNote != null ? " (${order.unsuccessfulNote})" : ""}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.dangerTextOf(context),
                            ),
                          ),
                        ),
                      ],
                      if (isSwapOrder) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.purpleBgOf(context),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: const Color(0xFFC084FC).withValues(
                                alpha: isDark ? 0.55 : 0.65,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.swap_horizontal_circle_rounded,
                                size: 12,
                                color: AppTheme.purpleTextOf(context),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Free Swap Included',
                                style: TextStyle(
                                  color: AppTheme.purpleTextOf(context),
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        order.itemsSummary,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          height: 1.35,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              order.displayAddress,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: AppTheme.mutedOf(context),
              ),
            ),
            if (order.driverName != null) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.person_pin_rounded,
                    size: 14,
                    color: orderIdColor,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Driver: ${order.driverName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: orderIdColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            Divider(height: 20, color: AppTheme.borderOf(context)),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Placed: ${order.createdAt.toString().split(' ')[0]}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
                Text(
                  order.formattedTotal,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.headingOf(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.start,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                // Live Chat with Driver and Station Admin
                InkWell(
                  onTap: () {
                    RealtimeChatModal.show(
                      context,
                      initialConversationId: 'order_${order.id}',
                      initialOrderId: order.id,
                    );
                  },
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.subtleBgOf(context),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppTheme.borderOf(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 12.5,
                          color: AppTheme.headingOf(context),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Live Chat',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.headingOf(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (order.paymentStatus == 'Pending' &&
                    order.paymentMethod == 'GCash' &&
                    !isCancelled) ...[
                  if (order.txnId.startsWith('ewc:') ||
                      order.txnId.startsWith('inv:'))
                    InkWell(
                      onTap: () => _verifyPendingGcash(order),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.successBgOf(context),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          border: Border.all(
                            color: AppTheme.success.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_outlined,
                              size: 12,
                              color: AppTheme.successTextOf(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Verify GCash',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.successTextOf(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: () => _showGcashPaymentDialog(order, isDark),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF007DFE), Color(0xFF0056B3)],
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.bolt_rounded,
                              size: 12, color: Colors.white),
                          SizedBox(width: 3),
                          Text(
                            'Pay GCash',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (canCancel) ...[
                  InkWell(
                    onTap: () => _showCancelOrderDialog(order),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.dangerBgOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppTheme.danger.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.cancel_outlined,
                            size: 12,
                            color: AppTheme.dangerTextOf(context),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.dangerTextOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (isCancelled && order.paymentStatus == 'Paid') ...[
                  InkWell(
                    onTap: () => _showRequestRefundDialog(order),
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5.5,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.warningBgOf(context),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        border: Border.all(
                          color: AppTheme.warning.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.currency_exchange_rounded,
                            size: 12,
                            color: AppTheme.warningTextOf(context),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Request Refund',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.warningTextOf(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (isCancelled &&
                    (order.paymentStatus == 'Refund Pending' ||
                        order.paymentStatus == 'Refund Processing' ||
                        order.paymentStatus == 'Refunded' ||
                        order.paymentStatus == 'Refund Declined')) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5.5,
                    ),
                    decoration: BoxDecoration(
                      color: order.paymentStatus == 'Refunded'
                          ? AppTheme.successBgOf(context)
                          : (order.paymentStatus == 'Refund Processing'
                              ? AppTheme.infoBgOf(context)
                              : (order.paymentStatus == 'Refund Declined'
                                  ? AppTheme.dangerBgOf(context)
                                  : AppTheme.warningBgOf(context))),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: order.paymentStatus == 'Refunded'
                            ? AppTheme.success.withValues(alpha: 0.45)
                            : (order.paymentStatus == 'Refund Processing'
                                ? AppTheme.primaryColor.withValues(alpha: 0.45)
                                : (order.paymentStatus == 'Refund Declined'
                                    ? AppTheme.danger.withValues(alpha: 0.45)
                                    : AppTheme.warning.withValues(alpha: 0.45))),
                      ),
                    ),
                    child: Text(
                      order.paymentStatus,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: order.paymentStatus == 'Refunded'
                            ? AppTheme.successTextOf(context)
                            : (order.paymentStatus == 'Refund Processing'
                                ? (isDark
                                    ? const Color(0xFF7DD3FC)
                                    : const Color(0xFF0369A1))
                                : (order.paymentStatus == 'Refund Declined'
                                    ? AppTheme.dangerTextOf(context)
                                    : AppTheme.warningTextOf(context))),
                      ),
                    ),
                  ),
                ],
                // Delivery Issue / Gallon Swap Claim Button & Badge (Delivery Transactions Only)
                if (isDone &&
                    !order.isCollectionJob &&
                    !order.isWalkIn &&
                    !order.id.toUpperCase().startsWith('#COL') &&
                    !order.waterType.toLowerCase().contains('collection')) ...[
                  ListenableBuilder(
                    listenable: DeliveryIssueService.instance,
                    builder: (context, _) {
                      final DeliveryIssueModel? existingIssue =
                          DeliveryIssueService.instance
                              .getIssueByOrderId(order.id);

                      if (existingIssue == null) {
                        return InkWell(
                          onTap: () =>
                              ReportDeliveryIssueModal.show(context, order),
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5.5,
                            ),
                            decoration: BoxDecoration(
                              color: AppTheme.dangerBgOf(context),
                              borderRadius: BorderRadius.circular(AppRadius.sm),
                              border: Border.all(
                                color: AppTheme.danger.withValues(alpha: 0.45),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.report_problem_rounded,
                                  size: 12,
                                  color: AppTheme.dangerTextOf(context),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Report Issue',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.dangerTextOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }

                      // Show current status of the claim (dark & light mode aware)
                      final isDeclined = existingIssue.isDeclined;
                      final isRedeemed =
                          !isDeclined && (existingIssue.isRedeemed || existingIssue.isDone);
                      final isApproved = existingIssue.isApproved && !isRedeemed;
                      final statusColor = isRedeemed
                          ? (isDark
                              ? const Color(0xFF7DD3FC)
                              : const Color(0xFF0369A1))
                          : (isApproved
                              ? AppTheme.successTextOf(context)
                              : (isDeclined
                                  ? AppTheme.mutedOf(context)
                                  : AppTheme.warningTextOf(context)));
                      final bgClr = isRedeemed
                          ? AppTheme.infoBgOf(context)
                          : (isApproved
                              ? AppTheme.successBgOf(context)
                              : (isDeclined
                                  ? AppTheme.subtleBgOf(context)
                                  : AppTheme.warningBgOf(context)));
                      final borderClr = isRedeemed
                          ? AppTheme.primaryColor.withValues(alpha: 0.45)
                          : (isApproved
                              ? AppTheme.success.withValues(alpha: 0.45)
                              : (isDeclined
                                  ? AppTheme.borderOf(context)
                                  : AppTheme.warning.withValues(alpha: 0.45)));

                      return InkWell(
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              backgroundColor: AppTheme.surfaceOf(context),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16)),
                              title: Row(
                                children: [
                                  Icon(
                                    isRedeemed
                                        ? Icons.verified_rounded
                                        : (isApproved
                                            ? Icons.swap_horizontal_circle_rounded
                                            : (isDeclined
                                                ? Icons.cancel_outlined
                                                : Icons.hourglass_top_rounded)),
                                    color: statusColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      isRedeemed
                                          ? 'Swap Claimed'
                                          : (isApproved
                                              ? 'Swap Approved'
                                              : (isDeclined
                                                  ? 'Claim Declined'
                                                  : 'Claim Under Review')),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.bold,
                                        color: AppTheme.headingOf(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Issue: ${existingIssue.issueType}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: AppTheme.headingOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Defective Gallons: ${existingIssue.affectedGallons} gallon(s)',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppTheme.textOf(context),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Description: ${existingIssue.description.isNotEmpty ? existingIssue.description : "None"}',
                                    style: TextStyle(
                                        fontSize: 12,
                                        color: AppTheme.mutedOf(context)),
                                  ),
                                  if (existingIssue.adminNotes != null &&
                                      existingIssue
                                          .adminNotes!.isNotEmpty) ...[
                                    const SizedBox(height: 8),
                                    Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: AppTheme.subtleBgOf(context),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        'Admin note: ${existingIssue.adminNotes}',
                                        style: TextStyle(
                                            fontStyle: FontStyle.italic,
                                            fontSize: 12,
                                            color: AppTheme.textOf(context)),
                                      ),
                                    ),
                                  ],
                                  if (isRedeemed) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppTheme.infoBgOf(context),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppTheme.primaryColor
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.verified_rounded,
                                            size: 18,
                                            color: statusColor,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              'This free replacement swap has already been redeemed on your replacement order.',
                                              style: TextStyle(
                                                color: statusColor,
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ] else if (isApproved) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppTheme.successBgOf(context),
                                        borderRadius:
                                            BorderRadius.circular(8),
                                        border: Border.all(
                                          color: AppTheme.success
                                              .withValues(alpha: 0.45),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.check_circle_rounded,
                                            size: 18,
                                            color: AppTheme.successTextOf(context),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              '${existingIssue.affectedGallons} free replacement gallon(s) at ₱0 ready! Claim it alone or add any paid refill/product on the same delivery.',
                                              style: TextStyle(
                                                color: AppTheme.successTextOf(context),
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx),
                                  child: const Text('Close'),
                                ),
                                if (isApproved)
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      Navigator.pop(ctx);
                                      setState(() {
                                        _applySwapCredit = true;
                                        _selectedTab = 1;
                                        _activeSidebarMenu = 1;
                                      });
                                      Helpers.showSnackBar(
                                        context,
                                        'Free swap (+${existingIssue.affectedGallons}x at ₱0) added! Place now or add any regular order below.',
                                      );
                                    },
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF059669),
                                      foregroundColor: Colors.white,
                                    ),
                                    icon: const Icon(
                                      Icons.swap_horizontal_circle_rounded,
                                      size: 16,
                                    ),
                                    label: const Text('Claim Free Swap Now'),
                                  ),
                              ],
                            ),
                          );
                        },
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5.5,
                          ),
                          decoration: BoxDecoration(
                            color: bgClr,
                            borderRadius: BorderRadius.circular(AppRadius.sm),
                            border: Border.all(color: borderClr),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isRedeemed
                                    ? Icons.verified_rounded
                                    : (isApproved
                                        ? Icons.swap_horizontal_circle_rounded
                                        : (isDeclined
                                            ? Icons.cancel_outlined
                                            : Icons.schedule_rounded)),
                                size: 12,
                                color: statusColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isRedeemed
                                    ? 'Swap Claimed ✓'
                                    : (isApproved
                                        ? 'Swap Approved (${existingIssue.affectedGallons}x)'
                                        : (isDeclined
                                            ? 'Swap Declined'
                                            : 'Claim Pending (${existingIssue.affectedGallons}x)')),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: statusColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  // TAB 2: MY DELIVERIES STATUS TRACKER (Divided into Active, Completed, Cancelled)
  Widget _buildDeliveriesTab(bool isDark) {
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);
    final user = auth.currentUser;
    final myOrders = orderProvider.getCustomerOrders(user?.id ?? '');

    final activeDelivery =
        myOrders.any((o) => o.orderStatus == OrderStatus.onDelivery)
            ? myOrders.firstWhere((o) => o.orderStatus == OrderStatus.onDelivery)
            : (myOrders.any((o) => o.orderStatus == OrderStatus.assigned)
                ? myOrders.firstWhere((o) => o.orderStatus == OrderStatus.assigned)
                : null);

    final pendingGcashOrders = myOrders
        .where(
          (o) =>
              o.paymentStatus == 'Pending' &&
              o.paymentMethod == 'GCash' &&
              o.orderStatus != OrderStatus.cancelled,
        )
        .toList();

    // Order Record Divisions
    final activeOrders = myOrders
        .where((o) =>
            o.orderStatus != OrderStatus.completed &&
            o.orderStatus != OrderStatus.cancelled)
        .toList();
    final completedOrders = myOrders
        .where((o) => o.orderStatus == OrderStatus.completed)
        .toList();
    final cancelledOrders = myOrders
        .where((o) => o.orderStatus == OrderStatus.cancelled)
        .toList();

    final isSmall = MediaQuery.of(context).size.width < 600;

    return Padding(
      padding: EdgeInsets.all(isSmall ? 12.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              const Text(
                'Track Deliveries & Orders Record',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              if (pendingGcashOrders.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF007DFE).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF007DFE).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 14,
                        color: Color(0xFF007DFE),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${pendingGcashOrders.length} Unpaid GCash',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF007DFE),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (pendingGcashOrders.isNotEmpty) ...[
            const SizedBox(height: 12),
            InkWell(
              onTap: () =>
                  _showGcashPaymentDialog(pendingGcashOrders.first, isDark),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF007DFE), Color(0xFF0056B3)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF007DFE).withValues(alpha: 0.25),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.payment_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Action Required: Pay GCash for ${pendingGcashOrders.first.id}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                          Text(
                            'Amount: ₱${pendingGcashOrders.first.totalAmount.toStringAsFixed(2)} • Tap to complete payment',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text(
                        'Pay Now',
                        style: TextStyle(
                          color: Color(0xFF007DFE),
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Expanded(
            child: myOrders.isEmpty && activeDelivery == null
                ? const Center(child: Text('No orders yet.'))
                : ListView(
                    children: [
                      if (activeDelivery != null) ...[
                        _buildActiveDeliveryTracker(activeDelivery, isDark),
                        const SizedBox(height: 14),
                      ],
                      // Division 1: Active & In-Progress Orders
                      if (activeOrders.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Active & In-Progress Orders',
                          Icons.local_shipping_rounded,
                          const Color(0xFF0284C7),
                          activeOrders.length,
                        ),
                        ...activeOrders
                            .map((o) => _buildCustomerOrderItem(o, isDark)),
                        const SizedBox(height: 12),
                      ],

                      // Division 2: Completed Past Deliveries
                      if (completedOrders.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Completed Past Deliveries',
                          Icons.check_circle_rounded,
                          const Color(0xFF10B981),
                          completedOrders.length,
                        ),
                        ...completedOrders
                            .map((o) => _buildCustomerOrderItem(o, isDark)),
                        const SizedBox(height: 12),
                      ],

                      // Division 3: Cancelled Orders
                      if (cancelledOrders.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Cancelled Orders',
                          Icons.cancel_rounded,
                          const Color(0xFFDC2626),
                          cancelledOrders.length,
                        ),
                        ...cancelledOrders
                            .map((o) => _buildCustomerOrderItem(o, isDark)),
                        const SizedBox(height: 12),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  // TAB 3: PAYMENT HISTORY (Divided into Pending vs Settled Transactions)
  Widget _buildPaymentHistoryTab(bool isDark) {
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);
    final user = auth.currentUser;
    final myOrders = orderProvider.getCustomerOrders(user?.id ?? '');

    // Transaction Divisions
    bool isRefundOrCancelled(OrderModel tx) =>
        tx.orderStatus == OrderStatus.cancelled ||
        tx.paymentStatus == 'Cancelled' ||
        tx.paymentStatus == 'Refund Pending' ||
        tx.paymentStatus == 'Refund Processing' ||
        tx.paymentStatus == 'Refunded' ||
        tx.paymentStatus == 'Refund Declined';

    final pendingPayments = myOrders
        .where((tx) => tx.paymentStatus != 'Paid' && !isRefundOrCancelled(tx))
        .toList();
    final completedPayments = myOrders
        .where((tx) => tx.paymentStatus == 'Paid' && !isRefundOrCancelled(tx))
        .toList();
    final cancelledPayments = myOrders.where(isRefundOrCancelled).toList();

    final isSmall = MediaQuery.of(context).size.width < 600;

    return Padding(
      padding: EdgeInsets.all(isSmall ? 12.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Transactions History',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 14),
          Expanded(
            child: myOrders.isEmpty
                ? const Center(child: Text('No transaction history yet.'))
                : ListView(
                    children: [
                      // Division 1: Pending & Unpaid Invoices
                      if (pendingPayments.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Pending / Unpaid Transactions',
                          Icons.pending_actions_rounded,
                          const Color(0xFFD97706),
                          pendingPayments.length,
                        ),
                        ...pendingPayments
                            .map((tx) => _buildPaymentItemTile(tx, isDark)),
                        const SizedBox(height: 14),
                      ],

                      // Division 2: Settled & Paid Transactions
                      if (completedPayments.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Settled & Paid Transactions',
                          Icons.verified_rounded,
                          const Color(0xFF10B981),
                          completedPayments.length,
                        ),
                        ...completedPayments
                            .map((tx) => _buildPaymentItemTile(tx, isDark)),
                        const SizedBox(height: 14),
                      ],

                      // Division 3: Cancelled / Refund Transactions
                      if (cancelledPayments.isNotEmpty) ...[
                        _buildDivisionHeader(
                          'Cancelled / Refund Transactions',
                          Icons.cancel_rounded,
                          const Color(0xFFDC2626),
                          cancelledPayments.length,
                        ),
                        ...cancelledPayments
                            .map((tx) => _buildPaymentItemTile(tx, isDark)),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentItemTile(OrderModel tx, bool isDark) {
    final isRefundStatus = tx.paymentStatus == 'Refund Pending' ||
        tx.paymentStatus == 'Refund Processing' ||
        tx.paymentStatus == 'Refunded' ||
        tx.paymentStatus == 'Refund Declined';
    final isCancelled =
        tx.orderStatus == OrderStatus.cancelled || tx.paymentStatus == 'Cancelled';
    final isPaid = tx.paymentStatus == 'Paid' && !isCancelled;
    final color = isCancelled
        ? const Color(0xFFDC2626)
        : (isPaid ? Colors.green : Colors.amber.shade700);
    final displayStatus = isCancelled && !isRefundStatus
        ? 'Cancelled'
        : tx.paymentStatus;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: () => PastDeliveryDetailSheet.show(
        context,
        order: tx,
        isDriver: false,
        onOrderAgain: () => setState(() {
          _selectedTab = 1;
          _activeSidebarMenu = 1;
        }),
      ),
      child: Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: const Color(0xFFCBD5E1),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          CircleAvatar(
            backgroundColor: color.withValues(alpha: 0.08),
            child: Icon(
              isCancelled ? Icons.cancel_rounded : Icons.payment_rounded,
              color: color,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tx.txnId,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textOf(context),
                    fontSize: 14.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Order: ${tx.id} • ${tx.paymentMethod}\nDate: ${Helpers.formatDateTime12h(tx.createdAt)}',
                  style: TextStyle(
                    color: AppTheme.mutedOf(context),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                tx.formattedTotal,
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                  color: AppTheme.textOf(context),
                ),
              ),
              if (!isCancelled &&
                  tx.paymentStatus == 'Pending' &&
                  tx.paymentMethod == 'GCash') ...[
                const SizedBox(height: 4),
                InkWell(
                  onTap: () => _showGcashPaymentDialog(tx, isDark),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [
                          Color(0xFF007DFE),
                          Color(0xFF0056B3),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.bolt_rounded,
                          size: 10,
                          color: Colors.white,
                        ),
                        SizedBox(width: 2),
                        Text(
                          '⚡ Pay GCash',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  displayStatus,
                  style: TextStyle(
                    color: color,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
      ),
    );
  }

  // TAB 4: AI SUPPORT DESK (Selection-type inquiry accordion & Logo-themed interface)
  Widget _buildAiSupportTab(bool isDark) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isSmall = screenWidth < 600;

    return Padding(
      padding: EdgeInsets.all(isSmall ? 8.0 : 20.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final totalHeight = constraints.maxHeight;
          // Dynamically scale max accordion height so it NEVER exceeds available view space
          final maxAccordionHeight = totalHeight > 550
              ? (isSmall ? 180.0 : 230.0)
              : (totalHeight * 0.32).clamp(110.0, 160.0);

          return Container(
            decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.navyColor.withValues(alpha: 0.08),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              children: [
                // JJAASS Water Market Logo Brand Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppTheme.navyColor, AppTheme.primaryColor],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(15),
                      topRight: Radius.circular(15),
                    ),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.surfaceOf(context),
                          border: Border.all(color: Colors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 5,
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            'assets/images/logo_icon.jpg',
                            fit: BoxFit.cover,
                            errorBuilder: (ctx, error, stackTrace) => const Icon(
                              Icons.water_drop_rounded,
                              color: AppTheme.primaryColor,
                              size: 22,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'AquaBot AI Assistant',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                fontSize: 15,
                                color: Colors.white,
                                letterSpacing: 0.2,
                              ),
                            ),
                            SizedBox(height: 2),
                            Row(
                              children: [
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Color(0xFF10B981),
                                    shape: BoxShape.circle,
                                  ),
                                  child: SizedBox(width: 7, height: 7),
                                ),
                                SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    'JJAASS Water Market • Online',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: Color(0xFFBAE6FD),
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Reset Chat',
                        icon: const Icon(Icons.refresh_rounded, color: Colors.white70, size: 20),
                        onPressed: () {
                          setState(() {
                            _chatMessages.clear();
                            _chatMessages.add({
                              'sender': 'AquaBot',
                              'message':
                                  "Hello! I'm AquaBot, your JJAASS Water Market assistant.\n\nChoose any topic from the Quick Inquiry Guide above, or type your question below for instant detailed guidance!",
                            });
                          });
                        },
                      ),
                    ],
                  ),
                ),

                // Sub-Tab Switcher: [ AquaBot AI Guide ] vs [ Message Station Admin ]
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBgOf(context),
                    border: Border(
                      bottom: BorderSide(color: AppTheme.borderOf(context)),
                    ),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _supportSubTab = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _supportSubTab == 0
                                  ? AppTheme.surfaceOf(context)
                                  : Colors.transparent,
                              border: Border(
                                bottom: BorderSide(
                                  color: _supportSubTab == 0
                                      ? AppTheme.primaryColor
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.smart_toy_rounded,
                                  size: 16,
                                  color: _supportSubTab == 0
                                      ? (AppTheme.isDark(context)
                                          ? const Color(0xFF38BDF8)
                                          : AppTheme.primaryColor)
                                      : AppTheme.mutedOf(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'AquaBot AI Guide',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: _supportSubTab == 0
                                        ? (AppTheme.isDark(context)
                                            ? const Color(0xFF38BDF8)
                                            : AppTheme.primaryColor)
                                        : AppTheme.mutedOf(context),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            final auth = Provider.of<AuthProvider>(
                              context,
                              listen: false,
                            );
                            final custId = auth.currentUser?.id ?? 'customer';
                            RealtimeChatModal.show(
                              context,
                              initialConversationId: 'support_$custId',
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _supportSubTab == 1
                                  ? AppTheme.surfaceOf(context)
                                  : Colors.transparent,
                              border: Border(
                                bottom: BorderSide(
                                  color: _supportSubTab == 1
                                      ? AppTheme.primaryColor
                                      : Colors.transparent,
                                  width: 2.5,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.support_agent_rounded,
                                  size: 16,
                                  color: _supportSubTab == 1
                                      ? (AppTheme.isDark(context)
                                          ? const Color(0xFF38BDF8)
                                          : AppTheme.primaryColor)
                                      : AppTheme.mutedOf(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Message Station Admin',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: _supportSubTab == 1
                                        ? AppTheme.primaryColor
                                        : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                if (_supportSubTab == 0) ...[
                // Collapsible Quick Inquiry FAQ Accordion with Safe Bounded Height
                Container(
                  decoration: BoxDecoration(
                    color: AppTheme.subtleBgOf(context),
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      initiallyExpanded: false,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
                      childrenPadding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                      leading: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.quiz_rounded,
                          color: AppTheme.navyColor,
                          size: 18,
                        ),
                      ),
                      title: Text(
                        'Quick Inquiry Guide (FAQs)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                      subtitle: Text(
                        'Tap to browse 6 inquiry topics for instant answers',
                        style: TextStyle(
                          fontSize: 11,
                          color: AppTheme.mutedOf(context),
                        ),
                      ),
                      children: [
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: maxAccordionHeight,
                          ),
                          child: Scrollbar(
                            controller: _faqScrollController,
                            thumbVisibility: true,
                            child: SingleChildScrollView(
                              controller: _faqScrollController,
                              primary: false,
                              padding: const EdgeInsets.only(right: 6),
                              physics: const BouncingScrollPhysics(),
                              child: Column(
                                children: [
                                  _buildInquiryCategoryTile(
                                    title: '💧 Products & Pricing',
                                    color: const Color(0xFF0284C7),
                                    questions: [
                                      'What is the difference between Refill (₱30) and Complete Set (₱230)?',
                                      'Should I choose 5-Gallon Slim or 5-Gallon Round?',
                                      'What are all your water products and prices?',
                                    ],
                                  ),
                                  _buildInquiryCategoryTile(
                                    title: '🚚 Live Orders & Tracking',
                                    color: const Color(0xFF1D63B8),
                                    questions: [
                                      'Where is my order / delivery right now?',
                                      'How does the permanent GPS location pin work?',
                                      'What is the maximum quantity of jugs per order?',
                                    ],
                                  ),
                                  _buildInquiryCategoryTile(
                                    title: '💳 Payment & Checkout',
                                    color: const Color(0xFF0F2B5C),
                                    questions: [
                                      'How do I pay using GCash (Xendit)?',
                                      'What are the guidelines for Cash on Delivery (COD)?',
                                    ],
                                  ),
                                  _buildInquiryCategoryTile(
                                    title: '📍 Store Location & Hours',
                                    color: const Color(0xFF0369A1),
                                    questions: [
                                      'Where is JJAASS Water Market located and what are your store hours?',
                                      'What are the customer service hotlines?',
                                    ],
                                  ),
                                  _buildInquiryCategoryTile(
                                    title: '🛡️ Defect Swaps, Permits & Roles',
                                    color: const Color(0xFF7C3AED),
                                    questions: [
                                      'How do I report a damaged gallon with photo evidence and get a free swap?',
                                      'How can I verify your station sanitary & safety permits?',
                                      'What can Customer, Driver, and Admin roles do in the system?',
                                    ],
                                  ),
                                  _buildInquiryCategoryTile(
                                    title: '🇵🇭 Mga Tanong sa Filipino',
                                    color: const Color(0xFF0D9488),
                                    questions: [
                                      'Magkano po ang mga produkto ninyong tubig at ano ang pagkakaiba ng refill sa Complete Set?',
                                      'Nasaan na po ang aking order sa kasalukuyan?',
                                      'Paano po magbayad gamit ang GCash o Cash on Delivery?',
                                      'Paano po mag-ulat ng sirang galon at humiling ng libreng palit?',
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Scrollable Chat Message List with JJAASS Logo-Themed Bubbles
                Expanded(
                  child: ListView.builder(
                    controller: _chatScrollController,
                padding: const EdgeInsets.all(14.0),
                itemCount: _chatMessages.length,
                itemBuilder: (context, index) {
                  final msg = _chatMessages[index];
                  final isBot = msg['sender'] == 'AquaBot';
                  return Align(
                    alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
                    child: isBot
                        ? Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.85,
                            ),
                            decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(4),
                                topRight: Radius.circular(16),
                                bottomLeft: Radius.circular(16),
                                bottomRight: Radius.circular(16),
                              ),
                              border: Border.all(
                                color: const Color(0xFFBAE6FD),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF0284C7).withValues(alpha: 0.06),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.smart_toy_rounded,
                                      size: 13,
                                      color: AppTheme.primaryColor,
                                    ),
                                    const SizedBox(width: 5),
                                    const Text(
                                      'AquaBot',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  msg['message'] as String,
                                  style: TextStyle(
                                    color: AppTheme.headingOf(context),
                                    fontSize: 12.5,
                                    height: 1.4,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            constraints: BoxConstraints(
                              maxWidth: MediaQuery.of(context).size.width * 0.82,
                            ),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [AppTheme.primaryColor, AppTheme.navyColor],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.only(
                                topLeft: Radius.circular(16),
                                topRight: Radius.circular(4),
                                bottomLeft: Radius.circular(16),
                                bottomRight: Radius.circular(16),
                              ),
                            ),
                            child: Text(
                              msg['message'] as String,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                height: 1.35,
                              ),
                            ),
                          ),
                  );
                },
              ),
            ),

            // Chat Input Bar with Logo Colors
            Container(
              padding: const EdgeInsets.all(12.0),
              decoration: BoxDecoration(
                color: AppTheme.surfaceOf(context),
                border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(15),
                  bottomRight: Radius.circular(15),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _chatInputController,
                      onSubmitted: _sendSupportMessage,
                      style: TextStyle(color: AppTheme.textOf(context), fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Type your question here...',
                        hintStyle: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
                        prefixIcon: const Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 18,
                          color: AppTheme.primaryColor,
                        ),
                        filled: true,
                        fillColor: AppTheme.subtleBgOf(context),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.md),
                          borderSide: const BorderSide(color: AppTheme.primaryColor, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _sendSupportMessage(_chatInputController.text),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: Container(
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [AppTheme.primaryColor, AppTheme.navyColor],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.navyColor.withValues(alpha: 0.25),
                            blurRadius: 6,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.send_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Expanded(child: _buildStationAdminChatSection(isDark)),
          ],
        ],
      ),
    );
  },
),
);
}

  Widget _buildStationAdminChatSection(bool isDark) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          color: AppTheme.bgOf(context),
          child: Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 14, color: AppTheme.headingOf(context)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Direct chat channel with JJAASS Station Manager • Bacacay, Albay',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppTheme.mutedOf(context),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ChatActiveScope(
            child: AnimatedBuilder(
              animation: ChatService.instance,
              builder: (context, _) {
                final auth = Provider.of<AuthProvider>(context, listen: false);
                final custId = auth.currentUser?.id ?? 'customer';
                final messages = ChatService.instance.messages.where((m) {
                  if (m.conversationId.startsWith('direct_')) return false;
                  if (m.conversationId == 'support_$custId') return true;
                  final involvesCust =
                      m.senderId == custId || m.receiverId == custId;
                  final involvesAdmin =
                      m.senderRole == 'admin' || m.receiverRole == 'admin';
                  return involvesCust && involvesAdmin;
                }).toList()
                  ..sort((a, b) {
                    final cmp = a.createdAt.compareTo(b.createdAt);
                    return cmp != 0 ? cmp : a.id.compareTo(b.id);
                  });

              if (messages.isEmpty) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: const BoxDecoration(
                            color: Color(0xFFDBEAFE),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.support_agent_rounded,
                            size: 36,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Station Admin Support',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.headingOf(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Direct two-way chat with JJAASS Station Admin.\nSend a message below for order help, special requests, or gallon concerns.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.mutedOf(context),
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.builder(
                reverse: true,
                controller: _adminChatScrollController,
                padding: const EdgeInsets.all(14.0),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final msg = messages[messages.length - 1 - index];
                  final isMe =
                      msg.senderId == custId || msg.senderRole == 'customer';
                  return Align(
                    alignment:
                        isMe ? Alignment.centerRight : Alignment.centerLeft,
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      constraints: BoxConstraints(
                        maxWidth: MediaQuery.of(context).size.width * 0.82,
                      ),
                      decoration: BoxDecoration(
                        color: isMe
                            ? AppTheme.navyColor
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        border: Border.all(
                          color: isMe
                              ? AppTheme.navyColor
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: isMe
                            ? CrossAxisAlignment.end
                            : CrossAxisAlignment.start,
                        children: [
                          Text(
                            isMe ? 'You' : msg.senderName,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.bold,
                              color: isMe
                                  ? const Color(0xFF93C5FD)
                                  : AppTheme.primaryColor,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            msg.message,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: isMe
                                  ? Colors.white
                                  : const Color(0xFF0F172A),
                              height: 1.35,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
          ),
        ),
        // Station Admin Chat Input
        Container(
          padding: const EdgeInsets.all(12.0),
          decoration: BoxDecoration(
            color: AppTheme.surfaceOf(context),
            border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            borderRadius: BorderRadius.only(
              bottomLeft: Radius.circular(15),
              bottomRight: Radius.circular(15),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _adminChatInputController,
                  onSubmitted: _sendAdminChatMessage,
                  style: TextStyle(
                      color: AppTheme.textOf(context), fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Type message to Station Admin...',
                    hintStyle: TextStyle(
                        color: Color(0xFF94A3B8), fontSize: 12.5),
                    prefixIcon: Icon(
                      Icons.chat_bubble_outline_rounded,
                      size: 18,
                      color: AppTheme.headingOf(context),
                    ),
                    filled: true,
                    fillColor: AppTheme.subtleBgOf(context),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: Color(0xFFCBD5E1)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide:
                          const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      borderSide: const BorderSide(
                          color: AppTheme.navyColor, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () =>
                    _sendAdminChatMessage(_adminChatInputController.text),
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: Container(
                  padding: const EdgeInsets.all(11),
                  decoration: BoxDecoration(
                    color: AppTheme.navyColor,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.navyColor.withValues(alpha: 0.25),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: const Icon(
                    Icons.send_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInquiryCategoryTile({
    required String title,
    required Color color,
    required List<String> questions,
  }) {
    final isDark = AppTheme.isDark(context);
    final effectiveColor = (isDark && color.computeLuminance() < 0.2)
        ? const Color(0xFF60A5FA)
        : color;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: AppTheme.surfaceOf(context),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.borderOf(context)),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          visualDensity: VisualDensity.compact,
          tilePadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
          iconColor: effectiveColor,
          collapsedIconColor: AppTheme.mutedOf(context),
          title: Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: effectiveColor,
            ),
          ),
          children: questions.map((q) {
            return InkWell(
              onTap: () => _sendSupportMessage(q),
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 3),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: AppTheme.infoBgOf(context),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                  border: Border.all(color: AppTheme.borderOf(context)),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.help_outline_rounded,
                      size: 14,
                      color: isDark
                          ? const Color(0xFF38BDF8)
                          : AppTheme.primaryColor,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        q,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: AppTheme.primaryColor,
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  // TAB 6: SETTINGS
  Widget _buildSettingsTab(bool isDark) {
    final isSmall = MediaQuery.of(context).size.width < 600;
    final auth = Provider.of<AuthProvider>(context);
    final initial =
        (auth.currentUser?.name ?? 'C').substring(0, 1).toUpperCase();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isSmall ? 12.0 : 24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: isDark ? Colors.white10 : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in const [
                  (0, 'Profile & Photo', Icons.person_outline_rounded),
                  (1, 'Delivery Location', Icons.location_on_outlined),
                  (2, 'Account Security', Icons.lock_reset_rounded),
                ])
                  ChoiceChip(
                    avatar: Icon(
                      item.$3,
                      size: 16,
                      color: _selectedSettingsPage == item.$1
                          ? Colors.white
                          : (isDark ? Colors.white70 : AppTheme.navyColor),
                    ),
                    label: Text(item.$2),
                    selected: _selectedSettingsPage == item.$1,
                    selectedColor: AppTheme.navyColor,
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: _selectedSettingsPage == item.$1
                          ? Colors.white
                          : (isDark ? Colors.white70 : AppTheme.navyColor),
                    ),
                    onSelected: (_) =>
                        setState(() => _selectedSettingsPage = item.$1),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_selectedSettingsPage == 0) ...[
            Text(
              'Profile Photo & Information',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.headingOf(context),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20.0),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFCBD5E1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isCompact = constraints.maxWidth < 440;
                      final infoRow = Row(
                        children: [
                          ProfileAvatarView(
                            fallbackInitial: initial,
                            radius: 28,
                            onTap: () => showDialog<void>(
                              context: context,
                              builder: (_) => ProfilePhotoDialog(
                                fallbackInitial: initial,
                                isDark: isDark,
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Profile Photo',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : AppTheme.navyColor,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'Take a photo with camera or upload from gallery.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white60
                                        : Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                      final actionBtn = OutlinedButton.icon(
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => ProfilePhotoDialog(
                            fallbackInitial: initial,
                            isDark: isDark,
                          ),
                        ),
                        icon: const Icon(Icons.photo_camera_outlined, size: 16),
                        label: const Text('Change Photo'),
                      );
                      if (isCompact) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            infoRow,
                            const SizedBox(height: 12),
                            SizedBox(width: double.infinity, child: actionBtn),
                          ],
                        );
                      }
                      return Row(
                        children: [
                          Expanded(child: infoRow),
                          const SizedBox(width: 12),
                          actionBtn,
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _profileNameController,
                    style: TextStyle(color: AppTheme.headingOf(context)),
                    decoration: _boxedInputDecoration(label: 'Name'),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _profilePhoneController,
                    style: TextStyle(color: AppTheme.headingOf(context)),
                    decoration: _boxedInputDecoration(label: 'Phone Number'),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () async {
                      final newName = _profileNameController.text.trim();
                      final newPhone = _profilePhoneController.text.trim();
                      if (newName.isEmpty || newPhone.isEmpty) {
                        Helpers.showSnackBar(
                          context,
                          'Name and Phone Number cannot be empty.',
                          isError: true,
                        );
                        return;
                      }
                      setState(() {
                        _savedProfileName = newName;
                        _savedProfilePhone = newPhone;
                      });
                      final auth = Provider.of<AuthProvider>(
                        context,
                        listen: false,
                      );
                      await auth.updateProfile(name: newName, phone: newPhone);
                      if (!mounted) return;
                      Helpers.showSnackBar(
                        context,
                        'Profile information saved successfully!',
                      );
                    },
                    child: const Text('Save Changes'),
                  ),
                ],
              ),
            ),
          ] else if (_selectedSettingsPage == 1) ...[
            Text(
              'Permanent Delivery Location',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.headingOf(context),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Your permanent pinned location is used automatically across all orders without having to re-enter your address.',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 12),
            Container(
            padding: const EdgeInsets.all(16.0),
            decoration: BoxDecoration(
              color: isDark ? AppTheme.darkSurface : Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _pinnedLocation != null
                    ? const Color(0xFF86EFAC)
                    : (isDark ? Colors.white10 : const Color(0xFFCBD5E1)),
                width: 1.2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _pinnedLocation != null
                            ? const Color(0xFF22C55E).withValues(alpha: 0.15)
                            : AppTheme.primaryColor.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _pinnedLocation != null
                            ? Icons.location_on_rounded
                            : Icons.add_location_alt_rounded,
                        color: _pinnedLocation != null
                            ? const Color(0xFF16A34A)
                            : AppTheme.primaryColor,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _pinnedLocation != null
                                ? 'Exact Pin Location'
                                : 'No Location Pinned Yet',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _pinnedLocation != null
                                  ? const Color(0xFF15803D)
                                  : (isDark ? Colors.white : AppTheme.navyColor),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _pinnedLocation != null
                                ? 'Saved for fast 1-tap water delivery.'
                                : 'Pin your house/building on the map to enable fast 1-tap ordering.',
                            style: TextStyle(
                              fontSize: 12,
                              color: _pinnedLocation != null
                                  ? const Color(0xFF166534)
                                  : const Color(0xFF475569),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    ElevatedButton.icon(
                      onPressed: () async {
                        final result = await LocationPickerModal.show(
                          context,
                          initialLocation: _pinnedLocation,
                        );
                        if (result != null) {
                          await _updatePinnedLocation(result);
                          if (!mounted) return;
                          Helpers.showSnackBar(
                            context,
                            'Permanent delivery location saved successfully!',
                          );
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primaryColor,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      icon: Icon(
                        _pinnedLocation != null
                            ? Icons.edit_location_alt_rounded
                            : Icons.pin_drop_rounded,
                        size: 16,
                      ),
                      label: Text(
                        _pinnedLocation != null
                            ? 'Change Permanent Pin'
                            : 'Set Permanent Pin',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (_pinnedLocation != null)
                      OutlinedButton.icon(
                        onPressed: () async {
                          await _clearPinnedLocation();
                          if (!mounted) return;
                          Helpers.showSnackBar(
                            context,
                            'Saved permanent location cleared.',
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade600,
                          side: BorderSide(color: Colors.red.shade300),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 16,
                        ),
                        label: const Text(
                          'Clear Pin',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          ] else ...[
            Text(
              'Account Security',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppTheme.headingOf(context),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20.0),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white10 : const Color(0xFFCBD5E1),
                ),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isCompact = constraints.maxWidth < 460;
                  final infoRow = Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.primaryColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: const Icon(
                          Icons.lock_reset_rounded,
                          color: AppTheme.primaryColor,
                          size: 24,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Password Management',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: isDark
                                    ? Colors.white
                                    : AppTheme.navyColor,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Update your password securely (allowed once every 30 days).',
                              style: TextStyle(
                                fontSize: 12,
                                color: isDark
                                    ? Colors.white60
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                  final actionBtn = ElevatedButton.icon(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => ChangePasswordDialog(isDark: isDark),
                    ),
                    icon: const Icon(Icons.lock_outline_rounded, size: 16),
                    label: const Text('Change Password'),
                  );
                  if (isCompact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        infoRow,
                        const SizedBox(height: 14),
                        SizedBox(width: double.infinity, child: actionBtn),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: infoRow),
                      const SizedBox(width: 12),
                      actionBtn,
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            const AppearanceSettingsCard(),
          ],
        ],
      ),
    );
  }

  Widget _buildActiveDeliveryTracker(OrderModel activeDelivery, bool isDark) {
    int currentStep = 0;
    switch (activeDelivery.orderStatus) {
      case OrderStatus.pending:
        currentStep = 0;
        break;
      case OrderStatus.confirmed:
        currentStep = 1;
        break;
      case OrderStatus.assigned:
        currentStep = 2;
        break;
      case OrderStatus.onDelivery:
        currentStep = 3;
        break;
      case OrderStatus.completed:
        currentStep = 4;
        break;
      case OrderStatus.cancelled:
        currentStep = -1;
        break;
    }

    final steps = [
      {'title': 'Pending', 'icon': Icons.schedule_rounded},
      {'title': 'Preparing', 'icon': Icons.local_drink_rounded},
      {'title': 'Assigned', 'icon': Icons.inventory_2_rounded},
      {'title': 'On Delivery', 'icon': Icons.two_wheeler_rounded},
      {'title': 'Delivered', 'icon': Icons.check_circle_rounded},
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 4),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFCBD5E1),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        color: Color(0xFF10B981),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Live Order #${activeDelivery.id.replaceAll(RegExp(r"^#+"), "")}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: AppTheme.headingOf(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Builder(
                builder: (_) {
                  final Color pillBg;
                  final Color pillText;
                  switch (activeDelivery.orderStatus) {
                    case OrderStatus.pending:
                      pillBg = AppTheme.warningBgOf(context);
                      pillText = AppTheme.warningTextOf(context);
                      break;
                    case OrderStatus.confirmed:
                      pillBg = AppTheme.purpleBgOf(context);
                      pillText = AppTheme.purpleTextOf(context);
                      break;
                    case OrderStatus.assigned:
                    case OrderStatus.onDelivery:
                      pillBg = AppTheme.infoBgOf(context);
                      pillText = AppTheme.infoTextOf(context);
                      break;
                    case OrderStatus.completed:
                      pillBg = AppTheme.successBgOf(context);
                      pillText = AppTheme.successTextOf(context);
                      break;
                    case OrderStatus.cancelled:
                      pillBg = AppTheme.dangerBgOf(context);
                      pillText = AppTheme.dangerTextOf(context);
                      break;
                  }
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: pillBg,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(
                        color: pillText.withValues(alpha: 0.30),
                      ),
                    ),
                    child: Text(
                      activeDelivery.orderStatus == OrderStatus.confirmed
                          ? 'Preparing'
                          : activeDelivery.orderStatus.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: pillText,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 5-stage progress tracker: Pending -> Preparing -> Assigned -> On Delivery -> Delivered
          Row(
            children: List.generate(steps.length, (idx) {
              final step = steps[idx];
              final isDone = currentStep > idx;
              final isCurrent = currentStep == idx;
              final doneColor = isDark
                  ? const Color(0xFF10B981)
                  : const Color(0xFF059669);
              final currentColor = isDark
                  ? const Color(0xFF3B82F6)
                  : const Color(0xFF1D63B8);
              final color = isDone
                  ? doneColor
                  : (isCurrent ? currentColor : AppTheme.mutedOf(context));

              return Expanded(
                child: Column(
                  children: [
                    Row(
                      children: [
                        if (idx > 0)
                          Expanded(
                            child: Container(
                              height: 3,
                              color: isDone || isCurrent
                                  ? doneColor
                                  : AppTheme.borderSubtleOf(context),
                            ),
                          ),
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: isDone || isCurrent
                                ? color
                                : AppTheme.subtleBgOf(context),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDone || isCurrent
                                  ? color
                                  : AppTheme.borderOf(context),
                              width: 1.5,
                            ),
                          ),
                          child: Icon(
                            isDone ? Icons.check_rounded : (step['icon'] as IconData),
                            color: isDone || isCurrent
                                ? Colors.white
                                : AppTheme.textOf(context),
                            size: 13,
                          ),
                        ),
                        if (idx < steps.length - 1)
                          Expanded(
                            child: Container(
                              height: 3,
                              color: isDone
                                  ? doneColor
                                  : AppTheme.borderSubtleOf(context),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      step['title'] as String,
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: isCurrent || isDone
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: isCurrent
                            ? AppTheme.infoTextOf(context)
                            : (isDone
                                  ? AppTheme.successTextOf(context)
                                  : AppTheme.textOf(context)),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 14),

          if ((activeDelivery.driverId ?? '').isNotEmpty &&
              (activeDelivery.orderStatus == OrderStatus.assigned ||
                  activeDelivery.orderStatus == OrderStatus.onDelivery))
            LiveRiderTrackerCard(order: activeDelivery)
          else ...[
            // Pre-dispatch map view before rider assignment
            Container(
            height: 390,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBD5E1)),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: GoogleMapWidget(
                destinationLat: activeDelivery.latitude,
                destinationLng: activeDelivery.longitude,
                destinationAddress: activeDelivery.deliveryAddress,
                customerName: activeDelivery.customerName,
                customerPhone: activeDelivery.customerPhone,
                driverName: activeDelivery.driverName,
                itemsSummary: activeDelivery.itemsSummary,
                statusTitle: activeDelivery.orderStatus == OrderStatus.pending
                    ? 'Order pending'
                    : (activeDelivery.orderStatus == OrderStatus.confirmed
                        ? 'Preparing your order'
                        : (activeDelivery.orderStatus == OrderStatus.assigned
                            ? 'Rider assigned'
                            : 'On the way')),
                isDriverView: false,
                orderId: activeDelivery.id,
                onChatTap: () {
                  RealtimeChatModal.show(
                    context,
                    initialConversationId: 'order_${activeDelivery.id}',
                    initialOrderId: activeDelivery.id,
                  );
                },
                onHelpTap: () {
                  setState(() {
                    _selectedTab = 4;
                    _activeSidebarMenu = 4;
                  });
                },
              ),
            ),
          ),
          ],
        ],
      ),
    );
  }
}

class _SidebarItemTile extends StatefulWidget {
  final IconData icon;
  final String title;
  final bool isSelected;
  final VoidCallback onTap;
  final Color? textColor;

  const _SidebarItemTile({
    required this.icon,
    required this.title,
    required this.isSelected,
    required this.onTap,
    this.textColor,
  });

  @override
  State<_SidebarItemTile> createState() => _SidebarItemTileState();
}

class _SidebarItemTileState extends State<_SidebarItemTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final bool active = widget.isSelected;
    final bool highlighted = active || _isHovered;
    final bool isDark = AppTheme.isDark(context);

    Color backgroundColor;
    Color contentColor;
    if (active) {
      backgroundColor = isDark ? const Color(0xFF2563EB) : AppTheme.navyColor;
      contentColor = Colors.white;
    } else if (_isHovered) {
      backgroundColor =
          isDark ? AppTheme.darkSurfaceElevated : const Color(0xFFE0ECFF);
      contentColor =
          widget.textColor ?? (isDark ? Colors.white : AppTheme.navyColor);
    } else {
      backgroundColor = Colors.transparent;
      contentColor = widget.textColor ??
          (isDark ? AppTheme.darkBodyText : const Color(0xFF334155));
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        margin: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 2.0),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: (!active && _isHovered)
              ? Border.all(
                  color: AppTheme.primaryColor.withValues(alpha: 0.25),
                  width: 1,
                )
              : null,
        ),
        child: ListTile(
          onTap: widget.onTap,
          hoverColor: Colors.transparent,
          dense: true,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          leading: Icon(widget.icon, size: 20, color: contentColor),
          title: Text(
            widget.title,
            style: TextStyle(
              fontSize: 13,
              fontWeight: highlighted ? FontWeight.w800 : FontWeight.w500,
              color: contentColor,
            ),
          ),
        ),
      ),
    );
  }
}