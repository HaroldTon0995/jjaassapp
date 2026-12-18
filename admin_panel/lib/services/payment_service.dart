import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';

class PaymentResponse {
  final String orderId;
  final String paymentIntentId; // Holds Xendit charge ID (ewc:...), invoice ID (inv:...), or mock ID
  final String redirectUrl;
  final String status;
  final String? qrCodeUrl;
  final bool isMock;

  PaymentResponse({
    required this.orderId,
    required this.paymentIntentId,
    required this.redirectUrl,
    required this.status,
    this.qrCodeUrl,
    this.isMock = false,
  });

  factory PaymentResponse.fromJson(Map<String, dynamic> json) {
    return PaymentResponse(
      orderId: json['order_id'] ?? '',
      paymentIntentId: json['payment_intent_id'] ?? '',
      redirectUrl: json['redirect_url'] ?? '',
      status: json['status'] ?? 'pending',
      qrCodeUrl: json['qr_code_url'],
      isMock: json['is_mock'] ?? false,
    );
  }
}

class PaymentService {
  /// Initiates a GCash payment via Xendit through the secure Supabase Edge Function.
  Future<PaymentResponse> initiateGCashPayment({
    required String orderId,
    required double amount,
    required String role,
  }) async {
    final successUrl = kIsWeb
        ? Uri.base.origin
        : 'io.supabase.jjaassapp://payment-success?order_id=$orderId';
    final cancelUrl = kIsWeb
        ? Uri.base.origin
        : 'io.supabase.jjaassapp://payment-cancel?order_id=$orderId';

    if (!AppConstants.isSupabaseConfigured) {
      throw Exception(
        'GCash payment service is unavailable. Please try again or choose Cash on Delivery.',
      );
    }

    try {
      final fnRes = await Supabase.instance.client.functions.invoke(
        'xendit-checkout',
        body: {
          'action': 'initiate',
          'orderId': orderId,
          'amount': amount,
          'role': role,
          'successUrl': successUrl,
          'cancelUrl': cancelUrl,
        },
      );
      final data = fnRes.data;
      if (data is Map<String, dynamic> &&
          (data['redirect_url']?.toString().isNotEmpty ?? false)) {
        final checkoutUrl = data['redirect_url'].toString();
        return PaymentResponse(
          orderId: orderId,
          paymentIntentId: (data['payment_intent_id'] ?? '').toString(),
          redirectUrl: checkoutUrl,
          status: (data['status'] ?? 'PENDING').toString(),
          qrCodeUrl: getQrCodeUrl(checkoutUrl),
          isMock: false,
        );
      }
    } catch (e) {
      debugPrint('Xendit Edge Function initiate failed: $e');
    }

    throw Exception(
      'GCash payment service is unavailable. Please try again or choose Cash on Delivery.',
    );
  }

  /// Polls Xendit status via Supabase Edge Function or checks the Supabase DB
  Future<bool> checkPaymentStatus(String identifier, {String? orderId}) async {
    if (identifier.startsWith('mock_') || identifier.startsWith('src_mock_')) {
      return false;
    }

    if (identifier.startsWith('ewc:') || identifier.startsWith('inv:')) {
      if (!AppConstants.isSupabaseConfigured) {
        return false;
      }
      try {
        final fnRes = await Supabase.instance.client.functions.invoke(
          'xendit-checkout',
          body: {
            'action': 'check_status',
            'identifier': identifier,
            if (orderId != null && orderId.isNotEmpty) 'orderId': orderId,
          },
        );
        final data = fnRes.data;
        if (data is Map && data['paid'] == true) {
          return true;
        }
      } catch (e) {
        debugPrint('Xendit Edge Function status check failed: $e');
      }
      return false;
    }

    // Otherwise, check Supabase DB for Order ID status updates
    if (AppConstants.isSupabaseConfigured) {
      try {
        final supabase = Supabase.instance.client;
        final response = await supabase
            .from('orders')
            .select('paymentStatus')
            .eq('id', identifier)
            .single();

        return response['paymentStatus'] == 'Paid';
      } catch (e) {
        debugPrint('Error checking payment status from database: $e');
      }
    }

    return false;
  }

  /// Helper to generate a QR Code link for any checkout URL.
  String getQrCodeUrl(String redirectUrl) {
    if (redirectUrl.isEmpty) {
      return 'https://api.qrserver.com/v1/create-qr-code/?size=300x300&data=JJAASS-GCASH-PAYMENT';
    }
    return 'https://api.qrserver.com/v1/create-qr-code/?size=300x300&data=${Uri.encodeComponent(redirectUrl)}';
  }

  /// Calls the secure Supabase Edge Function to refund a full Xendit order
  /// (handles E-Wallet Refund, same-day T+0 Void, and Unified Invoice Refunds).
  static Future<XenditRefundResult> issueXenditRefund(String orderId) async {
    if (!AppConstants.isSupabaseConfigured) {
      return const XenditRefundResult(
        refunded: false,
        fallbackRequired: true,
        message: 'Supabase is not configured. Use manual GCash transfer.',
      );
    }
    try {
      final fnRes = await Supabase.instance.client.functions.invoke(
        'xendit-checkout',
        body: {'action': 'refund', 'orderId': orderId},
      );
      final data = fnRes.data;
      if (data is Map) {
        final refunded = data['refunded'] == true;
        final processing = data['processing'] == true;
        final fallback = data['fallbackRequired'] == true;
        final msg = (data['message'] ?? data['reason'] ?? data['error'] ?? '')
            .toString()
            .trim();
        return XenditRefundResult(
          refunded: refunded,
          processing: processing,
          fallbackRequired: fallback,
          refundId: data['refundId']?.toString(),
          status: data['status']?.toString(),
          method: data['method']?.toString(),
          xenditUrl: data['xenditDashboardUrl']?.toString(),
          message: msg,
        );
      }
    } catch (e) {
      debugPrint('Xendit Edge Function refund failed: $e');
    }
    return const XenditRefundResult(
      refunded: false,
      fallbackRequired: true,
      xenditUrl: 'https://dashboard.xendit.co/transactions',
      message: 'Could not reach Xendit refund API. Use manual GCash fallback.',
    );
  }

  /// Polls Xendit for the latest status of an async PENDING refund.
  static Future<XenditRefundResult> checkXenditRefundStatus(
    String orderId,
  ) async {
    if (!AppConstants.isSupabaseConfigured) {
      return const XenditRefundResult(
        refunded: false,
        fallbackRequired: false,
        message: 'Supabase is not configured.',
      );
    }
    try {
      final fnRes = await Supabase.instance.client.functions.invoke(
        'xendit-checkout',
        body: {'action': 'check_refund_status', 'orderId': orderId},
      );
      final data = fnRes.data;
      if (data is Map) {
        final refunded = data['refunded'] == true;
        final processing = data['processing'] == true;
        final fallback = data['fallbackRequired'] == true;
        final msg = (data['message'] ?? data['reason'] ?? data['error'] ?? '')
            .toString()
            .trim();
        return XenditRefundResult(
          refunded: refunded,
          processing: processing,
          fallbackRequired: fallback,
          refundId: data['refundId']?.toString(),
          status: data['status']?.toString(),
          message: msg,
        );
      }
    } catch (e) {
      debugPrint('Xendit Edge Function check_refund_status failed: $e');
    }
    return const XenditRefundResult(
      refunded: false,
      processing: true,
      fallbackRequired: false,
      message: 'Could not check Xendit refund status right now.',
    );
  }
}

class XenditRefundResult {
  final bool refunded;
  final bool processing;
  final bool fallbackRequired;
  final String? refundId;
  final String? status;
  final String? method;
  final String? xenditUrl;
  final String message;

  const XenditRefundResult({
    required this.refunded,
    this.processing = false,
    required this.fallbackRequired,
    this.refundId,
    this.status,
    this.method,
    this.xenditUrl,
    this.message = '',
  });
}
