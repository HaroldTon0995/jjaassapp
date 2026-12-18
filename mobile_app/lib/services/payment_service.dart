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
        : 'https://jjaassapp-adminpanel.vercel.app/payment-result.html?status=success&order_id=$orderId';
    final cancelUrl = kIsWeb
        ? Uri.base.origin
        : 'https://jjaassapp-adminpanel.vercel.app/payment-result.html?status=cancel&order_id=$orderId';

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
          if (data['dbUpdated'] == false) {
            debugPrint(
              'Xendit paid=true but DB update failed: ${data['dbError']}',
            );
            return false;
          }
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

  /// Triggers an automatic Xendit refund for a customer's own cancelled Paid order.
  /// If Xendit accepts/completes it, orders.paymentStatus updates to 'Refunded' or
  /// 'Refund Processing' server-side (automatically deducting from Admin Revenue).
  /// Otherwise, falls back cleanly to 'Refund Pending' for Admin review.
  static Future<XenditRefundResult> requestXenditRefund(String orderId) async {
    if (!AppConstants.isSupabaseConfigured) {
      return const XenditRefundResult(
        refunded: false,
        fallbackRequired: true,
        message: 'Supabase is not configured. Queued for Admin review.',
      );
    }
    try {
      final fnRes = await Supabase.instance.client.functions.invoke(
        'xendit-checkout',
        body: {'action': 'refund', 'orderId': orderId},
      );
      final data = fnRes.data;
      if (data is Map) {
        return XenditRefundResult(
          refunded: data['refunded'] == true,
          processing: data['processing'] == true,
          fallbackRequired: data['fallbackRequired'] == true,
          refundId: data['refundId']?.toString(),
          status: data['status']?.toString(),
          message: (data['message'] ?? data['reason'] ?? data['error'] ?? '')
              .toString()
              .trim(),
        );
      }
    } catch (e) {
      debugPrint('Customer Xendit auto-refund call failed: $e');
    }
    return const XenditRefundResult(
      refunded: false,
      fallbackRequired: true,
      message: 'Queued for Admin refund review.',
    );
  }
}

class XenditRefundResult {
  final bool refunded;
  final bool processing;
  final bool fallbackRequired;
  final String? refundId;
  final String? status;
  final String message;

  const XenditRefundResult({
    required this.refunded,
    this.processing = false,
    required this.fallbackRequired,
    this.refundId,
    this.status,
    this.message = '',
  });
}
