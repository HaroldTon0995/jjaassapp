import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/models/order_model.dart';
import 'package:mobile_app/services/driver_location_service.dart';
import 'package:mobile_app/services/route_optimizer_service.dart';

OrderModel _makeOrder(String id, String name, double lat, double lng) {
  return OrderModel(
    id: id,
    txnId: 'txn_$id',
    customerId: 'cust_$id',
    customerName: name,
    customerPhone: '09170000000',
    deliveryAddress: 'Pinned GPS ($lat, $lng)',
    waterType: 'Purified Water',
    quantity: 2,
    pricePerUnit: 30.0,
    totalAmount: 60.0,
    paymentMethod: 'Cash on Delivery',
    paymentStatus: 'Pending',
    orderStatus: OrderStatus.onDelivery,
    createdAt: DateTime(2026, 12, 18),
    latitude: lat,
    longitude: lng,
  );
}

void main() {
  group('RouteOptimizerService (Nearest-Neighbor + 2-Opt TSP)', () {
    test('Single stop reports 0.00 km saved (no fake floor)', () {
      final orders = [
        _makeOrder('#ORD-1', 'Customer A', 13.2925, 123.7917),
      ];
      final res = RouteOptimizerService.optimize(
        orders: orders,
        startLat: 13.269063,
        startLng: 123.810859,
      );

      expect(res.stops.length, 1);
      expect(res.distanceSavedKm, 0.0);
      expect(res.percentSaved, 0.0);
      expect(res.hasSavings, isFalse);
      expect(res.wasReordered, isFalse);
    });

    test('Zigzag multi-stop route is reordered to strictly shorter path', () {
      // Origin: Bacacay Station (13.269, 123.811)
      // Bad original order zigzags Far -> Near -> Very Far -> Mid
      final orders = [
        _makeOrder('#ORD-FAR', 'Far Stop', 13.3400, 123.7500),
        _makeOrder('#ORD-NEAR', 'Near Stop', 13.2750, 123.8050),
        _makeOrder('#ORD-MID', 'Mid Stop', 13.3050, 123.7800),
      ];
      final res = RouteOptimizerService.optimize(
        orders: orders,
        startLat: 13.269063,
        startLng: 123.810859,
      );

      expect(res.stops.map((s) => s.order.id).toList(), [
        '#ORD-NEAR',
        '#ORD-MID',
        '#ORD-FAR',
      ]);
      expect(res.wasReordered, isTrue);
      expect(res.optimizedDistanceKm, lessThan(res.unoptimizedDistanceKm));
      expect(
        res.distanceSavedKm,
        closeTo(res.unoptimizedDistanceKm - res.optimizedDistanceKm, 1e-6),
      );
      expect(res.percentSaved, greaterThan(20.0));
      expect(res.hasSavings, isTrue);
    });

    test('Already-optimal order reports 0.00 km saved and is never worsened', () {
      final orders = [
        _makeOrder('#ORD-1', 'Stop 1', 13.2750, 123.8050),
        _makeOrder('#ORD-2', 'Stop 2', 13.2950, 123.7900),
        _makeOrder('#ORD-3', 'Stop 3', 13.3200, 123.7700),
      ];
      final res = RouteOptimizerService.optimize(
        orders: orders,
        startLat: 13.269063,
        startLng: 123.810859,
      );

      expect(res.optimizedDistanceKm, lessThanOrEqualTo(res.unoptimizedDistanceKm));
      expect(res.distanceSavedKm, 0.0);
      expect(res.hasSavings, isFalse);
    });

    test('2-Opt improves a crossing-segment multi-stop tour', () {
      // Origin at (0, 0). Greedy Nearest Neighbor can pick a sub-optimal jump
      // that 2-Opt untangles cleanly.
      final orders = [
        _makeOrder('#ORD-A', 'A', 13.270, 123.820),
        _makeOrder('#ORD-B', 'B', 13.270, 123.800),
        _makeOrder('#ORD-C', 'C', 13.290, 123.825),
        _makeOrder('#ORD-D', 'D', 13.290, 123.795),
        _makeOrder('#ORD-E', 'E', 13.260, 123.840),
      ];
      final res = RouteOptimizerService.optimize(
        orders: orders,
        startLat: 13.269063,
        startLng: 123.810859,
      );

      expect(res.stops.length, 5);
      expect(res.optimizedDistanceKm, lessThan(res.unoptimizedDistanceKm));
      expect(res.hasSavings, isTrue);
    });

    test('OrderModel extracts pinned GPS from deliveryAddress when columns are null', () {
      final parsedPlain = OrderModel.parseCoordsFromAddress(
        'Pinned GPS Delivery (13.267192, 123.818046) [BORROWED_SLIM:1]',
      );
      expect(parsedPlain, isNotNull);
      expect(parsedPlain!.lat, closeTo(13.267192, 1e-6));
      expect(parsedPlain.lng, closeTo(123.818046, 1e-6));

      final parsedLabeled = OrderModel.parseCoordsFromAddress(
        'Purok 2, Brgy. Hindi, Bacacay, Albay (GPS: 13.292500, 123.791700)',
      );
      expect(parsedLabeled, isNotNull);
      expect(parsedLabeled!.lat, closeTo(13.2925, 1e-6));
      expect(parsedLabeled.lng, closeTo(123.7917, 1e-6));

      final noPin = OrderModel.parseCoordsFromAddress(
        'Purok 2, Brgy. Hindi, Bacacay, Albay',
      );
      expect(noPin, isNull);

      expect(
        OrderModel.formatFriendlyAddress(
          'Pinned GPS Delivery (13.259222, 123.807153), Brgy. Banao, Bacacay, Albay',
        ),
        'Pin Delivery • Brgy. Banao, Bacacay, Albay',
      );
      expect(
        OrderModel.formatFriendlyAddress(
          'Pinned GPS Delivery (13.267192, 123.818046) [BORROWED_SLIM:1]',
        ),
        'Pin Delivery',
      );
    });

    test('DriverLocationRecord encodes and parses synced multi-stop route cleanly', () {
      final encoded = DriverLocationRecord.encodeActiveRoute(
        focusedOrderId: '#ORD-2',
        orderedOrderIds: ['#ORD-2', '#ORD-3', '#ORD-1'],
        isOptimized: true,
      );
      expect(encoded, '#ORD-2|opt:#ORD-2,#ORD-3,#ORD-1');

      final rec = DriverLocationRecord.fromJson({
        'driver_id': 'drv_1',
        'driver_name': 'Tonton Borbo',
        'lat': 13.2912,
        'lng': 123.6174,
        'is_online': true,
        'active_order_id': encoded,
      });
      expect(rec.primaryOrderId, '#ORD-2');
      expect(rec.isOptimizedRoute, isTrue);
      expect(rec.syncedRouteOrderIds, ['#ORD-2', '#ORD-3', '#ORD-1']);

      final plainRec = DriverLocationRecord.fromJson({
        'driver_id': 'drv_1',
        'driver_name': 'Tonton Borbo',
        'lat': 13.2912,
        'lng': 123.6174,
        'is_online': true,
        'active_order_id': '#ORD-99',
      });
      expect(plainRec.primaryOrderId, '#ORD-99');
      expect(plainRec.syncedRouteOrderIds, isEmpty);
    });
  });
}
