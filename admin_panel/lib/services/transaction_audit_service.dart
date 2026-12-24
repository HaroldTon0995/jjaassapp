import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/utils/download_helper.dart' as dh;

enum TransactionAuditPeriod { day, week, month, year }

class TransactionAuditLog {
  final String id;
  final String orderId;
  final String? txnId;
  final String action;
  final String? actorId;
  final String actorRole;
  final String actorName;
  final String customerName;
  final String? driverName;
  final double amount;
  final String? paymentMethod;
  final String? oldStatus;
  final String? newStatus;
  final String? oldPaymentStatus;
  final String? newPaymentStatus;
  final Map<String, dynamic> details;
  final DateTime createdAt;

  const TransactionAuditLog({
    required this.id,
    required this.orderId,
    this.txnId,
    required this.action,
    this.actorId,
    required this.actorRole,
    required this.actorName,
    required this.customerName,
    this.driverName,
    required this.amount,
    this.paymentMethod,
    this.oldStatus,
    this.newStatus,
    this.oldPaymentStatus,
    this.newPaymentStatus,
    required this.details,
    required this.createdAt,
  });

  factory TransactionAuditLog.fromJson(Map<String, dynamic> json) {
    final rawDetails = json['details'];
    return TransactionAuditLog(
      id: (json['id'] ?? '').toString(),
      orderId: (json['order_id'] ?? '').toString(),
      txnId: json['txn_id']?.toString(),
      action: (json['action'] ?? 'STATUS_CHANGED').toString(),
      actorId: json['actor_id']?.toString(),
      actorRole: (json['actor_role'] ?? 'system').toString(),
      actorName: (json['actor_name'] ?? 'System').toString(),
      customerName: (json['customer_name'] ?? 'Customer').toString(),
      driverName: json['driver_name']?.toString(),
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: json['payment_method']?.toString(),
      oldStatus: json['old_status']?.toString(),
      newStatus: json['new_status']?.toString(),
      oldPaymentStatus: json['old_payment_status']?.toString(),
      newPaymentStatus: json['new_payment_status']?.toString(),
      details: rawDetails is Map<String, dynamic>
          ? rawDetails
          : (rawDetails is Map
              ? Map<String, dynamic>.from(rawDetails)
              : const <String, dynamic>{}),
      createdAt:
          DateTime.tryParse((json['created_at'] ?? '').toString())?.toLocal() ??
              DateTime.now(),
    );
  }

  String get actionLabel {
    switch (action) {
      case 'ORDER_PLACED':
        return 'Order Placed';
      case 'PAYMENT_UPDATED':
        return 'Payment Updated';
      case 'DRIVER_ASSIGNED':
        return 'Driver Assigned';
      case 'ORDER_CANCELLED':
        return 'Order Cancelled';
      case 'UNSUCCESSFUL_DELIVERY':
        return 'Unsuccessful Delivery';
      case 'ORDER_DELETED':
        return 'Order Deleted';
      case 'STATUS_CHANGED':
      default:
        return 'Status Changed';
    }
  }

  String get changeSummary {
    final parts = <String>[];
    if (oldStatus != newStatus && (oldStatus != null || newStatus != null)) {
      parts.add('${oldStatus ?? '—'} → ${newStatus ?? '—'}');
    }
    if (oldPaymentStatus != newPaymentStatus &&
        (oldPaymentStatus != null || newPaymentStatus != null)) {
      parts.add('Payment: ${oldPaymentStatus ?? '—'} → ${newPaymentStatus ?? '—'}');
    }
    if (action == 'DRIVER_ASSIGNED') {
      final oldDriver = details['oldDriverName']?.toString();
      final newDriver = details['newDriverName']?.toString() ?? driverName;
      parts.add('Driver: ${oldDriver ?? 'Unassigned'} → ${newDriver ?? '—'}');
    }
    if (action == 'ORDER_PLACED') {
      final water = details['waterType']?.toString() ?? '';
      final qty = details['quantity']?.toString() ?? '';
      if (water.isNotEmpty) {
        parts.add(qty.isNotEmpty ? '$qty × $water' : water);
      }
    }
    final reason = (details['unsuccessfulReason'] ??
            details['cancellationReason'] ??
            details['reason'] ??
            '')
        .toString();
    final note = (details['unsuccessfulNote'] ?? details['note'] ?? '').toString();
    if (reason.isNotEmpty &&
        (action == 'ORDER_CANCELLED' || action == 'UNSUCCESSFUL_DELIVERY')) {
      parts.add(note.isNotEmpty ? 'Reason: $reason — $note' : 'Reason: $reason');
    }
    return parts.isEmpty ? actionLabel : parts.join(' • ');
  }
}

class TransactionAuditRange {
  final DateTime start;
  final DateTime end;
  final String label;

  const TransactionAuditRange({
    required this.start,
    required this.end,
    required this.label,
  });
}

class TransactionAuditService {
  static const List<String> _monthsFull = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const List<String> _monthsShort = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static String _pad2(int n) => n.toString().padLeft(2, '0');

  static String formatDateFull(DateTime d) =>
      '${_monthsFull[d.month - 1]} ${_pad2(d.day)}, ${d.year}';

  static String formatDateShort(DateTime d) =>
      '${_monthsShort[d.month - 1]} ${_pad2(d.day)}';

  static String formatTimestamp(DateTime d) {
    final hour12 = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final amPm = d.hour >= 12 ? 'PM' : 'AM';
    return '${_monthsShort[d.month - 1]} ${_pad2(d.day)}, ${d.year} ${_pad2(hour12)}:${_pad2(d.minute)}:${_pad2(d.second)} $amPm';
  }

  static String formatIsoTimestamp(DateTime d) =>
      '${d.year}-${_pad2(d.month)}-${_pad2(d.day)} ${_pad2(d.hour)}:${_pad2(d.minute)}:${_pad2(d.second)}';

  static String formatMoney(double amount) {
    final fixed = amount.toStringAsFixed(2);
    final parts = fixed.split('.');
    final intPart = parts[0];
    final buf = StringBuffer();
    for (var i = 0; i < intPart.length; i++) {
      final remaining = intPart.length - i;
      if (i > 0 && remaining % 3 == 0 && intPart[i - 1] != '-') {
        buf.write(',');
      }
      buf.write(intPart[i]);
    }
    return '${buf.toString()}.${parts[1]}';
  }

  static TransactionAuditRange computeRange(
    TransactionAuditPeriod period,
    DateTime anchor,
  ) {
    final dayStart = DateTime(anchor.year, anchor.month, anchor.day);
    switch (period) {
      case TransactionAuditPeriod.day:
        return TransactionAuditRange(
          start: dayStart,
          end: dayStart.add(const Duration(days: 1)),
          label: formatDateFull(dayStart),
        );
      case TransactionAuditPeriod.week:
        final startOfWeek =
            dayStart.subtract(Duration(days: dayStart.weekday % 7));
        final endOfWeek = startOfWeek.add(const Duration(days: 7));
        final displayEnd = endOfWeek.subtract(const Duration(days: 1));
        return TransactionAuditRange(
          start: startOfWeek,
          end: endOfWeek,
          label:
              '${formatDateShort(startOfWeek)} - ${formatDateShort(displayEnd)}, ${displayEnd.year}',
        );
      case TransactionAuditPeriod.month:
        final startOfMonth = DateTime(anchor.year, anchor.month, 1);
        final endOfMonth = DateTime(anchor.year, anchor.month + 1, 1);
        return TransactionAuditRange(
          start: startOfMonth,
          end: endOfMonth,
          label: '${_monthsFull[startOfMonth.month - 1]} ${startOfMonth.year}',
        );
      case TransactionAuditPeriod.year:
        final startOfYear = DateTime(anchor.year, 1, 1);
        final endOfYear = DateTime(anchor.year + 1, 1, 1);
        return TransactionAuditRange(
          start: startOfYear,
          end: endOfYear,
          label: 'Year ${anchor.year}',
        );
    }
  }

  static DateTime shiftAnchor(
    TransactionAuditPeriod period,
    DateTime anchor,
    int delta,
  ) {
    switch (period) {
      case TransactionAuditPeriod.day:
        return anchor.add(Duration(days: delta));
      case TransactionAuditPeriod.week:
        return anchor.add(Duration(days: 7 * delta));
      case TransactionAuditPeriod.month:
        return DateTime(anchor.year, anchor.month + delta, 1);
      case TransactionAuditPeriod.year:
        return DateTime(anchor.year + delta, 1, 1);
    }
  }

  static Future<List<TransactionAuditLog>> fetchLogs({
    required DateTime start,
    required DateTime end,
    String? actionFilter,
  }) async {
    try {
      final client = Supabase.instance.client;
      dynamic query = client
          .from('transaction_audit_logs')
          .select()
          .gte('created_at', start.toUtc().toIso8601String())
          .lt('created_at', end.toUtc().toIso8601String());

      if (actionFilter != null && actionFilter != 'ALL') {
        query = query.eq('action', actionFilter);
      }

      final rows = await query.order('created_at', ascending: false).limit(500);
      return (rows as List)
          .map((e) => TransactionAuditLog.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (e) {
      debugPrint('TransactionAuditService.fetchLogs error: $e');
      rethrow;
    }
  }

  static Future<void> exportCsv({
    required List<TransactionAuditLog> logs,
    required String periodLabel,
  }) async {
    String esc(String? v) => (v ?? '').replaceAll('"', '""');
    final buf = StringBuffer();
    buf.writeln(
      'Timestamp,Order ID,TXN ID,Action,Actor Name,Actor Role,Customer,Driver,Amount,Payment Method,Old Status,New Status,Old Payment,New Payment,Summary',
    );
    for (final log in logs) {
      buf.writeln(
        '"${formatTimestamp(log.createdAt)}",'
        '"${esc(log.orderId)}",'
        '"${esc(log.txnId)}",'
        '"${esc(log.actionLabel)}",'
        '"${esc(log.actorName)}",'
        '"${esc(log.actorRole)}",'
        '"${esc(log.customerName)}",'
        '"${esc(log.driverName)}",'
        '${log.amount.toStringAsFixed(2)},'
        '"${esc(log.paymentMethod)}",'
        '"${esc(log.oldStatus)}",'
        '"${esc(log.newStatus)}",'
        '"${esc(log.oldPaymentStatus)}",'
        '"${esc(log.newPaymentStatus)}",'
        '"${esc(log.changeSummary)}"',
      );
    }
    final safeLabel = periodLabel.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    await dh.downloadFile(
      content: buf.toString(),
      fileName: 'Transaction_Audit_Log_$safeLabel.csv',
      mimeType: 'text/csv',
    );
  }
}
