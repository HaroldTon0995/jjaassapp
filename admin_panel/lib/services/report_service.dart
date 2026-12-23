import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/order_model.dart';
import '../providers/order_provider.dart';
import '../core/utils/download_helper.dart' as dh;
import '../core/utils/helpers.dart';
import 'reverse_geocoder_service.dart';

class ReportService {
  static ({int slim, int round}) _parseJugMix(OrderModel o) {
    final text = '${o.waterType} ${o.itemsSummary}';
    final slimMatch =
        RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(text);
    final roundMatch =
        RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(text);
    int slim = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
    int round =
        roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;
    if (slim == 0 && round == 0) {
      if (text.toLowerCase().contains('round')) {
        round = o.quantity;
      } else {
        slim = o.quantity;
      }
    }
    return (slim: slim, round: round);
  }

  static List<
      MapEntry<
        String,
        ({int orders, int jugs, int slim, int round, double spend})
      >> _computeCustomerBreakdown(List<OrderModel> filteredOrders) {
    final Map<
      String,
      ({int orders, int jugs, int slim, int round, double spend})
    > byCust = {};
    for (final o in filteredOrders) {
      final name = o.customerName.trim().isNotEmpty
          ? o.customerName.trim()
          : 'Customer';
      final mix = _parseJugMix(o);
      final prev = byCust[name] ??
          (orders: 0, jugs: 0, slim: 0, round: 0, spend: 0.0);
      byCust[name] = (
        orders: prev.orders + 1,
        jugs: prev.jugs + o.quantity,
        slim: prev.slim + mix.slim,
        round: prev.round + mix.round,
        spend: prev.spend + o.totalAmount,
      );
    }
    final ranked = byCust.entries.toList()
      ..sort((a, b) => b.value.spend.compareTo(a.value.spend));
    return ranked;
  }

  static String extractBarangayLabel(OrderModel o) {
    if (o.isWalkIn) return 'Walk-In / Station';
    final friendly = OrderModel.formatFriendlyAddress(o.deliveryAddress);
    final brgyMatch = RegExp(
      r'Brgy\.?\s+[A-Za-z0-9\s\-]+',
      caseSensitive: false,
    ).firstMatch(friendly);
    if (brgyMatch != null) {
      return brgyMatch.group(0)!.trim().replaceAll(RegExp(r'\s+'), ' ');
    }
    final cleaned = friendly
        .replaceFirst(RegExp(r'^Pin Delivery\s*•?\s*', caseSensitive: false), '')
        .trim();
    if (cleaned.isNotEmpty) return cleaned;
    final parsed = OrderModel.parseCoordsFromAddress(o.deliveryAddress);
    final lat = o.latitude ?? parsed?.lat;
    final lng = o.longitude ?? parsed?.lng;
    if (lat != null && lng != null) {
      final cached = ReverseGeocoderService.getCached(lat, lng);
      if (cached != null && cached.isNotEmpty) return cached;
    }
    return 'Pinned Location';
  }

  static ({
    int last7Jugs,
    int prev7Jugs,
    double smaDaily,
    int projectedTomorrow,
    int projectedWeekly,
    int prepTarget,
    String trendLabel,
    String peakSlot,
  }) _computeSmaForecast(List<OrderModel> allOrders) {
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final last7Start = todayStart.subtract(const Duration(days: 6));
    final prev7Start = todayStart.subtract(const Duration(days: 13));

    int last7Jugs = 0;
    int prev7Jugs = 0;
    final slotCounts = <String, int>{
      '12AM-6AM': 0,
      '6AM-12PM': 0,
      '12PM-6PM': 0,
      '6PM-12AM': 0,
    };

    for (final o in allOrders) {
      if (o.isCollectionJob || o.orderStatus == OrderStatus.cancelled) continue;
      final d = o.createdAt;
      if (!d.isBefore(last7Start)) {
        last7Jugs += o.quantity;
      } else if (!d.isBefore(prev7Start) && d.isBefore(last7Start)) {
        prev7Jugs += o.quantity;
      }
      final h = d.hour;
      if (h < 6) {
        slotCounts['12AM-6AM'] = (slotCounts['12AM-6AM'] ?? 0) + o.quantity;
      } else if (h < 12) {
        slotCounts['6AM-12PM'] = (slotCounts['6AM-12PM'] ?? 0) + o.quantity;
      } else if (h < 18) {
        slotCounts['12PM-6PM'] = (slotCounts['12PM-6PM'] ?? 0) + o.quantity;
      } else {
        slotCounts['6PM-12AM'] = (slotCounts['6PM-12AM'] ?? 0) + o.quantity;
      }
    }

    final smaDaily = last7Jugs / 7.0;
    final projectedTomorrow = smaDaily > 0 ? smaDaily.ceil() : 0;
    final projectedWeekly = (smaDaily * 7).round();
    final prepTarget =
        projectedTomorrow > 0 ? (projectedTomorrow * 1.1).ceil() : 0;
    final double? wowPct = prev7Jugs > 0
        ? ((last7Jugs - prev7Jugs) / prev7Jugs) * 100.0
        : null;
    final String trendLabel;
    if (wowPct == null) {
      trendLabel = last7Jugs > 0 ? 'Baseline Week' : 'Awaiting Data';
    } else if (wowPct >= 5.0) {
      trendLabel = '+${wowPct.toStringAsFixed(0)}% Rising';
    } else if (wowPct <= -5.0) {
      trendLabel = '${wowPct.toStringAsFixed(0)}% Softening';
    } else {
      trendLabel = '${wowPct >= 0 ? "+" : ""}${wowPct.toStringAsFixed(0)}% Stable';
    }

    String peakSlot = '6AM-12PM';
    int peakQty = -1;
    for (final entry in slotCounts.entries) {
      if (entry.value > peakQty) {
        peakQty = entry.value;
        peakSlot = entry.key;
      }
    }

    return (
      last7Jugs: last7Jugs,
      prev7Jugs: prev7Jugs,
      smaDaily: smaDaily,
      projectedTomorrow: projectedTomorrow,
      projectedWeekly: projectedWeekly,
      prepTarget: prepTarget,
      trendLabel: trendLabel,
      peakSlot: peakQty > 0 ? peakSlot : 'N/A',
    );
  }

  static List<MapEntry<String, ({int orders, int jugs, double revenue})>>
      _computeBarangayBreakdown(List<OrderModel> filteredOrders) {
    final Map<String, ({int orders, int jugs, double revenue})> byArea = {};
    for (final o in filteredOrders) {
      final area = extractBarangayLabel(o);
      final prev = byArea[area] ?? (orders: 0, jugs: 0, revenue: 0.0);
      byArea[area] = (
        orders: prev.orders + 1,
        jugs: prev.jugs + o.quantity,
        revenue: prev.revenue + o.totalAmount,
      );
    }
    final ranked = byArea.entries.toList()
      ..sort((a, b) => b.value.jugs.compareTo(a.value.jugs));
    return ranked;
  }

  static List<
      MapEntry<
        String,
        ({
          int deliveries,
          int collections,
          int jugs,
          double revenue,
          int totalMins,
          int timedCount,
        })
      >> _computeDriverKpis(List<OrderModel> periodOrders) {
    final Map<
      String,
      ({
        int deliveries,
        int collections,
        int jugs,
        double revenue,
        int totalMins,
        int timedCount,
      })
    > byDriver = {};

    for (final o in periodOrders) {
      final dName = (o.driverName ?? '').trim();
      if (dName.isEmpty) continue;
      final isCompletedCollection =
          o.isCollectionJob && o.orderStatus == OrderStatus.completed;
      final isPaidDelivery = OrderProvider.isOrderRevenueCollected(o);
      if (!isCompletedCollection && !isPaidDelivery) continue;

      final prev = byDriver[dName] ??
          (
            deliveries: 0,
            collections: 0,
            jugs: 0,
            revenue: 0.0,
            totalMins: 0,
            timedCount: 0,
          );
      int addMins = 0;
      int addTimed = 0;
      if (o.completedAt != null && o.completedAt!.isAfter(o.createdAt)) {
        addMins = max(1, o.completedAt!.difference(o.createdAt).inMinutes);
        addTimed = 1;
      }

      byDriver[dName] = (
        deliveries: prev.deliveries + (isPaidDelivery ? 1 : 0),
        collections: prev.collections + (isCompletedCollection ? 1 : 0),
        jugs: prev.jugs + (isPaidDelivery ? o.quantity : 0),
        revenue: prev.revenue + (isPaidDelivery ? o.totalAmount : 0.0),
        totalMins: prev.totalMins + addMins,
        timedCount: prev.timedCount + addTimed,
      );
    }

    final ranked = byDriver.entries.toList()
      ..sort(
        (a, b) => (b.value.deliveries + b.value.collections)
            .compareTo(a.value.deliveries + a.value.collections),
      );
    return ranked;
  }

  /// Generates a CSV report from the given orders list and triggers a download.
  static Future<void> exportCSV({
    required List<OrderModel> orders,
    required String interval,
    required String formattedDate,
    List<OrderModel>? allOrders,
    List<OrderModel>? periodAllOrders,
  }) async {
    final buffer = StringBuffer();
    final filteredOrders =
        orders.where(OrderProvider.isOrderRevenueCollected).toList();
    final sma = _computeSmaForecast(allOrders ?? orders);
    final barangays = _computeBarangayBreakdown(filteredOrders);
    final drivers = _computeDriverKpis(periodAllOrders ?? filteredOrders);

    buffer.writeln('JJAASS Water Market - Sales & Decision Analytics ($interval: $formattedDate)');
    buffer.writeln('7-Day SMA Tomorrow Forecast,${sma.projectedTomorrow} jugs');
    buffer.writeln('Next 7 Days Projected,${sma.projectedWeekly} jugs');
    buffer.writeln('Trend,${sma.trendLabel}');
    buffer.writeln('Peak Order Window,${sma.peakSlot}');
    buffer.writeln('Recommended Prep (+10%),${sma.prepTarget} seals & jugs');
    buffer.writeln('');

    if (barangays.isNotEmpty) {
      buffer.writeln('Barangay Demand Breakdown,Orders,Jugs,Revenue (PHP)');
      for (final b in barangays) {
        buffer.writeln(
          '"${b.key.replaceAll('"', '""')}",${b.value.orders},${b.value.jugs},${b.value.revenue.toStringAsFixed(2)}',
        );
      }
      buffer.writeln('');
    }

    if (drivers.isNotEmpty) {
      buffer.writeln('Driver Performance KPIs,Deliveries,Collections,Jugs,Avg Mins,Revenue (PHP)');
      for (final d in drivers) {
        final avgMin = d.value.timedCount > 0
            ? '${(d.value.totalMins / d.value.timedCount).round()}'
            : 'N/A';
        buffer.writeln(
          '"${d.key.replaceAll('"', '""')}",${d.value.deliveries},${d.value.collections},${d.value.jugs},$avgMin,${d.value.revenue.toStringAsFixed(2)}',
        );
      }
      buffer.writeln('');
    }

    // Write CSV headers
    buffer.writeln('Order ID,Customer Name,Customer Phone,Delivery Address,Water Type,Quantity,Price per Unit,Total Amount,Payment Method,Payment Status,Order Status,Completed At,Created At');
    
    // Write CSV data rows (excluding Gallon Collection jobs)
    for (final order in filteredOrders) {
      final sanitizedCustomerName = order.customerName.replaceAll('"', '""');
      final sanitizedAddress = order.deliveryAddress.replaceAll('"', '""');
      final sanitizedPhone = order.customerPhone.replaceAll('"', '""');
      final completedStr = order.completedAt != null
          ? Helpers.formatDateTime12h(order.completedAt!)
          : 'N/A';
      
      buffer.writeln(
        '"${order.id}",'
        '"$sanitizedCustomerName",'
        '"$sanitizedPhone",'
        '"$sanitizedAddress",'
        '"${order.waterType}",'
        '${order.quantity},'
        '${order.pricePerUnit},'
        '${order.totalAmount},'
        '"${order.paymentMethod}",'
        '"${order.paymentStatus}",'
        '"${order.orderStatus.displayName}",'
        '"$completedStr",'
        '"${Helpers.formatDateTime12h(order.createdAt)}"'
      );
    }

    final sanitizedDate = formattedDate.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = 'Sales_Report_${interval}_$sanitizedDate.csv';
    
    await dh.downloadFile(
      content: buffer.toString(),
      fileName: fileName,
      mimeType: 'text/csv',
    );
  }

  /// Generates a PDF document for the given orders list.
  static Future<Uint8List> _generatePDFBytes({
    required List<OrderModel> orders,
    required String interval,
    required String formattedDate,
    List<OrderModel>? allOrders,
    List<OrderModel>? periodAllOrders,
  }) async {
    final pdf = pw.Document();

    final filteredOrders =
        orders.where(OrderProvider.isOrderRevenueCollected).toList();
    final sma = _computeSmaForecast(allOrders ?? orders);
    final barangays = _computeBarangayBreakdown(filteredOrders);
    final drivers = _computeDriverKpis(periodAllOrders ?? filteredOrders);
    final customers = _computeCustomerBreakdown(filteredOrders);
    int slimTotal = 0;
    int roundTotal = 0;
    for (final o in filteredOrders) {
      final mix = _parseJugMix(o);
      slimTotal += mix.slim;
      roundTotal += mix.round;
    }

    // Calculations
    double totalRevenue = 0;
    int purifiedJugQty = 0;
    int setProductQty = 0;
    for (var o in filteredOrders) {
      totalRevenue += o.totalAmount;
      if (o.waterType.toLowerCase().contains('complete set') ||
          o.waterType.toLowerCase().contains('set a') ||
          o.waterType.toLowerCase().contains('new container')) {
        setProductQty += o.quantity;
      } else {
        purifiedJugQty += o.quantity;
      }
    }
    double averageOrderValue = filteredOrders.isEmpty ? 0 : totalRevenue / filteredOrders.length;
    String popularType = (purifiedJugQty >= setProductQty) ? 'Purified Water' : 'Complete Set';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Report Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('JJAASS WATER SYSTEM', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.blue800)),
                    pw.SizedBox(height: 4),
                    pw.Text('Sales & Financial Statements', style: pw.TextStyle(fontSize: 12, color: PdfColors.grey600)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('INCOME REPORT', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColors.grey700)),
                    pw.SizedBox(height: 4),
                    pw.Text('$interval ($formattedDate)', style: pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(thickness: 1, color: PdfColors.grey400),
            pw.SizedBox(height: 20),

            // Summary Cards Block
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildPDFStatCard('Total Revenue', 'PHP ${totalRevenue.toStringAsFixed(2)}', PdfColors.green800),
                _buildPDFStatCard('Completed Orders', '${orders.length}', PdfColors.blue800),
                _buildPDFStatCard('Average Sale', 'PHP ${averageOrderValue.toStringAsFixed(2)}', PdfColors.orange800),
                _buildPDFStatCard('Best Product', popularType, PdfColors.cyan800),
              ],
            ),
            pw.SizedBox(height: 25),

            // Orders Table Title
            pw.Text('Transaction Breakdown', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.grey800)),
            pw.SizedBox(height: 10),

            // Table of Orders
            pw.TableHelper.fromTextArray(
              border: const pw.TableBorder(
                horizontalInside: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
              ),
              headers: ['Order ID', 'Customer', 'Water Type', 'Qty', 'Payment', 'Status', 'Total'],
              data: orders.map((o) {
                return [
                  o.id,
                  o.customerName.length > 15 ? '${o.customerName.substring(0, 12)}...' : o.customerName,
                  o.waterType.replaceAll('19L ', ''),
                  o.quantity.toString(),
                  o.paymentMethod.replaceAll('on Delivery', '').replaceAll('Cash', 'COD'),
                  o.paymentStatus,
                  'PHP ${o.totalAmount.toStringAsFixed(2)}',
                ];
              }).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.blue800),
              cellAlignment: pw.Alignment.centerLeft,
              cellStyle: const pw.TextStyle(fontSize: 8),
              columnWidths: {
                0: const pw.FixedColumnWidth(45),
                1: const pw.FixedColumnWidth(80),
                2: const pw.FixedColumnWidth(70),
                3: const pw.FixedColumnWidth(25),
                4: const pw.FixedColumnWidth(50),
                5: const pw.FixedColumnWidth(40),
                6: const pw.FixedColumnWidth(70),
              },
            ),

            pw.SizedBox(height: 18),

            // 1. 7-Day Simple Moving-Average (SMA) Demand Forecast
            pw.Text(
              '7-Day Moving-Average Demand Forecast',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
            ),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildPDFStatCard('Tomorrow (SMA)', '${sma.projectedTomorrow} jugs', PdfColors.blue800),
                _buildPDFStatCard('Next 7 Days', '${sma.projectedWeekly} jugs', PdfColors.purple800),
                _buildPDFStatCard('Trend / Peak', '${sma.trendLabel} (${sma.peakSlot})', PdfColors.orange800),
                _buildPDFStatCard('Prep (+10%)', '${sma.prepTarget} seals/jugs', PdfColors.green800),
              ],
            ),
            pw.SizedBox(height: 14),

            // 2. Barangay Demand Breakdown
            if (barangays.isNotEmpty) ...[
              pw.Text(
                'Barangay Demand Breakdown',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                  bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
                ),
                headers: ['Barangay / Area', 'Orders', 'Jugs Sold', 'Revenue'],
                data: barangays.take(10).map((b) {
                  return [
                    b.key,
                    b.value.orders.toString(),
                    b.value.jugs.toString(),
                    'PHP ${b.value.revenue.toStringAsFixed(2)}',
                  ];
                }).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.blueGrey800),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
              ),
              pw.SizedBox(height: 14),
            ],

            // 3. Driver Performance KPIs
            if (drivers.isNotEmpty) ...[
              pw.Text(
                'Driver Performance KPIs',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                  bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
                ),
                headers: ['Rider Name', 'Deliveries', 'Collections', 'Jugs', 'Avg Time', 'Revenue'],
                data: drivers.map((d) {
                  final avgMin = d.value.timedCount > 0
                      ? '${(d.value.totalMins / d.value.timedCount).round()} mins'
                      : 'N/A';
                  return [
                    d.key,
                    d.value.deliveries.toString(),
                    d.value.collections.toString(),
                    d.value.jugs.toString(),
                    avgMin,
                    'PHP ${d.value.revenue.toStringAsFixed(2)}',
                  ];
                }).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.teal800),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
              ),
              pw.SizedBox(height: 14),
            ],

            // 4. Product & Jug Type Mix (Slim vs Round)
            pw.Text(
              'Product & Jug Type Mix (Slim vs Round)',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
            ),
            pw.SizedBox(height: 6),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _buildPDFStatCard('5-Gallon Slim', '$slimTotal jugs', PdfColors.blue800),
                _buildPDFStatCard('5-Gallon Round', '$roundTotal jugs', PdfColors.purple800),
                _buildPDFStatCard('Refills', '$purifiedJugQty jugs', PdfColors.green800),
                _buildPDFStatCard('Complete Set', '$setProductQty sets', PdfColors.orange800),
              ],
            ),
            pw.SizedBox(height: 14),

            // 5. Per-Customer Analytics
            if (customers.isNotEmpty) ...[
              pw.Text(
                'Per-Customer Analytics',
                style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: PdfColors.blue900),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                border: const pw.TableBorder(
                  horizontalInside: pw.BorderSide(color: PdfColors.grey200, width: 0.5),
                  bottom: pw.BorderSide(color: PdfColors.grey300, width: 1),
                ),
                headers: ['Customer', 'Orders', 'Total Jugs', 'Slim / Round', 'Total Spend'],
                data: customers.take(15).map((c) {
                  return [
                    c.key,
                    c.value.orders.toString(),
                    c.value.jugs.toString(),
                    '${c.value.slim} / ${c.value.round}',
                    'PHP ${c.value.spend.toStringAsFixed(2)}',
                  ];
                }).toList(),
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.indigo800),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
              ),
            ],

            pw.SizedBox(height: 16),

            // 6. Data Interpretation & Management Recommendations
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(10),
              decoration: pw.BoxDecoration(
                color: PdfColors.blue50,
                borderRadius: pw.BorderRadius.circular(6),
                border: pw.Border.all(color: PdfColors.blue200, width: 1),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'DATA INTERPRETATION & RECOMMENDATIONS',
                    style: pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blue900,
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '- Forecast: Prepare ~${sma.prepTarget} plastic seals & filled jugs before ${sma.peakSlot} (7-day avg: ${sma.smaDaily.toStringAsFixed(1)} jugs/day, trend: ${sma.trendLabel}).',
                    style: const pw.TextStyle(fontSize: 8.2, color: PdfColors.blueGrey900),
                  ),
                  if (barangays.isNotEmpty)
                    pw.Text(
                      '- Top Area: ${barangays.first.key} led with ${barangays.first.value.jugs} jugs (PHP ${barangays.first.value.revenue.toStringAsFixed(2)}). Prioritize dispatch coverage here.',
                      style: const pw.TextStyle(fontSize: 8.2, color: PdfColors.blueGrey900),
                    ),
                  pw.Text(
                    '- Jug Mix: ${slimTotal >= roundTotal ? "5-Gallon Slim" : "5-Gallon Round"} leads demand ($slimTotal Slim vs $roundTotal Round). Keep seals and brand new stock aligned.',
                    style: const pw.TextStyle(fontSize: 8.2, color: PdfColors.blueGrey900),
                  ),
                  if (drivers.isNotEmpty)
                    pw.Text(
                      '- Top Rider: ${drivers.first.key} completed ${drivers.first.value.deliveries} deliveries (${drivers.first.value.jugs} jugs).',
                      style: const pw.TextStyle(fontSize: 8.2, color: PdfColors.blueGrey900),
                    ),
                  if (customers.isNotEmpty)
                    pw.Text(
                      '- Top Customer: ${customers.first.key} spent PHP ${customers.first.value.spend.toStringAsFixed(2)} across ${customers.first.value.orders} order(s).',
                      style: const pw.TextStyle(fontSize: 8.2, color: PdfColors.blueGrey900),
                    ),
                ],
              ),
            ),

            pw.SizedBox(height: 22),
            
            // Signature section
            pw.Align(
              alignment: pw.Alignment.bottomRight,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Container(
                    width: 150,
                    decoration: const pw.BoxDecoration(
                      border: pw.Border(top: pw.BorderSide(color: PdfColors.grey800, width: 1)),
                    ),
                    padding: const pw.EdgeInsets.only(top: 4),
                    child: pw.Center(
                      child: pw.Text('Authorized Signature', style: pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Center(
                    child: pw.Text('Report Generated on ${Helpers.formatDateTime12h(DateTime.now())}', style: pw.TextStyle(fontSize: 7, color: PdfColors.grey500)),
                  ),
                ],
              ),
            ),
          ];
        },
      ),
    );

    return pdf.save();
  }

  /// Displays printing preview layout of the sales report.
  static Future<void> printPDF({
    required List<OrderModel> orders,
    required String interval,
    required String formattedDate,
    List<OrderModel>? allOrders,
    List<OrderModel>? periodAllOrders,
  }) async {
    final pdfBytes = await _generatePDFBytes(
      orders: orders,
      interval: interval,
      formattedDate: formattedDate,
      allOrders: allOrders,
      periodAllOrders: periodAllOrders,
    );

    final sanitizedDate = formattedDate.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = 'Sales_Report_${interval}_$sanitizedDate.pdf';

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: fileName,
    );
  }

  /// Downloads the PDF report file directly to disk.
  static Future<void> downloadPDF({
    required List<OrderModel> orders,
    required String interval,
    required String formattedDate,
    List<OrderModel>? allOrders,
    List<OrderModel>? periodAllOrders,
  }) async {
    final pdfBytes = await _generatePDFBytes(
      orders: orders,
      interval: interval,
      formattedDate: formattedDate,
      allOrders: allOrders,
      periodAllOrders: periodAllOrders,
    );

    final sanitizedDate = formattedDate.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName = 'Sales_Report_${interval}_$sanitizedDate.pdf';

    await dh.downloadBytes(
      bytes: pdfBytes,
      fileName: fileName,
      mimeType: 'application/pdf',
    );
  }

  // Stat card builder for pdf layout
  static pw.Widget _buildPDFStatCard(String label, String value, PdfColor textColor) {
    return pw.Container(
      width: 110,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        color: PdfColors.grey100,
        borderRadius: pw.BorderRadius.circular(6),
        border: pw.Border.all(color: PdfColors.grey300, width: 1),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            label.toUpperCase(),
            style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            value,
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: textColor),
          ),
        ],
      ),
    );
  }
}
