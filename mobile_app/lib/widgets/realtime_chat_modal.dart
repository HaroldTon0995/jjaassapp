import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/helpers.dart';
import '../models/chat_message_model.dart';
import '../providers/auth_provider.dart';
import '../providers/order_provider.dart';
import '../services/chat_service.dart';

/// Keeps ChatService fast-polling and Realtime connected while an inline chat view is mounted.
class ChatActiveScope extends StatefulWidget {
  final Widget child;
  const ChatActiveScope({super.key, required this.child});

  @override
  State<ChatActiveScope> createState() => _ChatActiveScopeState();
}

class _ChatActiveScopeState extends State<ChatActiveScope> {
  @override
  void initState() {
    super.initState();
    ChatService.instance.setActiveChatOpen(true);
  }

  @override
  void dispose() {
    ChatService.instance.setActiveChatOpen(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class RealtimeChatModal extends StatefulWidget {
  final String? initialConversationId;
  final String? initialOrderId;

  const RealtimeChatModal({
    super.key,
    this.initialConversationId,
    this.initialOrderId,
  });

  static void show(
    BuildContext context, {
    String? initialConversationId,
    String? initialOrderId,
  }) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => RealtimeChatModal(
        initialConversationId: initialConversationId,
        initialOrderId: initialOrderId,
      ),
    );
  }

  @override
  State<RealtimeChatModal> createState() => _RealtimeChatModalState();
}

class _RealtimeChatModalState extends State<RealtimeChatModal> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  late String _currentConversationId;
  String? _currentOrderId;
  String? _currentPartnerId;
  String _currentPartnerName = 'Station Admin';
  String _currentPartnerRole = 'admin';
  bool _isSelectionMode = false;
  final Set<String> _selectedMessageIds = {};

  static String _directConversationId(String customerId, String driverId) =>
      'direct_${customerId.trim()}_${driverId.trim()}';

  static String _formatChatDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day.toString().padLeft(2, '0')}, ${dt.year} $h:$m $ap';
  }

  static String _formatShortDate(DateTime dt) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${months[dt.month - 1]} ${dt.day}';
  }

  @override
  void initState() {
    super.initState();
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final userId = user?.id ?? 'customer';
    ChatService.instance.init(userId: userId, role: user?.role.name);
    ChatService.instance.setActiveChatOpen(true);

    if (widget.initialConversationId != null &&
        widget.initialConversationId!.isNotEmpty) {
      _currentConversationId = widget.initialConversationId!;
      _currentOrderId = widget.initialOrderId;
      if (_currentOrderId != null) {
        final orderProvider = Provider.of<OrderProvider>(context, listen: false);
        final matched = orderProvider.orders
            .where((o) => o.id == _currentOrderId)
            .toList();
        if (matched.isNotEmpty) {
          final order = matched.first;
          final role = user?.role.name ?? 'customer';
          final driverId = (order.driverId ?? '').trim();
          if (driverId.isNotEmpty && order.customerId.trim().isNotEmpty) {
            _currentConversationId =
                _directConversationId(order.customerId, driverId);
          }
          if (role == 'driver') {
            _currentPartnerName = order.customerName;
            _currentPartnerRole = 'customer';
            _currentPartnerId = order.customerId;
          } else {
            _currentPartnerName =
                (order.driverName != null && order.driverName!.isNotEmpty)
                    ? order.driverName!
                    : 'Assigned Rider';
            _currentPartnerRole = 'driver';
            _currentPartnerId = driverId.isNotEmpty ? driverId : null;
          }
        }
      }
    } else {
      _currentConversationId = 'support_$userId';
      _currentPartnerName = 'Station Admin';
      _currentPartnerRole = 'admin';
      _currentPartnerId = 'admin';
    }

    _markRead();
  }

  @override
  void dispose() {
    ChatService.instance.setActiveChatOpen(false);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _markRead() {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final role = auth.currentUser?.role.name ?? 'customer';
    ChatService.instance.markConversationAsRead(_currentConversationId, role);
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          0.0,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage() async {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    final auth = Provider.of<AuthProvider>(context, listen: false);
    final user = auth.currentUser;
    final senderId = user?.id ?? 'usr_${DateTime.now().millisecondsSinceEpoch}';
    final senderName = user?.name ?? 'Customer';
    final senderRole = user?.role.name ?? 'customer';

    _textController.clear();

    await ChatService.instance.sendMessage(
      conversationId: _currentConversationId,
      orderId: _currentOrderId,
      senderId: senderId,
      senderName: senderName,
      senderRole: senderRole,
      receiverId: _currentPartnerRole == 'admin'
          ? 'admin'
          : _currentPartnerId,
      receiverName: _currentPartnerName,
      receiverRole: _currentPartnerRole,
      text: text,
    );

    _scrollToBottom();
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final orderProvider = Provider.of<OrderProvider>(context);
    final user = auth.currentUser;
    final userRole = user?.role.name ?? 'customer';
    final userId = user?.id ?? '';

    // Collect available channels for this user:
    // 1. Station Admin Support channel (persistent general desk)
    // 2. Order channels (Active or Completed for recordkeeping)
    final channels = <Map<String, dynamic>>[];

    // Support Desk Channel
    channels.add({
      'id': 'support_$userId',
      'title': userRole == 'driver'
          ? 'Station Dispatch Desk'
          : 'Station Admin Support',
      'partnerName': 'Station Admin',
      'partnerRole': 'admin',
      'orderId': null,
      'isOrder': false,
      'isDone': false,
    });

    final seenDirectIds = <String>{};

    if (userRole == 'customer') {
      final customerOrders = orderProvider.orders.where((o) {
        return (o.customerId == userId || o.customerName == user?.name);
      }).toList();

      for (var o in customerOrders) {
        final driverId = (o.driverId ?? '').trim();
        final rawDriverName = (o.driverName ?? '').trim();
        final lowerDriver = rawDriverName.toLowerCase();
        final isWalkInPlaceholder =
            lowerDriver.contains('not needed') ||
            lowerDriver.contains('walk-in') ||
            lowerDriver.contains('walk in') ||
            lowerDriver == 'pickup' ||
            lowerDriver == 'n/a' ||
            lowerDriver == 'none' ||
            lowerDriver == 'unassigned';
        if (isWalkInPlaceholder) continue;
        final driverLabel = rawDriverName.isNotEmpty
            ? rawDriverName
            : 'Assigned Driver';
        if (driverId.isEmpty && rawDriverName.isEmpty) {
          continue;
        }
        final convoId = driverId.isNotEmpty
            ? _directConversationId(userId, driverId)
            : 'direct_${userId}_${driverLabel.toLowerCase().replaceAll(' ', '_')}';
        if (!seenDirectIds.add(convoId)) continue;
        channels.add({
          'id': convoId,
          'title': driverLabel,
          'partnerId': driverId,
          'partnerName': driverLabel,
          'partnerRole': 'driver',
          'orderId': o.id,
          'isOrder': true,
          'isDone': false,
        });
      }
    } else if (userRole == 'driver') {
      final assignedJobs = orderProvider.orders.where((o) {
        return (o.driverId == userId || o.driverName == user?.name);
      }).toList();

      for (var o in assignedJobs) {
        final custId = o.customerId.trim();
        final convoId = custId.isNotEmpty
            ? _directConversationId(custId, userId)
            : 'direct_${o.customerName.toLowerCase().replaceAll(' ', '_')}_$userId';
        if (!seenDirectIds.add(convoId)) continue;
        channels.add({
          'id': convoId,
          'title': o.customerName,
          'partnerId': custId,
          'partnerName': o.customerName,
          'partnerRole': 'customer',
          'orderId': o.id,
          'isOrder': true,
          'isDone': false,
        });
      }
    }

    // Unified direct threads stay open across orders

    final isNarrow = MediaQuery.of(context).size.width < 600;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: EdgeInsets.symmetric(
        horizontal: isNarrow ? 12 : 36,
        vertical: isNarrow ? 16 : 28,
      ),
      child: Container(
        width: 720,
        height: 600,
        decoration: BoxDecoration(
          color: AppTheme.surfaceOf(context),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            // Top Header
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                color: AppTheme.navyColor,
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.mark_chat_unread_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _currentPartnerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFF10B981),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: ListenableBuilder(
                                listenable: ChatService.instance,
                                builder: (context, _) {
                                  final msgs = ChatService.instance
                                      .getConversationMessages(
                                          _currentConversationId);
                                  final subtitle = msgs.isNotEmpty
                                      ? 'Last chat: ${_formatChatDate(msgs.last.createdAt)}'
                                      : (_currentPartnerRole == 'admin'
                                          ? 'Station Live Direct Channel'
                                          : 'Direct Message History');
                                  return Text(
                                    subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Color(0xFF93C5FD),
                                      fontSize: 11,
                                    ),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_isSelectionMode) ...[
                    IconButton(
                      tooltip: 'Delete Selected (${_selectedMessageIds.length})',
                      onPressed: _selectedMessageIds.isEmpty
                          ? null
                          : () => _confirmDeleteSelected(context),
                      icon: const Icon(Icons.delete_rounded,
                          color: Colors.redAccent),
                    ),
                    IconButton(
                      tooltip: 'Cancel Selection',
                      onPressed: () => setState(() {
                        _isSelectionMode = false;
                        _selectedMessageIds.clear();
                      }),
                      icon: const Icon(Icons.deselect_rounded,
                          color: Colors.white),
                    ),
                  ] else ...[
                    IconButton(
                      tooltip: 'Select Messages',
                      onPressed: () => setState(() => _isSelectionMode = true),
                      icon: const Icon(Icons.checklist_rounded,
                          color: Colors.white),
                    ),
                    IconButton(
                      tooltip: 'Delete All Messages',
                      onPressed: () => _confirmDeleteAll(context),
                      icon: const Icon(Icons.delete_sweep_rounded,
                          color: Colors.white),
                    ),
                  ],
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    tooltip: 'Close',
                  ),
                ],
              ),
            ),

            // Channel Selector Tabs
            if (channels.length > 1)
              Container(
                height: 44,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: AppTheme.bgOf(context),
                  border: Border(bottom: BorderSide(color: Color(0xFFCBD5E1))),
                ),
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: channels.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final ch = channels[i];
                    final isSelected = _currentConversationId == ch['id'];

                    return ChoiceChip(
                      label: ListenableBuilder(
                        listenable: ChatService.instance,
                        builder: (context, _) {
                          final msgs = ChatService.instance
                              .getConversationMessages(ch['id'] as String);
                          final dateTag = msgs.isNotEmpty
                              ? ' • ${_formatShortDate(msgs.last.createdAt)}'
                              : '';
                          return Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                ch['isOrder'] == true
                                    ? Icons.person_rounded
                                    : Icons.support_agent_rounded,
                                size: 14,
                                color: isSelected
                                    ? Colors.white
                                    : AppTheme.headingOf(context),
                              ),
                              const SizedBox(width: 5),
                              Text('${ch['title']}$dateTag'),
                            ],
                          );
                        },
                      ),
                      selected: isSelected,
                      selectedColor: AppTheme.primaryColor,
                      backgroundColor: AppTheme.surfaceElevatedOf(context),
                      side: BorderSide(color: AppTheme.borderOf(context)),
                      labelStyle: TextStyle(
                        color:
                            isSelected ? Colors.white : AppTheme.textOf(context),
                        fontWeight: FontWeight.bold,
                        fontSize: 11.5,
                      ),
                      onSelected: (val) {
                        setState(() {
                          _currentConversationId = ch['id'] as String;
                          _currentPartnerName = ch['partnerName'] as String;
                          _currentPartnerRole = ch['partnerRole'] as String;
                          _currentPartnerId = ch['partnerId'] as String?;
                          _currentOrderId = ch['orderId'] as String?;
                          _isSelectionMode = false;
                          _selectedMessageIds.clear();
                        });
                        _markRead();
                      },
                    );
                  },
                ),
              ),

            // Sync Error Banner
            ListenableBuilder(
              listenable: ChatService.instance,
              builder: (context, _) {
                if (!ChatService.instance.hasSyncError) {
                  return const SizedBox.shrink();
                }
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wifi_off_rounded,
                        size: 14,
                        color: Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 6),
                      const Expanded(
                        child: Text(
                          'Connection issue syncing messages.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Color(0xFF991B1B),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            ChatService.instance.refreshMessages(),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Retry',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // Message Stream Area
            Expanded(
              child: ListenableBuilder(
                listenable: ChatService.instance,
                builder: (context, _) {
                  final messages = ChatService.instance
                      .getConversationMessages(_currentConversationId);

                  if (messages.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.chat_bubble_outline_rounded,
                            size: 48,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No messages in this channel yet.',
                            style: TextStyle(
                              color: AppTheme.mutedOf(context),
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Say hi to start the conversation!',
                            style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final hasOlder = ChatService.instance.hasMoreOlder;
                  final loadingOlder = ChatService.instance.isLoadingOlder;
                  final totalItems = messages.length + (hasOlder ? 1 : 0);

                  return ListView.builder(
                    reverse: true,
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    itemCount: totalItems,
                    itemBuilder: (context, i) {
                      if (hasOlder && i == messages.length) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Center(
                            child: TextButton.icon(
                              onPressed: loadingOlder
                                  ? null
                                  : () =>
                                      ChatService.instance.loadOlderMessages(),
                              icon: loadingOlder
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.history_rounded, size: 16),
                              label: Text(
                                loadingOlder
                                    ? 'Loading older messages...'
                                    : 'Load older messages',
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                          ),
                        );
                      }
                      final msg = messages[messages.length - 1 - i];
                      final bool isMe = msg.senderId == userId ||
                          (msg.senderRole == userRole &&
                              msg.senderName == (user?.name ?? ''));

                      return _buildMessageBubble(msg, isMe);
                    },
                  );
                },
              ),
            ),

            // Bottom Typing Bar
            Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.subtleBgOf(context),
                  border: Border(
                    top: BorderSide(color: AppTheme.borderOf(context)),
                  ),
                  borderRadius:
                      const BorderRadius.vertical(bottom: Radius.circular(16)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceOf(context),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: AppTheme.borderOf(context)),
                        ),
                        child: TextField(
                          controller: _textController,
                          onSubmitted: (_) => _sendMessage(),
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.textOf(context),
                          ),
                          decoration: InputDecoration(
                            hintText:
                                'Type your message to $_currentPartnerName...',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: AppTheme.mutedOf(context),
                            ),
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            border: InputBorder.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      decoration: const BoxDecoration(
                        color: AppTheme.primaryColor,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        onPressed: _sendMessage,
                        icon: const Icon(
                          Icons.send_rounded,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ChatMessageModel msg, bool isMe) {
    final timeStr = _formatChatDate(msg.createdAt);
    final isSelected = _selectedMessageIds.contains(msg.id);

    return GestureDetector(
      onLongPress: () {
        setState(() {
          _isSelectionMode = true;
          _selectedMessageIds.add(msg.id);
        });
      },
      onTap: _isSelectionMode
          ? () {
              setState(() {
                if (isSelected) {
                  _selectedMessageIds.remove(msg.id);
                } else {
                  _selectedMessageIds.add(msg.id);
                }
              });
            }
          : null,
      child: Align(
        alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (_isSelectionMode)
              Checkbox(
                value: isSelected,
                onChanged: (checked) {
                  setState(() {
                    if (checked == true) {
                      _selectedMessageIds.add(msg.id);
                    } else {
                      _selectedMessageIds.remove(msg.id);
                    }
                  });
                },
              ),
            Flexible(
              child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? (AppTheme.isDark(context)
                  ? const Color(0xFF1E3A8A)
                  : const Color(0xFFDBEAFE))
              : (isMe
                  ? AppTheme.primaryColor
                  : AppTheme.surfaceElevatedOf(context)),
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(14),
            topRight: const Radius.circular(14),
            bottomLeft:
                isMe ? const Radius.circular(14) : const Radius.circular(2),
            bottomRight:
                isMe ? const Radius.circular(2) : const Radius.circular(14),
          ),
          border: isSelected
              ? Border.all(color: AppTheme.primaryColor, width: 1.5)
              : (isMe ? null : Border.all(color: AppTheme.borderOf(context))),
        ),
        child: Column(
          crossAxisAlignment:
              isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  isMe ? 'You' : msg.senderName,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isMe ? Colors.white70 : AppTheme.headingOf(context),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: isMe
                        ? Colors.white24
                        : (msg.senderRole == 'admin'
                            ? Colors.purple.withValues(alpha: 0.15)
                            : (msg.senderRole == 'driver'
                                ? Colors.orange.withValues(alpha: 0.15)
                                : Colors.blue.withValues(alpha: 0.15))),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    msg.senderRole.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isMe
                          ? Colors.white
                          : (msg.senderRole == 'admin'
                              ? (AppTheme.isDark(context)
                                  ? Colors.purple.shade200
                                  : Colors.purple)
                              : (msg.senderRole == 'driver'
                                  ? (AppTheme.isDark(context)
                                      ? Colors.orange.shade300
                                      : Colors.orange.shade800)
                                  : (AppTheme.isDark(context)
                                      ? Colors.lightBlue.shade300
                                      : Colors.blue.shade800))),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              msg.message,
              style: TextStyle(
                fontSize: 12.5,
                color: isMe ? Colors.white : AppTheme.textOf(context),
                height: 1.35,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  timeStr,
                  style: TextStyle(
                    fontSize: 11,
                    color: isSelected
                        ? (AppTheme.isDark(context)
                            ? Colors.white70
                            : const Color(0xFF475569))
                        : (isMe ? Colors.white60 : AppTheme.mutedOf(context)),
                  ),
                ),
                if (isMe && msg.sendStatus == ChatSendStatus.sending) ...[
                  const SizedBox(width: 6),
                  Text(
                    'Sending...',
                    style: TextStyle(
                      fontSize: 11,
                      fontStyle: FontStyle.italic,
                      color: isSelected
                          ? (AppTheme.isDark(context)
                              ? Colors.white70
                              : const Color(0xFF475569))
                          : Colors.white70,
                    ),
                  ),
                ],
              ],
            ),
            if (isMe && msg.sendStatus == ChatSendStatus.failed)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: InkWell(
                  onTap: () => ChatService.instance.retryMessage(msg.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEE2E2),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 12,
                          color: Color(0xFFDC2626),
                        ),
                        SizedBox(width: 4),
                        Text(
                          'Failed to send • Tap to retry',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFDC2626),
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
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteSelected(BuildContext context) async {
    final count = _selectedMessageIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('System Warning', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete $count selected message(s)? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await ChatService.instance
        .deleteMessagesByIds(_selectedMessageIds.toList());
    if (!mounted) return;
    setState(() {
      _isSelectionMode = false;
      _selectedMessageIds.clear();
    });
    Helpers.showSnackBar(
      this.context,
      ok ? 'Selected messages deleted.' : 'Could not delete messages.',
      isError: !ok,
    );
  }

  Future<void> _confirmDeleteAll(BuildContext context) async {
    final msgs =
        ChatService.instance.getConversationMessages(_currentConversationId);
    if (msgs.isEmpty) {
      Helpers.showSnackBar(context, 'No messages to delete.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red),
            SizedBox(width: 8),
            Text('System Warning', style: TextStyle(fontSize: 16)),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete ALL messages with $_currentPartnerName? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final ok = await ChatService.instance
        .deleteConversationMessages(_currentConversationId);
    if (!mounted) return;
    Helpers.showSnackBar(
      this.context,
      ok ? 'All messages deleted.' : 'Could not delete conversation.',
      isError: !ok,
    );
  }
}