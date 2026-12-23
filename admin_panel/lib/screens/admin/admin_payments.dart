part of 'admin_dashboard.dart';

extension _AdminPayments on _AdminDashboardState {
  // TAB 5: PAYMENTS TRANSACTIONS (Realtime live transaction monitor)
  Widget _buildPaymentsTab(bool isDark) {
    final orderProvider = Provider.of<OrderProvider>(context);
    final allOrders = orderProvider.orders;

    // Financial Metrics (Net collected after issued Xendit/manual refunds)
    double totalPaidRevenue = 0.0;
    double totalGcashRevenue = 0.0;
    int gcashPaidCount = 0;
    double totalCodRevenue = 0.0;
    int codPaidCount = 0;
    double totalRefundedAmount = 0.0;
    int refundedCount = 0;
    int pendingCount = 0;

    for (var o in allOrders) {
      if (OrderProvider.isOrderRefundedOut(o)) {
        totalRefundedAmount += o.totalAmount;
        refundedCount++;
      } else if (OrderProvider.isOrderRevenueCollected(o)) {
        totalPaidRevenue += o.totalAmount;
        if (o.paymentMethod.toLowerCase().contains('gcash')) {
          totalGcashRevenue += o.totalAmount;
          gcashPaidCount++;
        } else {
          totalCodRevenue += o.totalAmount;
          codPaidCount++;
        }
      }
      if ((o.paymentStatus == 'Pending' &&
              o.orderStatus != OrderStatus.cancelled) ||
          o.paymentStatus == 'Refund Pending' ||
          o.paymentStatus == 'Refund Processing') {
        pendingCount++;
      }
    }

    // Filter & Search logic
    final query = _paymentsSearchController.text.trim().toLowerCase();
    final filtered = allOrders.where((o) {
      final matchesQuery =
          query.isEmpty ||
          o.id.toLowerCase().contains(query) ||
          o.txnId.toLowerCase().contains(query) ||
          o.customerName.toLowerCase().contains(query) ||
          o.customerPhone.toLowerCase().contains(query);

      bool matchesFilter = true;
      if (_paymentsFilter == 'GCash') {
        matchesFilter = o.paymentMethod.toLowerCase().contains('gcash');
      } else if (_paymentsFilter == 'Cash on Delivery') {
        matchesFilter = !o.paymentMethod.toLowerCase().contains('gcash');
      } else if (_paymentsFilter == 'Paid') {
        matchesFilter = OrderProvider.isOrderRevenueCollected(o);
      } else if (_paymentsFilter == 'Pending') {
        matchesFilter = o.paymentStatus == 'Pending' &&
            o.orderStatus != OrderStatus.cancelled;
      } else if (_paymentsFilter == 'Refund Pending') {
        matchesFilter = o.paymentStatus == 'Refund Pending' ||
            o.paymentStatus == 'Refund Processing' ||
            (o.orderStatus == OrderStatus.cancelled &&
                o.paymentStatus == 'Paid');
      } else if (_paymentsFilter == 'Refunded') {
        matchesFilter = o.paymentStatus == 'Refunded' ||
            o.paymentStatus == 'Refund Processing' ||
            o.paymentStatus == 'Refund Declined';
      }

      return matchesQuery && matchesFilter;
    }).toList();

    final cardBg = AppTheme.surfaceOf(context);
    final borderColor = AppTheme.borderOf(context);
    final titleColor = AppTheme.headingOf(context);
    final subtextColor = AppTheme.mutedOf(context);

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row with Live Indicator & Sync Action
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Real-Time Payment Transactions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.green.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            const Text(
                              'Live Stream Active',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.green,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Instant synchronization for GCash and Cash transactions across customer & rider apps.',
                    style: TextStyle(fontSize: 12, color: subtextColor),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await orderProvider.fetchSupabaseOrders(silent: false);
                  if (!mounted) return;
                  Helpers.showSnackBar(
                    context,
                    'Transactions synced with database.',
                  );
                },
                icon: const Icon(Icons.sync_rounded, size: 16),
                label: const Text('Refresh Feed'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primaryColor,
                  side: const BorderSide(color: AppTheme.primaryColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Summary Stats Cards
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Revenue (Paid)',
                        style: TextStyle(fontSize: 11, color: subtextColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₱${totalPaidRevenue.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.green,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF007DFE),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'GCash Collected',
                            style: TextStyle(fontSize: 11, color: subtextColor),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₱${totalGcashRevenue.toStringAsFixed(2)} ($gcashPaidCount)',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF007DFE),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'COD Collected',
                        style: TextStyle(fontSize: 11, color: subtextColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '₱${totalCodRevenue.toStringAsFixed(2)} ($codPaidCount)',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: totalRefundedAmount > 0
                          ? const Color(0xFF7C3AED).withValues(alpha: 0.35)
                          : borderColor,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Total Refunded',
                        style: TextStyle(fontSize: 11, color: subtextColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        totalRefundedAmount > 0
                            ? '-₱${totalRefundedAmount.toStringAsFixed(2)} ($refundedCount)'
                            : '₱0.00 (0)',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF7C3AED),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Pending Settlement',
                        style: TextStyle(fontSize: 11, color: subtextColor),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$pendingCount orders',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.orange,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Search Bar above Category Filter Chips
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 40,
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: borderColor),
                ),
                child: TextField(
                  controller: _paymentsSearchController,
                  textAlignVertical: TextAlignVertical.center,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(fontSize: 12, color: titleColor),
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search by Txn Ref, Order #, or Customer...',
                    hintStyle: TextStyle(
                      fontSize: 12,
                      color: AppTheme.mutedOf(context),
                    ),
                    prefixIcon: Icon(Icons.search, size: 18),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 12,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  'All',
                  'GCash',
                  'Cash on Delivery',
                  'Paid',
                  'Pending',
                  'Refund Pending',
                  'Refunded',
                ].map((filter) {
                  final isSel = _paymentsFilter == filter;
                  return ChoiceChip(
                    label: Text(filter),
                    selected: isSel,
                    selectedColor: AppTheme.primaryColor,
                    labelStyle: TextStyle(
                      color: isSel
                          ? Colors.white
                          : (isDark ? Colors.white70 : Colors.black87),
                      fontWeight: FontWeight.bold,
                      fontSize: 11,
                    ),
                    onSelected: (val) {
                      setState(() {
                        _paymentsFilter = filter;
                      });
                    },
                  );
                }).toList(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Transactions List View
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.receipt_long_outlined,
                          size: 48,
                          color: const Color(0xFF475569),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No payment transactions match this filter.',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: titleColor,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (itemCtx, index) {
                      final pay = filtered[index];
                      final isSuccess = pay.paymentStatus == 'Paid';
                      final isRefundPending =
                          pay.paymentStatus == 'Refund Pending' ||
                              (pay.orderStatus == OrderStatus.cancelled &&
                                  pay.paymentStatus == 'Paid');
                      final isRefundProcessing =
                          pay.paymentStatus == 'Refund Processing';
                      final isRefunded = pay.paymentStatus == 'Refunded';
                      final isRefundDeclined =
                          pay.paymentStatus == 'Refund Declined';
                      final isGcash = pay.paymentMethod.toLowerCase().contains(
                        'gcash',
                      );
                      final statusColor = isRefunded
                          ? const Color(0xFF7C3AED)
                          : (isRefundProcessing
                              ? const Color(0xFF2563EB)
                              : (isRefundDeclined
                                  ? Colors.red
                                  : (isRefundPending
                                      ? Colors.deepOrange
                                      : (isSuccess
                                          ? Colors.green
                                          : Colors.amber.shade700))));

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isGcash && isSuccess
                                ? const Color(0xFF007DFE).withValues(alpha: 0.3)
                                : borderColor,
                            width: isGcash && isSuccess ? 1.5 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            // Method Avatar
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: isGcash
                                    ? const Color(
                                        0xFF007DFE,
                                      ).withValues(alpha: 0.12)
                                    : Colors.green.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Center(
                                child: Icon(
                                  isGcash
                                      ? Icons.account_balance_wallet_rounded
                                      : Icons.payments_rounded,
                                  color: isGcash
                                      ? const Color(0xFF007DFE)
                                      : Colors.green,
                                  size: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),

                            // Details
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        pay.txnId,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: titleColor,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: isGcash
                                              ? const Color(
                                                  0xFF007DFE,
                                                ).withValues(alpha: 0.12)
                                              : Colors.grey.withValues(
                                                  alpha: 0.12,
                                                ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          pay.paymentMethod,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: isGcash
                                                ? const Color(0xFF007DFE)
                                                : subtextColor,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '• Order ${pay.id}',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: subtextColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${pay.customerName} (${pay.customerPhone}) • ${pay.itemsSummary}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: titleColor,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Placed: ${Helpers.formatDateTime12h(pay.createdAt)}',
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: subtextColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Trailing Amount & Status
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  pay.formattedTotal,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                    color: isGcash
                                        ? const Color(0xFF007DFE)
                                        : titleColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: statusColor.withValues(
                                            alpha: 0.3,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            isSuccess
                                                ? Icons.check_circle_rounded
                                                : Icons.hourglass_top_rounded,
                                            size: 10,
                                            color: statusColor,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            pay.paymentStatus,
                                            style: TextStyle(
                                              color: statusColor,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (pay.paymentStatus == 'Pending' &&
                                        pay.orderStatus !=
                                            OrderStatus.cancelled) ...[
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () async {
                                          await orderProvider.markOrderAsPaid(
                                            pay.id,
                                          );
                                          if (!mounted) return;
                                          Helpers.showSnackBar(
                                            context,
                                            'Order ${pay.id} marked as Paid.',
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.green,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'Mark Paid',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (isRefundProcessing) ...[
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () => _handleCheckRefundStatus(
                                          pay,
                                          orderProvider,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF2563EB),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'Check Xendit Status',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (isRefundPending) ...[
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () => _handleIssueRefund(
                                          pay,
                                          orderProvider,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF7C3AED),
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'Issue Refund',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      InkWell(
                                        onTap: () async {
                                          await orderProvider
                                              .declineOrderRefund(
                                                pay.id,
                                                reason: 'Declined by Admin',
                                              );
                                          if (!mounted) return;
                                          Helpers.showSnackBar(
                                            context,
                                            'Refund declined for ${pay.id}.',
                                            isError: true,
                                          );
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.red,
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                          ),
                                          child: const Text(
                                            'Decline',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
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
      ),
    );
  }

  Future<void> _handleCheckRefundStatus(
    OrderModel pay,
    OrderProvider orderProvider,
  ) async {
    Helpers.showSnackBar(
      context,
      'Checking live Xendit refund status for ${pay.id}...',
    );
    final result = await PaymentService.checkXenditRefundStatus(pay.id);
    if (!mounted) return;
    if (result.refunded) {
      orderProvider.applyLocalRefundStatus(pay.id, 'Refunded');
    } else if (result.fallbackRequired) {
      orderProvider.applyLocalRefundStatus(pay.id, 'Refund Pending');
    }
    await orderProvider.fetchSupabaseOrders(silent: false);
    if (!mounted) return;

    if (result.refunded) {
      Helpers.showSnackBar(
        context,
        result.message.isNotEmpty
            ? result.message
            : 'Xendit confirmed refund for ${pay.id}.',
      );
    } else if (result.fallbackRequired) {
      Helpers.showSnackBar(
        context,
        result.message.isNotEmpty
            ? result.message
            : 'Xendit refund failed. Reverted to Refund Pending.',
        isError: true,
      );
    } else {
      Helpers.showSnackBar(
        context,
        result.message.isNotEmpty
            ? result.message
            : 'Refund is still processing on Xendit/GCash.',
      );
    }
  }

  Future<void> _handleIssueRefund(
    OrderModel pay,
    OrderProvider orderProvider,
  ) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Issue Full Xendit Refund for ${pay.id}'),
        content: Text(
          'Process full refund of ₱${pay.totalAmount.toStringAsFixed(2)} for ${pay.customerName} via Xendit?\n\nXendit will automatically attempt E-Wallet Refund, same-day Void (T+0), or Unified Invoice Refund. If unavailable, manual GCash fallback will appear.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
            ),
            child: const Text('Process via Xendit'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: Card(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(width: 14),
                Text('Processing refund via Xendit...'),
              ],
            ),
          ),
        ),
      ),
    );

    final result = await PaymentService.issueXenditRefund(pay.id);
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();

    if (result.refunded) {
      orderProvider.applyLocalRefundStatus(pay.id, 'Refunded');
      await orderProvider.fetchSupabaseOrders(silent: false);
      if (!mounted) return;
      Helpers.showSnackBar(
        context,
        result.message.isNotEmpty
            ? '${result.message} Total Revenue & GCash Collected updated.'
            : 'Refunded ${pay.id} automatically via Xendit${result.refundId != null ? ' (${result.refundId})' : ''}. Deducted from Total Revenue & GCash Collected.',
      );
      return;
    }

    if (result.processing) {
      orderProvider.applyLocalRefundStatus(pay.id, 'Refund Processing');
      await orderProvider.fetchSupabaseOrders(silent: false);
      if (!mounted) return;
      Helpers.showSnackBar(
        context,
        result.message.isNotEmpty
            ? '${result.message} Deducted from Total Revenue & GCash Collected.'
            : 'Xendit accepted refund for ${pay.id} (Processing). Deducted from Total Revenue & GCash Collected.',
      );
      return;
    }

    // Manual GCash / Xendit Dashboard fallback
    final refController = TextEditingController();
    final xenditUrl =
        result.xenditUrl ?? 'https://dashboard.xendit.co/transactions';
    final manualConfirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xendit / GCash Refund'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (result.message.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  result.message,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppTheme.mutedOf(context),
                  ),
                ),
              ),
            Text(
              'Send ₱${pay.totalAmount.toStringAsFixed(2)} to ${pay.customerName} (${pay.customerPhone}) via Xendit Dashboard or GCash, then enter the reference number below:',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                await launchUrl(
                  Uri.parse(xenditUrl),
                  mode: LaunchMode.externalApplication,
                  webOnlyWindowName: '_blank',
                );
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Open Xendit Dashboard'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: refController,
              decoration: const InputDecoration(
                labelText: 'GCash / Xendit Refund Reference #',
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
              backgroundColor: const Color(0xFF7C3AED),
              foregroundColor: Colors.white,
            ),
            child: const Text('Mark Refunded'),
          ),
        ],
      ),
    );
    final refText = refController.text.trim();
    refController.dispose();

    if (manualConfirmed == true && mounted) {
      await orderProvider.markOrderRefunded(
        pay.id,
        referenceNote: refText.isEmpty ? 'Manual GCash Refund' : refText,
      );
      if (!mounted) return;
      Helpers.showSnackBar(
        context,
        'Order ${pay.id} marked as Refunded.',
      );
    }
  }
}