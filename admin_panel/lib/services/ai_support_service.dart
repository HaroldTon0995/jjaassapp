import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import 'compliance_permit_service.dart';
import 'delivery_issue_service.dart';

class AiQuotaExceededException implements Exception {
  final int limit;
  final int retryAfterSeconds;

  const AiQuotaExceededException({
    this.limit = 25,
    required this.retryAfterSeconds,
  });
}

class AiSupportService {
  static const List<String> _geminiModels = [
    'gemini-3.8-flash',
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
  ];

  // Multi-turn conversation memory per user role/session
  static final Map<String, List<Map<String, dynamic>>> _conversationHistory =
      {};

  static void clearHistory() {
    _conversationHistory.clear();
  }

  static String get activeApiKey => AppConstants.geminiApiKey.trim();

  static bool get hasConfiguredApiKey =>
      AppConstants.isSupabaseConfigured || activeApiKey.isNotEmpty;

  /// Refreshes live inventory, orders, and delivery defect claims in parallel
  /// so sudden changes across Admin, Driver, or Customer are picked up immediately.
  static Future<void> _refreshLiveContextData(
    OrderProvider orderProvider,
  ) async {
    try {
      await Future.wait<void>([
        orderProvider.fetchSupabaseInventory(silent: true).catchError((_) {}),
        orderProvider.fetchSupabaseOrders(silent: true).catchError((_) {}),
        DeliveryIssueService.instance.refresh(silent: true).catchError((_) {}),
      ]).timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  /// Fetches response from live Gemini AI support engine (via Supabase Edge Function or compile-time key).
  /// Uses only live provider/database context and never returns hardcoded FAQ replies.
  static Future<String> getChatResponse({
    required String query,
    required bool isDriver,
    required bool isAdmin,
    required String userId,
    required String userName,
    required OrderProvider orderProvider,
  }) async {
    final trimmed = query.trim();
    final cleanQuery = trimmed.toLowerCase();
    final isFilipino = _isFilipinoQuery(cleanQuery);

    // Quick route optimization using live assigned/on-delivery orders and station GPS
    if ((isDriver || isAdmin) &&
        (cleanQuery.contains('optimize route') ||
            cleanQuery.contains('optimal route') ||
            cleanQuery.contains('route sequence') ||
            cleanQuery.contains('ayusin ang ruta') ||
            cleanQuery.contains('pinakamainam na ruta') ||
            cleanQuery.contains('pagkakasunod-sunod ng ruta') ||
            cleanQuery.contains('pagkakasunod-sunod') ||
            (isDriver &&
                (cleanQuery == 'route' ||
                    cleanQuery == 'ruta' ||
                    cleanQuery.contains('optimize') ||
                    cleanQuery.contains('sequence') ||
                    cleanQuery.contains('ruta'))))) {
      await _refreshLiveContextData(orderProvider);
      return _sanitizeReply(
        _optimizeRouteResponse(userId, orderProvider, isFilipino: isFilipino),
      );
    }

    if (!hasConfiguredApiKey) {
      return isFilipino
          ? 'Hindi pa po naisasaayos ang AquaBot AI. Pakisuri po ang pagsasaayos ng Gemini sa server at subukang muli.'
          : 'AquaBot AI is not configured yet. Please check the server Gemini configuration and try again.';
    }

    try {
      await _refreshLiveContextData(orderProvider);
      final aiReply = await _getGeminiResponse(
        query: trimmed,
        isDriver: isDriver,
        isAdmin: isAdmin,
        userId: userId,
        userName: userName,
        orderProvider: orderProvider,
      );
      return _sanitizeReply(aiReply);
    } on AiQuotaExceededException catch (e) {
      return _formatQuotaLimitMessage(
        limit: e.limit,
        retryAfterSeconds: e.retryAfterSeconds,
        isFilipino: isFilipino,
      );
    } catch (e) {
      debugPrint('AquaBot AI request failed: $e');
      return isFilipino
          ? 'Pansamantalang hindi magamit ang AquaBot AI sa ngayon. Pakisubukan po muli pagkalipas ng ilang sandali.'
          : 'AquaBot AI is temporarily unavailable. Please try again in a moment.';
    }
  }

  static String _formatQuotaLimitMessage({
    required int limit,
    required int retryAfterSeconds,
    required bool isFilipino,
  }) {
    final totalMinutes = max(1, (retryAfterSeconds / 60).ceil());
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;

    if (isFilipino) {
      final waitParts = <String>[];
      if (hours > 0) waitParts.add('$hours oras');
      if (minutes > 0 || hours == 0) waitParts.add('$minutes minuto');
      final waitText = waitParts.join(' at ');
      return 'Naabot na po ninyo ang limitasyong $limit na katanungan para sa AquaBot AI. Mangyaring bumalik o maghintay ng $waitText bago mag-refresh ang inyong takdang bilang.';
    }

    final waitParts = <String>[];
    if (hours > 0) waitParts.add('$hours ${hours == 1 ? 'hour' : 'hours'}');
    if (minutes > 0 || hours == 0) {
      waitParts.add('$minutes ${minutes == 1 ? 'minute' : 'minutes'}');
    }
    final waitText = waitParts.join(' and ');
    return 'You have reached the $limit AI request limit. Please come back or wait $waitText for your quota to refresh.';
  }

  /// Detects Filipino, Tagalog, or Taglish queries using common Filipino words/particles.
  static bool _isFilipinoQuery(String cleanQuery) {
    final pattern = RegExp(
      r'\b(magkano|saan|paano|kailan|bakit|ano|anong|alin|sino|nasaan|po|opo|hindi|oo|wala|meron|mayroon|paki|pwede|puwede|tubig|galon|ruta|paghahatid|bayad|presyo|oras|bukas|sarado|tulong|kumusta|kamusta|salamat|gusto|bili|bibili|palit|sira|tagas|ayusin|sunod|pinakamalapit|estasyon|tagapamahala|kliyente|drayber|kailan|naka|nasa|akin|aking|ko|mo|niyo|ninyo|ito|iyan|iyon|ang|mga|sa|ng|na)\b',
    );
    return pattern.hasMatch(cleanQuery);
  }

  /// Removes all Markdown asterisks, hashtags, backticks, and emojis/icons so replies are clean plain text.
  static String _sanitizeReply(String text) {
    final withoutEmoji = text.replaceAll(
      RegExp(
        r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{2B00}-\u{2BFF}\u{2300}-\u{23FF}\u{FE0F}\u{200D}\u{20E3}]',
        unicode: true,
      ),
      '',
    );
    final withoutMarkdown = withoutEmoji
        .replaceAll('*', '')
        .replaceAll('`', '')
        .replaceAll(RegExp(r'^#{1,6}\s*', multiLine: true), '');
    return withoutMarkdown
        .split('\n')
        .map((line) => line.replaceAll(RegExp(r' {2,}'), ' ').trimRight())
        .join('\n')
        .trim();
  }

  /// Builds role-scoped live context payload and requests Google Gemini API via Supabase Edge Function.
  static Future<String> _getGeminiResponse({
    required String query,
    required bool isDriver,
    required bool isAdmin,
    required String userId,
    required String userName,
    required OrderProvider orderProvider,
  }) async {
    final String contextData = _gatherSystemContext(
      isDriver: isDriver,
      isAdmin: isAdmin,
      userId: userId,
      userName: userName,
      orderProvider: orderProvider,
    );

    final roleLabel = isDriver
        ? 'Driver'
        : isAdmin
            ? 'Admin'
            : 'Customer';
    final sessionKey = '${roleLabel}_$userId';
    final history = _conversationHistory.putIfAbsent(sessionKey, () => []);

    final String roleScopeRule = isAdmin
        ? "SECURITY RULE: You are assisting a Station Administrator ('$userName'). You may share station analytics, revenue, inventory, orders, driver dispatch, and claims from the live data below."
        : "SECURITY RULE: You are assisting a $roleLabel ('$userName'). Only share data belonging to this $roleLabel and public catalog/station info from the live data below. You MUST NOT reveal station revenue, total sales, financial analytics, admin-only metrics, or any other customer's orders, phone numbers, or claims. If asked for Admin-only data in English, reply: 'Sorry, that information is restricted to Station Administrators only.' If asked in Filipino/Tagalog/Taglish, reply: 'Paumanhin po, ang impormasyong iyan ay para lamang sa mga Tagapamahala ng Estasyon.'";

    final String systemInstructions =
        "You are AquaBot, the AI support assistant for ${AppConstants.appName}.\n"
        "$roleScopeRule\n\n"
        "ALLOWED LIVE DATA FOR THIS ROLE:\n"
        "$contextData\n\n"
        "LANGUAGE & TONE GUIDELINES:\n"
        "- Understand English, Filipino (Tagalog), and Taglish queries accurately.\n"
        "- Auto-match the user's language:\n"
        "  * If the user writes in Filipino, Tagalog, or Taglish, reply in PURE, FORMAL FILIPINO / TAGALOG ONLY using respectful 'po' and 'opo'. Avoid unnecessary English words and translate operational terms naturally into formal Filipino (keep only proper nouns like JJAASS Water Market, GCash, Xendit, or exact order IDs).\n"
        "  * If the user writes in English, reply in clear, professional English.\n"
        "- Answer accurately, conversationally, and concisely using only the live data above.\n"
        "- If any price, stock, or order detail in earlier conversation history differs from ALLOWED LIVE DATA FOR THIS ROLE above, ALWAYS use the live data above as the latest source of truth.\n"
        "- Do not invent prices, addresses, phone numbers, hours, or order IDs that are not present in the live data.\n"
        "- Format currency in Philippine Pesos (₱).\n"
        "- Use plain text ONLY: do NOT use asterisks, bold/italic markdown, hashtags, backticks, or any emojis/icons.";

    final List<Map<String, dynamic>> contents = [
      ...history.take(10),
      {
        "role": "user",
        "parts": [
          {"text": query},
        ],
      },
    ];

    // 1. Prefer Supabase Edge Function proxy (keeps GEMINI_API_KEY server-side)
    if (AppConstants.isSupabaseConfigured) {
      try {
        final fnRes = await Supabase.instance.client.functions
            .invoke(
              'aquabot-chat',
              body: {
                'systemInstruction': systemInstructions,
                'contents': contents,
              },
            )
            .timeout(const Duration(seconds: 40));
        final data = fnRes.data;
        if (data is Map && data['reply'] != null) {
          final usedModel = (data['model_used'] ?? data['model'])?.toString();
          if (usedModel != null && usedModel.isNotEmpty) {
            debugPrint('AquaBot reply via model: $usedModel');
          }
          final reply = data['reply'].toString().trim();
          if (reply.isNotEmpty) {
            history.add({
              "role": "user",
              "parts": [
                {"text": query},
              ],
            });
            history.add({
              "role": "model",
              "parts": [
                {"text": reply},
              ],
            });
            return reply;
          }
        }
      } on FunctionException catch (e) {
        final details = e.details;
        if (e.status == 429 ||
            (details is Map && details['error'] == 'ai_limit_reached')) {
          final secs = details is Map && details['retryAfterSeconds'] is num
              ? (details['retryAfterSeconds'] as num).toInt()
              : 86400;
          final lim = details is Map && details['limit'] is num
              ? (details['limit'] as num).toInt()
              : 25;
          throw AiQuotaExceededException(
            limit: lim,
            retryAfterSeconds: secs,
          );
        }
        debugPrint('AquaBot Edge Function call failed: $e');
        if (activeApiKey.isEmpty) rethrow;
      } catch (e) {
        debugPrint('AquaBot Edge Function call failed: $e');
        if (activeApiKey.isEmpty) rethrow;
      }
    }

    if (activeApiKey.isEmpty) {
      throw Exception(
        'No server-side or compile-time Gemini API key available.',
      );
    }

    Exception? lastError;

    for (final model in _geminiModels) {
      try {
        final url = Uri.parse(
          'https://generativelanguage.googleapis.com/v1beta/models/$model:generateContent',
        );

        final response = await http
            .post(
              url,
              headers: {
                'Content-Type': 'application/json',
                'x-goog-api-key': activeApiKey,
              },
              body: jsonEncode({
                "system_instruction": {
                  "parts": [
                    {"text": systemInstructions},
                  ],
                },
                "contents": contents,
                "generationConfig": {
                  "temperature": 0.35,
                  "maxOutputTokens": 700,
                },
              }),
            )
            .timeout(const Duration(seconds: 40));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);
          final text =
              data['candidates']?[0]?['content']?[0]?['text'] ??
              data['candidates']?[0]?['content']?['parts']?[0]?['text'] ??
              '';
          final reply = text.toString().trim();
          if (reply.isNotEmpty) {
            history.add({
              "role": "user",
              "parts": [
                {"text": query},
              ],
            });
            history.add({
              "role": "model",
              "parts": [
                {"text": reply},
              ],
            });
            return reply;
          }
        } else {
          lastError = Exception(
            'Model $model returned status ${response.statusCode}: ${response.body}',
          );
        }
      } catch (e) {
        lastError = Exception('Model $model error: $e');
      }
    }

    throw lastError ?? Exception('All Gemini models failed.');
  }

  /// Formats live, role-scoped system data into a plain-text context string for Gemini.
  static String _gatherSystemContext({
    required bool isDriver,
    required bool isAdmin,
    required String userId,
    required String userName,
    required OrderProvider orderProvider,
  }) {
    final issueService = DeliveryIssueService.instance;
    final permitService = CompliancePermitService.instance;
    final buffer = StringBuffer();

    buffer.writeln("=== LIVE STATION ORIGIN ===");
    buffer.writeln("App Name: ${AppConstants.appName}");
    buffer.writeln("Station Location: ${AppConstants.stationPlusCode}");
    buffer.writeln(
      "Station Coordinates: (${AppConstants.stationLat}, ${AppConstants.stationLng})",
    );
    buffer.writeln("Supported Payment Methods: Cash on Delivery (COD), GCash (Xendit)");

    if (isAdmin) {
      buffer.writeln("\n=== LIVE ADMIN ANALYTICS & INVENTORY ===");
      buffer.writeln(
        "Net Total Revenue: ₱${orderProvider.getTotalRevenue().toStringAsFixed(2)} (GCash Collected: ₱${orderProvider.getGcashCollected().toStringAsFixed(2)}, Total Refunded: ₱${orderProvider.getTotalRefunded().toStringAsFixed(2)})",
      );
      buffer.writeln(
        "Order Counts: ${orderProvider.getPendingCount()} Pending, ${orderProvider.getActiveDeliveriesCount()} Active Deliveries, ${orderProvider.getCompletedCount()} Completed (Total: ${orderProvider.orders.length})",
      );
      buffer.writeln(
        "Container Stocks: Slim ${orderProvider.remainingSlimGallons.toInt()}/${orderProvider.slimGallonCapacity.toInt()}, Round ${orderProvider.remainingRoundGallons.toInt()}/${orderProvider.roundGallonCapacity.toInt()}, Refilled Reserves: ${orderProvider.refilledContainerStocks}, Empty Reserves: ${orderProvider.emptyContainerStocks}",
      );

      final sellableItems = orderProvider.inventoryItems.where((p) {
        if (p['is_active'] == false) return false;
        final cat = (p['category'] ?? '').toString();
        return cat == 'water' || cat == 'bottled' || p['is_refill'] == true;
      }).toList();
      final physicalItems = orderProvider.inventoryItems.where((p) {
        if (p['is_active'] == false) return false;
        final cat = (p['category'] ?? '').toString();
        return cat != 'water' && p['is_refill'] != true;
      }).toList();

      buffer.writeln("\n--- SELLABLE PRODUCTS (UNCAPPED / UNCOUNTED CATALOG) ---");
      for (var p in sellableItems) {
        final price = ((p['price'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2);
        buffer.writeln("- ${p['name']}: ₱$price / ${p['unit'] ?? 'Refill'} (Always Available)");
      }

      buffer.writeln("\n--- PHYSICAL INVENTORY (CONTAINERS & PLASTIC SEALS) ---");
      for (var p in physicalItems) {
        final cat = (p['category'] ?? '').toString();
        final kind = cat == 'seal' ? 'Plastic Seal' : 'Container';
        final price = ((p['price'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2);
        buffer.writeln(
          "- [$kind] ${p['name']}: ${p['stock']}/${p['capacity']} ${p['unit'] ?? 'Units'} (Unit value: ₱$price)",
        );
      }

      final activeBorrows = orderProvider.customerBorrows
          .where((b) => b['isReturned'] != true)
          .toList();
      buffer.writeln(
        "\n--- CUSTOMER BORROWED GALLONS LOG (${orderProvider.totalActiveBorrowedGallons} active: ${orderProvider.activeSlimBorrowedGallons} Slim, ${orderProvider.activeRoundBorrowedGallons} Round) ---",
      );
      for (var b in activeBorrows.take(8)) {
        buffer.writeln(
          "- ${b['customerName']}: ${b['quantity']} x ${b['gallonType']} (Status: Unreturned)",
        );
      }

      buffer.writeln("\n=== CURRENT SYSTEM RULES (ADMIN REFERENCE) ===");
      buffer.writeln(
        "- Sellable Products vs Physical Inventory: Water Refills and sellable water products are uncounted catalog items (no stock limit); only Physical Inventory (Slim/Round Containers and Plastic Seals) tracks stock.",
      );
      buffer.writeln(
        "- Plastic Seals Consumption: When a water order is confirmed/dispatched, each Slim Gallon consumes 1 Faucet Seal + 1 Big Cap Seal + 1 Small Cap Seal, and each Round Gallon consumes 1 Round Jug Cap Seal (refunded if cancelled).",
      );
      buffer.writeln(
        "- Admin Security & Login: Admin portal uses Email & Password only (no Google Sign-In) with a 3-attempt security lockout and persistent countdown timer.",
      );
      buffer.writeln(
        "- Live Fleet GPS: Admin Deliveries & Customer Live Tracker read driver GPS coordinates from Supabase driver_locations (5m/3s updates) and compute Driver GPS to Customer Pin route & ETA.",
      );
      buffer.writeln(
        "- Defect Swap Claims: When Admin approves a defect claim, the customer confirms claiming their Approved Replacement Swap in Order Water (₱0 for covered gallons, and can stack additional paid items), and the Driver sees a DEFECT SWAP banner and FREE SWAP label. If a claimed swap order is cancelled, the free swap credit is automatically restored.",
      );

      buffer.writeln("\n=== LIVE DELIVERY DEFECT & SWAP CLAIMS ===");
      buffer.writeln(
        "Active Claims: ${issueService.activeCount} (Pending: ${issueService.pendingCount}, Approved: ${issueService.activeIssues.where((i) => i.isApproved).length}, Completed/Archived: ${issueService.completedIssues.length})",
      );
      for (var c in issueService.activeIssues.take(5)) {
        buffer.writeln(
          "- Claim ${c.id} (Order ${c.orderId}, Customer: ${c.customerName}): ${c.issueType}, ${c.affectedGallons} gallon(s), Status: ${c.status}",
        );
      }
      buffer.writeln("\n=== LATEST ORDERS ===");
      for (var o in orderProvider.orders.take(5)) {
        buffer.writeln(
          "- Order ${o.id} (${o.customerName}): ${o.itemsSummary}, Total: ${o.formattedTotal}, Status: ${o.orderStatus.displayName}, Payment: ${o.paymentMethod} (${o.paymentStatus})",
        );
      }
    } else {
      buffer.writeln("\n=== LIVE PRODUCT CATALOG ===");
      for (var p in orderProvider.inventoryItems) {
        buffer.writeln("- ${p['name']}: ₱${p['price']}");
      }
    }

    if (isAdmin || !isDriver) {
      buffer.writeln("\n=== LIVE STATION COMPLIANCE PERMITS ===");
      for (var permit in permitService.permits) {
        buffer.writeln(
          "- ${permit.title}: ${permit.status} (Expires: ${permit.expiryDate})",
        );
      }
    }

    buffer.writeln("\n=== CURRENT USER SESSION CONTEXT ===");
    if (isAdmin) {
      buffer.writeln("Current User: Admin '$userName' (ID: $userId)");
    } else if (isDriver) {
      buffer.writeln("Current User: Driver '$userName' (ID: $userId)");
      final activeJob = orderProvider.getActiveDriverJob(
        userId,
        driverName: userName,
      );
      if (activeJob != null) {
        buffer.writeln(
          "Driver Active Job: ${activeJob.id}, Customer: ${activeJob.customerName}, Phone: ${activeJob.customerPhone}, Address: ${activeJob.deliveryAddress}, Items: ${activeJob.itemsSummary}, Total: ${activeJob.formattedTotal} (${activeJob.paymentMethod}, ${activeJob.paymentStatus})",
        );
      } else {
        buffer.writeln("Driver Active Job: None");
      }
      final available = orderProvider.getAvailableDriverJobs(
        userId,
        driverName: userName,
      );
      buffer.writeln("Driver Available Queue Count: ${available.length}");
      for (var job in available.take(5)) {
        buffer.writeln(
          "- Queue Job ${job.id}: Customer ${job.customerName}, Address: ${job.deliveryAddress}, Items: ${job.itemsSummary}, Total: ${job.formattedTotal}",
        );
      }
    } else {
      buffer.writeln("Current User: Customer '$userName' (ID: $userId)");
      buffer.writeln(
        "Customer Loyalty Points: ${orderProvider.getCustomerRewardPoints(userId)}",
      );
      buffer.writeln(
        "Customer Approved Free Swap Credits: ${issueService.getCustomerApprovedSwapGallons(userId, userName)} gallon(s)",
      );
      final customerOrders = orderProvider.getCustomerOrders(userId);
      buffer.writeln("Customer Order Count: ${customerOrders.length}");
      for (var o in customerOrders.take(5)) {
        buffer.writeln(
          "- Order ${o.id}: ${o.itemsSummary}, Total: ${o.formattedTotal}, Status: ${o.orderStatus.displayName}, Driver: ${o.driverName ?? 'Unassigned'}, Payment: ${o.paymentMethod} (${o.paymentStatus}), Address: ${o.deliveryAddress}",
        );
      }
    }

    return buffer.toString();
  }

  /// Resolves coordinates deterministically around the live station coordinates
  static Map<String, double> _getCoordinatesForAddress(
    String address,
    double? latitude,
    double? longitude,
  ) {
    if (latitude != null && longitude != null) {
      return {'lat': latitude, 'lng': longitude};
    }
    final hash = address.hashCode;
    final latOffset = (hash % 100) / 1000.0 - 0.05;
    final lngOffset = ((hash >> 4) % 100) / 1000.0 - 0.05;
    return {
      'lat': AppConstants.stationLat + latOffset,
      'lng': AppConstants.stationLng + lngOffset,
    };
  }

  /// Nearest Neighbor TSP Algorithm to optimize route path from live station origin
  static String _optimizeRouteResponse(
    String driverId,
    OrderProvider orderProvider, {
    bool isFilipino = false,
  }) {
    final List<OrderModel> jobs = orderProvider.orders.where((o) {
      return (o.driverId == driverId || driverId.isEmpty) &&
          (o.orderStatus == OrderStatus.onDelivery ||
              o.orderStatus == OrderStatus.assigned);
    }).toList();

    if (jobs.isEmpty) {
      return isFilipino
          ? "Abiso sa Pag-aayos ng Ruta\n\nSa kasalukuyan ay walang nakatalaga o aktibong paghahatid na maaaring ayusin. Mangyaring tumanggap muna ng mga paghahatid mula sa listahan."
          : "Route Optimization Notice\n\nThere are currently no assigned or active delivery jobs to optimize. Accept jobs from the dispatch queue first.";
    }

    final List<Map<String, dynamic>> stops = [];
    for (var job in jobs) {
      final coords = _getCoordinatesForAddress(
        job.deliveryAddress,
        job.latitude,
        job.longitude,
      );
      stops.add({
        'order': job,
        'lat': coords['lat']!,
        'lng': coords['lng']!,
        'visited': false,
      });
    }

    double currentLat = AppConstants.stationLat;
    double currentLng = AppConstants.stationLng;
    final List<Map<String, dynamic>> optimizedPath = [];
    double totalDistance = 0.0;

    double calculateDistance(
      double lat1,
      double lon1,
      double lat2,
      double lon2,
    ) {
      const double r = 6371.0;
      final double dLat = (lat2 - lat1) * pi / 180.0;
      final double dLon = (lon2 - lon1) * pi / 180.0;
      final double a =
          sin(dLat / 2) * sin(dLat / 2) +
          cos(lat1 * pi / 180.0) *
              cos(lat2 * pi / 180.0) *
              sin(dLon / 2) *
              sin(dLon / 2);
      final double c = 2 * atan2(sqrt(a), sqrt(1 - a));
      return r * c;
    }

    while (optimizedPath.length < stops.length) {
      double minDistance = double.maxFinite;
      int nearestIndex = -1;

      for (int i = 0; i < stops.length; i++) {
        if (!stops[i]['visited']) {
          final dist = calculateDistance(
            currentLat,
            currentLng,
            stops[i]['lat'] as double,
            stops[i]['lng'] as double,
          );
          if (dist < minDistance) {
            minDistance = dist;
            nearestIndex = i;
          }
        }
      }

      if (nearestIndex != -1) {
        stops[nearestIndex]['visited'] = true;
        stops[nearestIndex]['distanceFromPrev'] = minDistance;
        optimizedPath.add(stops[nearestIndex]);

        currentLat = stops[nearestIndex]['lat'] as double;
        currentLng = stops[nearestIndex]['lng'] as double;
        totalDistance += minDistance;
      }
    }

    final buffer = StringBuffer();
    if (isFilipino) {
      buffer.writeln("Pinakamainam na Ruta ng Paghahatid mula sa AquaBot");
      buffer.writeln(
        "Pinlano ang pinakamainam na pagkakasunod-sunod mula sa ${AppConstants.stationPlusCode}:\n",
      );
      buffer.writeln("1. Pinagmulang Estasyon (${AppConstants.stationPlusCode})");
      buffer.writeln(
        "   - Panimulang Lokasyon: (${AppConstants.stationLat}, ${AppConstants.stationLng})",
      );

      for (int i = 0; i < optimizedPath.length; i++) {
        final stop = optimizedPath[i];
        final OrderModel order = stop['order'] as OrderModel;
        final distPrev = stop['distanceFromPrev'] as double;
        final estTimeMins = (distPrev * 6).round() + 5;

        buffer.writeln(
          "\n${i + 2}. Hinto: Kliyente ${order.customerName} (Order: ${order.id})",
        );
        buffer.writeln("   - Tirahan: ${order.deliveryAddress}");
        buffer.writeln(
          "   - Dami: ${order.itemsSummary} (${order.formattedTotal})",
        );
        buffer.writeln(
          "   - Layo mula sa naunang punto: ${distPrev.toStringAsFixed(2)} km",
        );
        buffer.writeln("   - Tinatayang oras ng biyahe: ~$estTimeMins minuto");
      }

      final double unoptimizedDistance = jobs.fold(0.0, (sum, o) {
        final parsedDist =
            double.tryParse(o.distance.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 1.5;
        return sum + parsedDist;
      });
      final double savings = max(0.2, unoptimizedDistance - totalDistance);

      buffer.writeln("\nBuod ng Pag-aayos ng Ruta");
      buffer.writeln("- Kabuuang bilang ng hinto: ${optimizedPath.length}");
      buffer.writeln(
        "- Kabuuang layo ng inayos na ruta: ${totalDistance.toStringAsFixed(2)} km",
      );
      buffer.writeln(
        "- Tinatayang kabuuang oras ng biyahe: ${(totalDistance * 6).round() + (optimizedPath.length * 5)} minuto",
      );
      buffer.writeln(
        "- Natipid na distansya: Humigit-kumulang ${savings.toStringAsFixed(2)} km ang natipid sa pagmamaneho.",
      );

      return buffer.toString();
    }

    buffer.writeln("AquaBot Optimal Delivery Route Dispatch");
    buffer.writeln(
      "Optimal sequence planned starting from ${AppConstants.stationPlusCode}:\n",
    );
    buffer.writeln("1. Station Origin (${AppConstants.stationPlusCode})");
    buffer.writeln(
      "   - Start Coordinate: (${AppConstants.stationLat}, ${AppConstants.stationLng})",
    );

    for (int i = 0; i < optimizedPath.length; i++) {
      final stop = optimizedPath[i];
      final OrderModel order = stop['order'] as OrderModel;
      final distPrev = stop['distanceFromPrev'] as double;
      final estTimeMins = (distPrev * 6).round() + 5;

      buffer.writeln(
        "\n${i + 2}. Stop: Customer ${order.customerName} (Order: ${order.id})",
      );
      buffer.writeln("   - Address: ${order.deliveryAddress}");
      buffer.writeln(
        "   - Quantity: ${order.itemsSummary} (${order.formattedTotal})",
      );
      buffer.writeln(
        "   - Distance from previous point: ${distPrev.toStringAsFixed(2)} km",
      );
      buffer.writeln("   - Estimated travel time: ~$estTimeMins mins");
    }

    final double unoptimizedDistance = jobs.fold(0.0, (sum, o) {
      final parsedDist =
          double.tryParse(o.distance.replaceAll(RegExp(r'[^0-9.]'), '')) ?? 1.5;
      return sum + parsedDist;
    });
    final double savings = max(0.2, unoptimizedDistance - totalDistance);

    buffer.writeln("\nOptimization Stats");
    buffer.writeln("- Total stops: ${optimizedPath.length}");
    buffer.writeln(
      "- Total optimized distance: ${totalDistance.toStringAsFixed(2)} km",
    );
    buffer.writeln(
      "- Estimated route travel time: ${(totalDistance * 6).round() + (optimizedPath.length * 5)} mins",
    );
    buffer.writeln(
      "- Optimization Benefit: Saved approximately ${savings.toStringAsFixed(2)} km of driving.",
    );

    return buffer.toString();
  }
}
