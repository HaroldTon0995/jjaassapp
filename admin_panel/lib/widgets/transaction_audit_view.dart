import 'package:flutter/material.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/helpers.dart';
import '../services/transaction_audit_service.dart';

class TransactionAuditView extends StatefulWidget {
  final bool isDark;

  const TransactionAuditView({super.key, required this.isDark});

  @override
  State<TransactionAuditView> createState() => _TransactionAuditViewState();
}

class _TransactionAuditViewState extends State<TransactionAuditView> {
  TransactionAuditPeriod _period = TransactionAuditPeriod.day;
  DateTime _anchorDate = DateTime.now();
  String _actionFilter = 'ALL';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  bool _isLoading = true;
  String? _errorMessage;
  List<TransactionAuditLog> _logs = const [];

  static const Map<String, String> _actionFilters = {
    'ALL': 'All Events',
    'ORDER_PLACED': 'Order Placed',
    'STATUS_CHANGED': 'Status Changed',
    'PAYMENT_UPDATED': 'Payment Updated',
    'DRIVER_ASSIGNED': 'Driver Assigned',
    'UNSUCCESSFUL_DELIVERY': 'Unsuccessful',
    'ORDER_CANCELLED': 'Cancelled',
    'ORDER_DELETED': 'Deleted',
  };

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadLogs() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    final range = TransactionAuditService.computeRange(_period, _anchorDate);
    try {
      final fetched = await TransactionAuditService.fetchLogs(
        start: range.start,
        end: range.end,
        actionFilter: _actionFilter,
      );
      if (!mounted) return;
      setState(() {
        _logs = fetched;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('TransactionAuditView load error: $e');
      if (!mounted) return;
      setState(() {
        _errorMessage = Helpers.toSystemMessage(
          e,
          fallback:
              'Unable to load transaction audit records right now. Please refresh and try again.',
        );
        _isLoading = false;
      });
    }
  }

  List<TransactionAuditLog> get _filteredLogs {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return _logs;
    return _logs.where((l) {
      return l.orderId.toLowerCase().contains(q) ||
          (l.txnId ?? '').toLowerCase().contains(q) ||
          l.customerName.toLowerCase().contains(q) ||
          l.actorName.toLowerCase().contains(q) ||
          (l.driverName ?? '').toLowerCase().contains(q) ||
          l.changeSummary.toLowerCase().contains(q);
    }).toList();
  }

  Color _actionColor(String action) {
    switch (action) {
      case 'ORDER_PLACED':
        return const Color(0xFF0284C7);
      case 'PAYMENT_UPDATED':
        return const Color(0xFF10B981);
      case 'DRIVER_ASSIGNED':
        return const Color(0xFF6366F1);
      case 'UNSUCCESSFUL_DELIVERY':
        return const Color(0xFFEA580C);
      case 'ORDER_CANCELLED':
        return const Color(0xFFF59E0B);
      case 'ORDER_DELETED':
        return const Color(0xFFEF4444);
      case 'STATUS_CHANGED':
      default:
        return AppTheme.navyColor;
    }
  }

  IconData _actionIcon(String action) {
    switch (action) {
      case 'ORDER_PLACED':
        return Icons.add_shopping_cart_rounded;
      case 'PAYMENT_UPDATED':
        return Icons.payments_rounded;
      case 'DRIVER_ASSIGNED':
        return Icons.local_shipping_rounded;
      case 'UNSUCCESSFUL_DELIVERY':
        return Icons.report_problem_outlined;
      case 'ORDER_CANCELLED':
        return Icons.cancel_outlined;
      case 'ORDER_DELETED':
        return Icons.delete_forever_rounded;
      case 'STATUS_CHANGED':
      default:
        return Icons.sync_alt_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final range = TransactionAuditService.computeRange(_period, _anchorDate);
    final filtered = _filteredLogs;

    final placedCount =
        filtered.where((l) => l.action == 'ORDER_PLACED').length;
    final paidCount = filtered
        .where(
          (l) =>
              l.action == 'PAYMENT_UPDATED' &&
              (l.newPaymentStatus ?? '').toLowerCase() == 'paid',
        )
        .length;
    final cancelDeleteCount = filtered
        .where(
          (l) =>
              l.action == 'UNSUCCESSFUL_DELIVERY' ||
              l.action == 'ORDER_CANCELLED' ||
              l.action == 'ORDER_DELETED',
        )
        .length;
    final uniqueOrderAmounts = <String, double>{};
    for (final l in filtered) {
      uniqueOrderAmounts[l.orderId] = l.amount;
    }
    final auditedVolume =
        uniqueOrderAmounts.values.fold<double>(0.0, (a, b) => a + b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header + Date Navigation + Actions
        Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Transaction Audit Log',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 4),
                Text(
                  'Immutable history of stored transactions for ${range.label}',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white60 : const Color(0xFF475569),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Previous period',
                  onPressed: () {
                    setState(() {
                      _anchorDate = TransactionAuditService.shiftAnchor(
                        _period,
                        _anchorDate,
                        -1,
                      );
                    });
                    _loadLogs();
                  },
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _anchorDate.isAfter(DateTime.now())
                          ? DateTime.now()
                          : _anchorDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setState(() => _anchorDate = picked);
                      _loadLogs();
                    }
                  },
                  icon: const Icon(Icons.calendar_today_rounded, size: 14),
                  label: Text(range.label),
                ),
                IconButton(
                  tooltip: 'Next period',
                  onPressed: () {
                    setState(() {
                      _anchorDate = TransactionAuditService.shiftAnchor(
                        _period,
                        _anchorDate,
                        1,
                      );
                    });
                    _loadLogs();
                  },
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                OutlinedButton.icon(
                  onPressed: _isLoading ? null : _loadLogs,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Refresh'),
                ),
                ElevatedButton.icon(
                  onPressed: filtered.isEmpty
                      ? null
                      : () async {
                          await TransactionAuditService.exportCsv(
                            logs: filtered,
                            periodLabel: range.label,
                          );
                        },
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Export CSV'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF10B981),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),

        // Day / Week / Month / Year Period Switcher
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? Colors.white10 : Colors.grey.shade100,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              for (final entry in const [
                (TransactionAuditPeriod.day, 'Day'),
                (TransactionAuditPeriod.week, 'Week'),
                (TransactionAuditPeriod.month, 'Month'),
                (TransactionAuditPeriod.year, 'Year'),
              ])
                Expanded(
                  child: InkWell(
                    onTap: () {
                      setState(() => _period = entry.$1);
                      _loadLogs();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: _period == entry.$1
                            ? (isDark ? AppTheme.primaryColor : Colors.white)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: _period == entry.$1 && !isDark
                            ? [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 4,
                                  offset: const Offset(0, 1),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        entry.$2,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: _period == entry.$1
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: _period == entry.$1
                              ? (isDark ? Colors.white : AppTheme.navyColor)
                              : (isDark ? Colors.white60 : Colors.black54),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Summary KPI Cards
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _buildKpiTile(
              'Total Audit Events',
              '${filtered.length}',
              Icons.history_rounded,
              AppTheme.navyColor,
              isDark,
            ),
            _buildKpiTile(
              'Orders Placed',
              '$placedCount',
              Icons.add_shopping_cart_rounded,
              const Color(0xFF0284C7),
              isDark,
            ),
            _buildKpiTile(
              'Marked Paid',
              '$paidCount',
              Icons.payments_rounded,
              const Color(0xFF10B981),
              isDark,
            ),
            _buildKpiTile(
              'Unsuccessful / Cancelled',
              '$cancelDeleteCount',
              Icons.warning_amber_rounded,
              const Color(0xFFEF4444),
              isDark,
            ),
            _buildKpiTile(
              'Audited Order Value',
              '₱${TransactionAuditService.formatMoney(auditedVolume)}',
              Icons.account_balance_wallet_rounded,
              const Color(0xFF6366F1),
              isDark,
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Search & Action Filter Chips
        Wrap(
          spacing: 8,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Search Order ID, TXN, customer, actor...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                ),
              ),
            ),
            for (final entry in _actionFilters.entries)
              ChoiceChip(
                label: Text(entry.value, style: const TextStyle(fontSize: 12)),
                selected: _actionFilter == entry.key,
                onSelected: (_) {
                  setState(() => _actionFilter = entry.key);
                  _loadLogs();
                },
              ),
          ],
        ),
        const SizedBox(height: 16),

        // Results
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_errorMessage != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF2F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFCA5A5)),
            ),
            child: Text(
              _errorMessage!,
              style: const TextStyle(color: Color(0xFF991B1B), fontSize: 12.5),
            ),
          )
        else if (filtered.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 20),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: isDark ? Colors.white12 : Colors.grey.shade200,
              ),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.receipt_long_outlined,
                  size: 42,
                  color: isDark ? Colors.white38 : Colors.grey.shade400,
                ),
                const SizedBox(height: 10),
                Text(
                  'No transaction audit events found for ${range.label}.',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white70 : Colors.black87,
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(
                color: isDark ? Colors.white12 : Colors.grey.shade200,
              ),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filtered.length,
              separatorBuilder: (_, _) => Divider(
                height: 1,
                color: isDark ? Colors.white12 : Colors.grey.shade200,
              ),
              itemBuilder: (context, index) {
                final log = filtered[index];
                final color = _actionColor(log.action);
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Icon(_actionIcon(log.action), color: color, size: 18),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(AppRadius.sm),
                                  ),
                                  child: Text(
                                    log.actionLabel,
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: color,
                                    ),
                                  ),
                                ),
                                Text(
                                  log.orderId,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                                if (log.txnId != null && log.txnId!.isNotEmpty)
                                  Text(
                                    '(${log.txnId})',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: isDark
                                          ? Colors.white54
                                          : Colors.black54,
                                    ),
                                  ),
                                Text(
                                  '• Customer: ${log.customerName}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark
                                        ? Colors.white70
                                        : Colors.black87,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              log.changeSummary,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isDark ? Colors.white70 : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'By ${log.actorName} (${log.actorRole}) • ${TransactionAuditService.formatTimestamp(log.createdAt)}',
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '₱${TransactionAuditService.formatMoney(log.amount)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                          if (log.paymentMethod != null &&
                              log.paymentMethod!.isNotEmpty)
                            Text(
                              log.paymentMethod!,
                              style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? Colors.white54
                                    : Colors.black54,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _buildKpiTile(
    String title,
    String value,
    IconData icon,
    Color color,
    bool isDark,
  ) {
    return Container(
      width: 210,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white12 : Colors.grey.shade200,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white60 : Colors.black54,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
