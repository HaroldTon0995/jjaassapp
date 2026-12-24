import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/constants/app_constants.dart';
import '../models/order_model.dart';
import '../services/location_service.dart';
import '../services/inventory_storage.dart';
import '../services/delivery_issue_service.dart';

class OrderProvider extends ChangeNotifier {
  final List<OrderModel> _orders = [];
  final List<Map<String, dynamic>> _manualBorrows = [];
  final Map<String, double> _driverCashedOutEarnings = {};
  final Set<String> _deletedProductIds = {};
  final Map<String, DateTime> _recentlyDeletedProductAt = {};
  bool _isLoading = false;
  Timer? _pollingTimer;

  Set<String> get deletedProductIds => Set.unmodifiable(_deletedProductIds);

  // Helpers for category visual styling
  static Color defaultColorForCategory(String category) {
    switch (category) {
      case 'water':
        return Colors.blue;
      case 'bottled':
        return Colors.cyan;
      case 'container':
        return Colors.indigo;
      case 'seal':
        return Colors.teal;
      default:
        return Colors.blueGrey;
    }
  }

  static IconData defaultIconForCategory(String category) {
    switch (category) {
      case 'water':
        return Icons.water_drop_rounded;
      case 'bottled':
        return Icons.local_drink_rounded;
      case 'container':
        return Icons.inventory_2_rounded;
      case 'seal':
        return Icons.verified_rounded;
      default:
        return Icons.inventory_2_rounded;
    }
  }

  // Shared dynamic inventory items catalog (Water Refills, Containers & Bottles, Accessories)
  // Clean initialization: stocks start at 0.0 until configured by the Admin or loaded from storage.
  final List<Map<String, dynamic>> _inventoryItems = [
    {
      'id': 'prod_purified',
      'name': 'Purified Water',
      'category': 'water',
      'unit': 'Gallons',
      'price': 30.0,
      'stock': 999999.0,
      'capacity': 999999.0,
      'color': Colors.blue,
      'icon': Icons.water_drop_rounded,
      'description': 'Purified drinking water refill (Always available)',
      'is_refill': true,
      'is_active': true,
    },
    {
      'id': 'prod_set_a',
      'name': 'Complete Set',
      'category': 'water',
      'unit': 'Sets',
      'price': 230.0,
      'stock': 30.0,
      'capacity': 50.0,
      'color': Color(0xFF0284C7),
      'icon': Icons.inventory_2_rounded,
      'description': 'Brand new 5-gallon jug filled with pure drinking water',
      'is_refill': true,
      'is_active': true,
    },
    {
      'id': 'brand_new_slim',
      'name': 'Brand New 5-Gallon Slim',
      'category': 'container',
      'unit': 'Units',
      'price': 230.0,
      'costPrice': 130.0,
      'stock': 0.0,
      'capacity': 50.0,
      'color': Colors.blue,
      'icon': Icons.local_drink_rounded,
      'image': 'assets/images/slim_container.jpg',
      'description': 'Separate stock of brand new slim gallons for Complete Set sales',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'brand_new_round',
      'name': 'Brand New 5-Gallon Round',
      'category': 'container',
      'unit': 'Units',
      'price': 230.0,
      'costPrice': 130.0,
      'stock': 0.0,
      'capacity': 50.0,
      'color': Colors.indigo,
      'icon': Icons.crop_portrait_rounded,
      'image': 'assets/images/round_container.jpg',
      'description': 'Separate stock of brand new round gallons for Complete Set sales',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'item_slim_gallon',
      'name': '5-Gallon Slim Container',
      'category': 'container',
      'unit': 'Units',
      'price': 220.0,
      'stock': 0.0,
      'capacity': 100.0,
      'color': Colors.indigo,
      'icon': Icons.local_drink_rounded,
      'image': 'assets/images/slim_container.jpg',
      'description': 'BPA-free durable slim poly-carbonate gallon jug',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'item_round_gallon',
      'name': '5-Gallon Round Container',
      'category': 'container',
      'unit': 'Units',
      'price': 200.0,
      'stock': 0.0,
      'capacity': 100.0,
      'color': Colors.deepPurple,
      'icon': Icons.crop_portrait_rounded,
      'image': 'assets/images/round_container.jpg',
      'description': 'Heavy-duty standard round water bottle',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'seal_faucet',
      'name': 'Faucet Seal (Slim Gallon)',
      'category': 'seal',
      'unit': 'Pieces',
      'price': 0.0,
      'stock': 500.0,
      'capacity': 1000.0,
      'color': Colors.teal,
      'icon': Icons.verified_rounded,
      'description': 'Heat-shrink plastic faucet seal consumed per Slim Gallon refill',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'seal_big_cap',
      'name': 'Big Cap Seal (Slim Gallon)',
      'category': 'seal',
      'unit': 'Pieces',
      'price': 0.0,
      'stock': 500.0,
      'capacity': 1000.0,
      'color': Colors.teal,
      'icon': Icons.verified_rounded,
      'description': 'Heat-shrink plastic big cap seal consumed per Slim Gallon refill',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'seal_small_cap',
      'name': 'Small Cap Seal (Slim Gallon)',
      'category': 'seal',
      'unit': 'Pieces',
      'price': 0.0,
      'stock': 500.0,
      'capacity': 1000.0,
      'color': Colors.teal,
      'icon': Icons.verified_rounded,
      'description': 'Heat-shrink plastic small cap seal consumed per Slim Gallon refill',
      'is_refill': false,
      'is_active': true,
    },
    {
      'id': 'seal_round_cap',
      'name': 'Round Jug Cap Seal (Round Gallon)',
      'category': 'seal',
      'unit': 'Pieces',
      'price': 0.0,
      'stock': 500.0,
      'capacity': 1000.0,
      'color': Colors.cyan,
      'icon': Icons.verified_rounded,
      'description': 'Heat-shrink plastic cap seal consumed per Round Gallon refill',
      'is_refill': false,
      'is_active': true,
    },
  ];

  int _emptyContainerStocks = 50;
  int _refilledContainerStocks = 50;

  int get emptyContainerStocks => _emptyContainerStocks;
  int get refilledContainerStocks => _refilledContainerStocks;

  void adjustContainerReserves({int emptyChange = 0, int refilledChange = 0}) {
    _emptyContainerStocks = max(0, _emptyContainerStocks + emptyChange);
    _refilledContainerStocks = max(0, _refilledContainerStocks + refilledChange);
    notifyListeners();
    InventoryStorage.saveReserves(_emptyContainerStocks, _refilledContainerStocks);
  }

  void setContainerReserves({required int emptyStocks, required int refilledStocks}) {
    _emptyContainerStocks = max(0, emptyStocks);
    _refilledContainerStocks = max(0, refilledStocks);
    notifyListeners();
    InventoryStorage.saveReserves(_emptyContainerStocks, _refilledContainerStocks);
  }

  void setInventoryStockAndCapacity(
    String id, {
    required double stock,
    required double capacity,
    double? price,
    String? name,
  }) {
    final idx = _inventoryItems.indexWhere((p) => p['id'] == id);
    if (idx != -1) {
      final safeCapacity = max(capacity, stock);
      _inventoryItems[idx]['stock'] = max(0.0, stock);
      _inventoryItems[idx]['capacity'] = safeCapacity;
      if (price != null) _inventoryItems[idx]['price'] = price;
      if (name != null && name.isNotEmpty) _inventoryItems[idx]['name'] = name;

      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
    }
  }

  void updateProductImage(String id, String imageUrl) {
    final idx = _inventoryItems.indexWhere((p) => p['id'] == id);
    if (idx != -1) {
      _inventoryItems[idx]['image_url'] = imageUrl;
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
    }
  }

  void setAllInventoryLevels(
    List<Map<String, dynamic>> itemsList, {
    int? emptyReserves,
    int? refilledReserves,
  }) {
    for (final updated in itemsList) {
      final id = updated['id'];
      final idx = _inventoryItems.indexWhere((p) => p['id'] == id);
      if (idx != -1) {
        final stock = (updated['stock'] as num?)?.toDouble() ?? 0.0;
        final cap = (updated['capacity'] as num?)?.toDouble() ?? stock;
        _inventoryItems[idx]['stock'] = max(0.0, stock);
        _inventoryItems[idx]['capacity'] = max(cap, stock);
        if (updated['price'] != null) {
          _inventoryItems[idx]['price'] = (updated['price'] as num).toDouble();
        }
        if (updated['name'] != null) {
          _inventoryItems[idx]['name'] = updated['name'];
        }
        _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
      }
    }

    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
  }

  List<Map<String, dynamic>> get inventoryItems => _inventoryItems;

  List<Map<String, dynamic>> get refillProducts =>
      _inventoryItems.where((i) {
        final active = (i['is_active'] ?? true) == true;
        final id = i['id']?.toString() ?? '';
        final lowerName = i['name'].toString().toLowerCase();
        final isRefill = i['is_refill'] == true ||
            id == 'prod_set_a' ||
            lowerName.contains('complete set') ||
            (i['category'] == 'water' &&
                (i['unit']?.toString().toLowerCase() == 'gallons' ||
                    lowerName.contains('refill') ||
                    lowerName.contains('19l')));
        return active && isRefill;
      }).toList();

  List<Map<String, dynamic>> get standaloneProducts =>
      _inventoryItems.where((i) {
        final active = (i['is_active'] ?? true) == true;
        final id = i['id']?.toString() ?? '';
        final name = (i['name']?.toString() ?? '').toLowerCase();
        final isCoreJug = id == 'item_slim_gallon' ||
            id == 'item_round_gallon' ||
            name == '5-gallon slim container' ||
            name == '5-gallon round container';
        final isRefill = i['is_refill'] == true ||
            id == 'prod_set_a' ||
            name.contains('complete set') ||
            (i['category'] == 'water' &&
                (i['unit']?.toString().toLowerCase() == 'gallons' ||
                    name.contains('refill') ||
                    name.contains('19l')));
        final isSeal = i['category'] == 'seal';
        return active && !isCoreJug && !isRefill && !isSeal;
      }).toList();

  List<Map<String, dynamic>> get waterProducts {
    final refills = refillProducts;
    if (refills.isNotEmpty) return refills;
    return _inventoryItems.where((i) => i['category'] == 'water' && (i['is_active'] ?? true) == true).toList();
  }

  void addInventoryItem({
    required String name,
    required String category,
    required String unit,
    required double price,
    double costPrice = 0.0,
    required double stock,
    required double capacity,
    required Color color,
    required IconData icon,
    String description = '',
    String imageUrl = '',
    bool isActive = true,
    bool isRefill = false,
  }) {
    final bool calculatedIsRefill = isRefill ||
        (category == 'water' &&
            (unit.toLowerCase() == 'gallons' ||
                name.toLowerCase().contains('refill') ||
                name.toLowerCase().contains('19l')));
    final newItem = {
      'id': 'item_${DateTime.now().millisecondsSinceEpoch}',
      'name': name,
      'category': category,
      'unit': unit,
      'price': price,
      'costPrice': costPrice,
      'stock': stock,
      'capacity': capacity,
      'color': color,
      'icon': icon,
      'description': description,
      'image_url': imageUrl,
      'is_refill': calculatedIsRefill,
      'is_active': isActive,
    };
    _deletedProductIds.remove(newItem['id']);
    InventoryStorage.saveDeletedProductIds(_deletedProductIds);
    _inventoryItems.add(newItem);
    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
    _syncInventoryToSupabase(newItem, action: 'insert');
  }

  void addWaterProduct({
    required String name,
    required double price,
    required double stock,
    required double capacity,
    required Color color,
    required IconData icon,
    String description = '',
    bool isActive = true,
    bool isRefill = true,
  }) {
    addInventoryItem(
      name: name,
      category: 'water',
      unit: 'Gallons',
      price: price,
      stock: stock,
      capacity: capacity,
      color: color,
      icon: icon,
      description: description.isNotEmpty ? description : 'Water Refill Product',
      isActive: isActive,
      isRefill: isRefill,
    );
  }

  void updateInventoryItem({
    required String id,
    required String name,
    required String category,
    required String unit,
    required double price,
    double? costPrice,
    required double stock,
    required double capacity,
    required Color color,
    required IconData icon,
    String description = '',
    String? imageUrl,
    bool isActive = true,
    bool? isRefill,
  }) {
    final idx = _inventoryItems.indexWhere((p) => p['id'] == id);
    if (idx != -1) {
      final bool calculatedIsRefill = isRefill ??
          (_inventoryItems[idx]['is_refill'] == true ||
              (category == 'water' &&
                  (unit.toLowerCase() == 'gallons' ||
                      name.toLowerCase().contains('refill') ||
                      name.toLowerCase().contains('19l'))));
      _inventoryItems[idx] = {
        'id': id,
        'name': name,
        'category': category,
        'unit': unit,
        'price': price,
        'costPrice': costPrice ??
            ((_inventoryItems[idx]['costPrice'] as num?)?.toDouble() ?? 0.0),
        'stock': stock,
        'capacity': capacity,
        'color': color,
        'icon': icon,
        'description': description,
        'image_url': imageUrl ?? (_inventoryItems[idx]['image_url']?.toString() ?? ''),
        'is_refill': calculatedIsRefill,
        'is_active': isActive,
      };
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
    }
  }

  void deleteInventoryItem(String id) {
    _deletedProductIds.add(id);
    _recentlyDeletedProductAt[id] = DateTime.now();
    _inventoryItems.removeWhere((p) => p['id'] == id);
    notifyListeners();
    InventoryStorage.saveDeletedProductIds(_deletedProductIds);
    InventoryStorage.saveInventory(_inventoryItems);
    _syncInventoryToSupabase({'id': id}, action: 'delete');
  }

  void deleteInventoryItems(List<String> ids) {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final now = DateTime.now();
    _deletedProductIds.addAll(idSet);
    for (final id in idSet) {
      _recentlyDeletedProductAt[id] = now;
    }
    _inventoryItems.removeWhere((p) => idSet.contains(p['id']));
    notifyListeners();
    InventoryStorage.saveDeletedProductIds(_deletedProductIds);
    InventoryStorage.saveInventory(_inventoryItems);
    for (final id in idSet) {
      _syncInventoryToSupabase({'id': id}, action: 'delete');
    }
  }

  final List<Map<String, dynamic>> _restockLogs = [];
  List<Map<String, dynamic>> get restockLogs => List.unmodifiable(_restockLogs);

  void restockInventoryItem(
    String id,
    double amount, {
    String? restockedBy,
    String? notes,
  }) {
    final idx = _inventoryItems.indexWhere((p) => p['id'] == id);
    if (idx != -1) {
      final capacity = (_inventoryItems[idx]['capacity'] as num).toDouble();
      final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
      final newStock = currentStock + amount;
      final newCapacity = max(capacity, newStock);
      _inventoryItems[idx]['capacity'] = newCapacity;
      _inventoryItems[idx]['stock'] = newStock;

      final logEntry = {
        'id': 'restock_${DateTime.now().millisecondsSinceEpoch}',
        'itemId': id,
        'itemName': _inventoryItems[idx]['name'],
        'amount': amount,
        'previousStock': currentStock,
        'newStock': newStock,
        'unit': _inventoryItems[idx]['unit'] ?? 'Units',
        'timestamp': DateTime.now(),
        'restockedBy': restockedBy ?? 'Administrator',
        'notes': notes ?? 'Inventory stock replenished',
      };
      _restockLogs.insert(0, logEntry);

      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      InventoryStorage.saveRestockLogs(_restockLogs);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
      _syncRestockLogToSupabase(logEntry);
    }
  }

  void refillWaterProduct(String id, double amount) {
    restockInventoryItem(id, amount);
  }
  final Set<String> _returnedGallonOrderIds = {};

  bool isGallonReturned(String orderId) => _returnedGallonOrderIds.contains(orderId);

  // Gallon remaining stock getters
  double get remainingSlimGallons {
    final item = _inventoryItems.firstWhere(
      (i) =>
          i['id'] == 'item_slim_gallon' ||
          (i['id'] != 'brand_new_slim' &&
              i['category'] == 'container' &&
              i['name'].toString().toLowerCase().contains('slim') &&
              !i['name'].toString().toLowerCase().startsWith('brand new')),
      orElse: () => {'stock': 0.0},
    );
    return (item['stock'] as num).toDouble();
  }

  double get remainingRoundGallons {
    final item = _inventoryItems.firstWhere(
      (i) =>
          i['id'] == 'item_round_gallon' ||
          (i['id'] != 'brand_new_round' &&
              i['category'] == 'container' &&
              i['name'].toString().toLowerCase().contains('round') &&
              !i['name'].toString().toLowerCase().startsWith('brand new')),
      orElse: () => {'stock': 0.0},
    );
    return (item['stock'] as num).toDouble();
  }

  double get slimGallonCapacity {
    final item = _inventoryItems.firstWhere(
      (i) =>
          i['id'] == 'item_slim_gallon' ||
          (i['id'] != 'brand_new_slim' &&
              i['category'] == 'container' &&
              i['name'].toString().toLowerCase().contains('slim') &&
              !i['name'].toString().toLowerCase().startsWith('brand new')),
      orElse: () => {'capacity': 100.0},
    );
    final cap = (item['capacity'] as num).toDouble();
    return cap > 0 ? cap : 100.0;
  }

  double get roundGallonCapacity {
    final item = _inventoryItems.firstWhere(
      (i) =>
          i['id'] == 'item_round_gallon' ||
          (i['id'] != 'brand_new_round' &&
              i['category'] == 'container' &&
              i['name'].toString().toLowerCase().contains('round') &&
              !i['name'].toString().toLowerCase().startsWith('brand new')),
      orElse: () => {'capacity': 100.0},
    );
    final cap = (item['capacity'] as num).toDouble();
    return cap > 0 ? cap : 100.0;
  }

  // Bulk Water Reservoir (Liters) Getters
  double get waterReservoirLiters {
    final item = _inventoryItems.firstWhere(
      (i) => i['id'] == 'prod_purified' || i['category'] == 'water',
      orElse: () => {'stock': 10000.0},
    );
    return (item['stock'] as num).toDouble();
  }

  double get waterReservoirCapacity {
    final item = _inventoryItems.firstWhere(
      (i) => i['id'] == 'prod_purified' || i['category'] == 'water',
      orElse: () => {'capacity': 10000.0},
    );
    final cap = (item['capacity'] as num).toDouble();
    return cap > 0 ? cap : 10000.0;
  }

  int get availableRefillsCount {
    return (waterReservoirLiters / 19.0).floor();
  }

  Future<void> refillBulkWaterReservoir(double liters, {String? notes}) async {
    final idx = _inventoryItems.indexWhere((i) => i['id'] == 'prod_purified' || i['category'] == 'water');
    if (idx != -1) {
      final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
      final capacity = (_inventoryItems[idx]['capacity'] as num).toDouble();
      final newStock = min(capacity, currentStock + liters);
      _inventoryItems[idx]['stock'] = newStock;

      final logEntry = {
        'id': 'water_refill_${DateTime.now().millisecondsSinceEpoch}',
        'itemId': 'prod_purified',
        'itemName': 'Purified Water Reservoir',
        'amount': liters,
        'previousStock': currentStock,
        'newStock': newStock,
        'unit': 'Liters',
        'timestamp': DateTime.now(),
        'restockedBy': 'Station Administrator',
        'notes': notes ?? 'Bulk water filtration tank replenishment (+${liters.toInt()}L)',
      };
      _restockLogs.insert(0, logEntry);
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      InventoryStorage.saveRestockLogs(_restockLogs);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
      _syncRestockLogToSupabase(logEntry);
    }
  }

  // Borrowed gallons list
  List<Map<String, dynamic>> get customerBorrows {
    final list = <Map<String, dynamic>>[];
    for (final order in _orders) {
      if (order.orderStatus == OrderStatus.cancelled) continue;
      if (order.isCollectionJob) continue;

      final lower = order.waterType.toLowerCase();
      final isNewContainerSale =
          lower.contains('complete set') ||
          lower.contains('set a') ||
          lower.contains('new container');
      if (isNewContainerSale) continue; // Brand new container purchase, customer did not borrow

      // Only orders that are explicitly marked as borrowing containers, or contain borrowed tag
      if (!order.isBorrowingContainers && !order.deliveryAddress.contains('[BORROWED_')) {
        continue;
      }

      final isReturned = order.isGallonReturned ||
          _returnedGallonOrderIds.contains(order.id) ||
          _returnedGallonOrderIds.contains(order.txnId) ||
          order.deliveryAddress.contains('[GALLONS_RETURNED]') ||
          (order.deliveryNote?.contains('[GALLONS_RETURNED]') ?? false);

      final int slimCount = order.borrowedSlimCount ?? 0;
      final int roundCount = order.borrowedRoundCount ?? 0;

      if (order.isBorrowingContainers && (slimCount > 0 || roundCount > 0)) {
        final bool isSlimReturned = isReturned ||
            slimCount == 0 ||
            _returnedGallonOrderIds.contains('${order.id}_slim') ||
            _returnedGallonOrderIds.contains('${order.txnId}_slim');

        final bool isRoundReturned = isReturned ||
            roundCount == 0 ||
            _returnedGallonOrderIds.contains('${order.id}_round') ||
            _returnedGallonOrderIds.contains('${order.txnId}_round');

        if (slimCount > 0) {
          list.add({
            'orderId': order.id,
            'txnId': order.txnId,
            'customerId': order.customerId,
            'customerName': order.customerName,
            'customerPhone': order.customerPhone,
            'deliveryAddress': order.deliveryAddress,
            'gallonType': '5-Gallon Slim',
            'quantity': slimCount,
            'orderStatus': order.orderStatus,
            'borrowedAt': order.createdAt,
            'isReturned': isSlimReturned,
            'isBulkBorrow': true,
          });
        }
        if (roundCount > 0) {
          list.add({
            'orderId': order.id,
            'txnId': order.txnId,
            'customerId': order.customerId,
            'customerName': order.customerName,
            'customerPhone': order.customerPhone,
            'deliveryAddress': order.deliveryAddress,
            'gallonType': '5-Gallon Round',
            'quantity': roundCount,
            'orderStatus': order.orderStatus,
            'borrowedAt': order.createdAt,
            'isReturned': isRoundReturned,
            'isBulkBorrow': true,
          });
        }
        continue;
      }

      final slimMatch = RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(lower);
      final roundMatch = RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(lower);
      final int slimQty = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
      final int roundQty = roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;

      if (slimQty > 0 && roundQty > 0) {
        list.add({
          'orderId': order.id,
          'txnId': order.txnId,
          'customerId': order.customerId,
          'customerName': order.customerName,
          'customerPhone': order.customerPhone,
          'deliveryAddress': order.deliveryAddress,
          'gallonType': '5-Gallon Slim',
          'quantity': slimQty,
          'orderStatus': order.orderStatus,
          'borrowedAt': order.createdAt,
          'isReturned': isReturned,
        });
        list.add({
          'orderId': order.id,
          'txnId': order.txnId,
          'customerId': order.customerId,
          'customerName': order.customerName,
          'customerPhone': order.customerPhone,
          'deliveryAddress': order.deliveryAddress,
          'gallonType': '5-Gallon Round',
          'quantity': roundQty,
          'orderStatus': order.orderStatus,
          'borrowedAt': order.createdAt,
          'isReturned': isReturned,
        });
      } else {
        String gallonType = '5-Gallon Slim';
        if (roundQty > 0 || lower.contains('round')) {
          gallonType = '5-Gallon Round';
        }
        list.add({
          'orderId': order.id,
          'txnId': order.txnId,
          'customerId': order.customerId,
          'customerName': order.customerName,
          'customerPhone': order.customerPhone,
          'deliveryAddress': order.deliveryAddress,
          'gallonType': gallonType,
          'quantity': order.quantity,
          'orderStatus': order.orderStatus,
          'borrowedAt': order.createdAt,
          'isReturned': isReturned,
        });
      }
    }
    // Include manual admin-recorded customer_borrows
    for (final mb in _manualBorrows) {
      final int slimQty = (mb['slim_qty'] as num?)?.toInt() ?? 0;
      final int roundQty = (mb['round_qty'] as num?)?.toInt() ?? 0;
      final bool isReturned = mb['is_returned'] == true;
      final String mbId = (mb['id'] ?? '').toString();
      final String shortRef =
          mbId.length >= 6 ? mbId.substring(0, 6).toUpperCase() : mbId;
      final DateTime borrowedAt = DateTime.tryParse(
            (mb['created_at'] ?? '').toString(),
          )?.toLocal() ??
          DateTime.now();
      if (slimQty > 0) {
        list.add({
          'orderId': 'manual_$mbId',
          'manualBorrowId': mbId,
          'isManualBorrow': true,
          'txnId': 'BORROW-$shortRef',
          'customerId': (mb['customer_id'] ?? '').toString(),
          'customerName': (mb['customer_name'] ?? 'Walk-in Customer').toString(),
          'customerPhone': (mb['customer_phone'] ?? '').toString(),
          'deliveryAddress': (mb['delivery_address'] ?? 'Station Walk-in').toString(),
          'notes': (mb['notes'] ?? '').toString(),
          'gallonType': '5-Gallon Slim',
          'quantity': slimQty,
          'orderStatus': OrderStatus.completed,
          'borrowedAt': borrowedAt,
          'isReturned': isReturned,
        });
      }
      if (roundQty > 0) {
        list.add({
          'orderId': 'manual_$mbId',
          'manualBorrowId': mbId,
          'isManualBorrow': true,
          'txnId': 'BORROW-$shortRef',
          'customerId': (mb['customer_id'] ?? '').toString(),
          'customerName': (mb['customer_name'] ?? 'Walk-in Customer').toString(),
          'customerPhone': (mb['customer_phone'] ?? '').toString(),
          'deliveryAddress': (mb['delivery_address'] ?? 'Station Walk-in').toString(),
          'notes': (mb['notes'] ?? '').toString(),
          'gallonType': '5-Gallon Round',
          'quantity': roundQty,
          'orderStatus': OrderStatus.completed,
          'borrowedAt': borrowedAt,
          'isReturned': isReturned,
        });
      }
    }
    list.sort((a, b) {
      final da = a['borrowedAt'] as DateTime? ?? DateTime(2000);
      final db = b['borrowedAt'] as DateTime? ?? DateTime(2000);
      return db.compareTo(da);
    });
    return list;
  }

  int get totalActiveBorrowedGallons {
    return customerBorrows
        .where((b) => b['isReturned'] == false)
        .fold<int>(0, (sum, b) => sum + (b['quantity'] as int));
  }

  int get activeSlimBorrowedGallons {
    return customerBorrows
        .where((b) => b['isReturned'] == false && (b['gallonType'] as String).contains('Slim'))
        .fold<int>(0, (sum, b) => sum + (b['quantity'] as int));
  }

  int get activeRoundBorrowedGallons {
    return customerBorrows
        .where((b) => b['isReturned'] == false && (b['gallonType'] as String).contains('Round'))
        .fold<int>(0, (sum, b) => sum + (b['quantity'] as int));
  }

  void returnBorrowedGallons({
    required String orderId,
    required String gallonType,
    required int quantity,
    String? customerName,
  }) {
    final lower = gallonType.toLowerCase();
    final String matchedId = lower.contains('round') ? 'item_round_gallon' : 'item_slim_gallon';
    final idx = _inventoryItems.indexWhere(
      (p) => p['id'] == matchedId || p['name'].toString().toLowerCase().contains(matchedId.contains('slim') ? 'slim' : 'round'),
    );
    if (idx != -1) {
        final capacity = (_inventoryItems[idx]['capacity'] as num).toDouble();
        final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
        final newStock = currentStock + quantity;
        final newCapacity = max(capacity, newStock);
        _inventoryItems[idx]['capacity'] = newCapacity;
        _inventoryItems[idx]['stock'] = newStock;
        _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');

        final logEntry = {
          'id': 'return_${DateTime.now().millisecondsSinceEpoch}',
          'itemId': matchedId,
          'itemName': _inventoryItems[idx]['name'],
          'amount': quantity.toDouble(),
          'previousStock': currentStock,
          'newStock': newStock,
          'unit': _inventoryItems[idx]['unit'] ?? 'Units',
          'timestamp': DateTime.now(),
          'restockedBy': customerName != null ? 'Return from $customerName' : 'Customer Container Return',
          'notes': 'Order reference: $orderId',
        };
        _restockLogs.insert(0, logEntry);
        _syncRestockLogToSupabase(logEntry);
      }

    _returnedGallonOrderIds.add(orderId);
    if (orderId.startsWith('manual_')) {
      final mbId = orderId.substring('manual_'.length);
      final mbIdx = _manualBorrows.indexWhere((b) => b['id']?.toString() == mbId);
      if (mbIdx != -1) {
        _manualBorrows[mbIdx]['is_returned'] = true;
        _manualBorrows[mbIdx]['returned_at'] = DateTime.now().toIso8601String();
      }
      if (_isSupabaseConfigured) {
        try {
          Supabase.instance.client
              .from('customer_borrows')
              .update({
                'is_returned': true,
                'returned_at': DateTime.now().toUtc().toIso8601String(),
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('id', mbId)
              .catchError((_) {});
        } catch (_) {}
      }
    }
    final orderIdx = _orders.indexWhere((o) => o.id == orderId);
    if (orderIdx != -1) {
      _orders[orderIdx].isBorrowingContainers = false;
      _orders[orderIdx].isGallonReturned = true;
      if (_isSupabaseConfigured) {
        try {
          final client = Supabase.instance.client;
          client.from('orders').update({
            'isBorrowingContainers': false,
            'isGallonReturned': true,
          }).eq('id', orderId).catchError((_) {
            final safeAddr = _orders[orderIdx].deliveryAddress.contains('[GALLONS_RETURNED]')
                ? _orders[orderIdx].deliveryAddress
                : '${_orders[orderIdx].deliveryAddress} [GALLONS_RETURNED]';
            _orders[orderIdx].deliveryAddress = safeAddr;
            client.from('orders').update({'deliveryAddress': safeAddr}).eq('id', orderId).catchError((_) {});
          });
        } catch (_) {}
      }
    }
    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
    InventoryStorage.saveRestockLogs(_restockLogs);
    InventoryStorage.saveReturnedGallonOrders(_returnedGallonOrderIds);
  }

  Future<void> collectDriverReturnedGallons({
    required String orderId,
    required String customerName,
    required int slimCount,
    required int roundCount,
    required String driverName,
    String? notes,
  }) async {
    // 1. Replenish Slim stock if collected
    if (slimCount > 0) {
      final slimIdx = _inventoryItems.indexWhere((p) => p['id'] == 'item_slim_gallon');
      if (slimIdx != -1) {
        final currentStock = (_inventoryItems[slimIdx]['stock'] as num).toDouble();
        final newStock = currentStock + slimCount;
        final capacity = (_inventoryItems[slimIdx]['capacity'] as num).toDouble();
        _inventoryItems[slimIdx]['stock'] = newStock;
        _inventoryItems[slimIdx]['capacity'] = max(capacity, newStock);
        await _syncInventoryToSupabase(_inventoryItems[slimIdx], action: 'update');

        final logEntry = {
          'id': 'return_slim_${DateTime.now().millisecondsSinceEpoch}',
          'itemId': 'item_slim_gallon',
          'itemName': '5-Gallon Slim Container',
          'amount': slimCount.toDouble(),
          'previousStock': currentStock,
          'newStock': newStock,
          'unit': 'Units',
          'timestamp': DateTime.now(),
          'restockedBy': 'Driver $driverName (Collected from $customerName)',
          'notes': notes ?? 'Order reference: $orderId - Gallon return collected',
        };
        _restockLogs.insert(0, logEntry);
        await _syncRestockLogToSupabase(logEntry);
      }
    }

    // 2. Replenish Round stock if collected
    if (roundCount > 0) {
      final roundIdx = _inventoryItems.indexWhere((p) => p['id'] == 'item_round_gallon');
      if (roundIdx != -1) {
        final currentStock = (_inventoryItems[roundIdx]['stock'] as num).toDouble();
        final newStock = currentStock + roundCount;
        final capacity = (_inventoryItems[roundIdx]['capacity'] as num).toDouble();
        _inventoryItems[roundIdx]['stock'] = newStock;
        _inventoryItems[roundIdx]['capacity'] = max(capacity, newStock);
        await _syncInventoryToSupabase(_inventoryItems[roundIdx], action: 'update');

        final logEntry = {
          'id': 'return_round_${DateTime.now().millisecondsSinceEpoch}',
          'itemId': 'item_round_gallon',
          'itemName': '5-Gallon Round Container',
          'amount': roundCount.toDouble(),
          'previousStock': currentStock,
          'newStock': newStock,
          'unit': 'Units',
          'timestamp': DateTime.now(),
          'restockedBy': 'Driver $driverName (Collected from $customerName)',
          'notes': notes ?? 'Order reference: $orderId - Gallon return collected',
        };
        _restockLogs.insert(0, logEntry);
        await _syncRestockLogToSupabase(logEntry);
      }
    }

    // 3. Update the customer's borrow record & reduce outstanding debt in memory and in Supabase
    int targetIdx = _orders.indexWhere((o) => o.id == orderId || o.txnId == orderId);
    if (targetIdx == -1) {
      targetIdx = _orders.indexWhere((o) =>
          (o.customerId == orderId ||
           o.customerName.trim().toLowerCase() == customerName.trim().toLowerCase()) &&
          !o.isCollectionJob &&
          !o.isGallonReturned);
    }

    if (targetIdx != -1) {
      final o = _orders[targetIdx];
      int remainingSlim = (o.borrowedSlimCount ?? 0) - slimCount;
      if (remainingSlim < 0) remainingSlim = 0;
      o.borrowedSlimCount = remainingSlim;

      int remainingRound = (o.borrowedRoundCount ?? 0) - roundCount;
      if (remainingRound < 0) remainingRound = 0;
      o.borrowedRoundCount = remainingRound;

      if (remainingSlim == 0 && remainingRound == 0) {
        o.isBorrowingContainers = false;
        o.isGallonReturned = true;
        _returnedGallonOrderIds.add(orderId);
        _returnedGallonOrderIds.add(o.id);
        _returnedGallonOrderIds.add(o.txnId);
      } else {
        if (slimCount > 0 && remainingSlim == 0) {
          _returnedGallonOrderIds.add('${orderId}_slim');
          _returnedGallonOrderIds.add('${o.id}_slim');
          _returnedGallonOrderIds.add('${o.txnId}_slim');
        }
        if (roundCount > 0 && remainingRound == 0) {
          _returnedGallonOrderIds.add('${orderId}_round');
          _returnedGallonOrderIds.add('${o.id}_round');
          _returnedGallonOrderIds.add('${o.txnId}_round');
        }
      }

      String safeAddr = o.deliveryAddress
          .replaceAll(RegExp(r'\[BORROWED_[A-Z]+:\d+\]'), '')
          .replaceAll('[GALLONS_RETURNED]', '')
          .trim();

      if (o.isGallonReturned) {
        safeAddr = '$safeAddr [GALLONS_RETURNED]';
      } else {
        safeAddr = '$safeAddr [BORROWED_SLIM:${o.borrowedSlimCount ?? 0}][BORROWED_ROUND:${o.borrowedRoundCount ?? 0}]';
      }
      o.deliveryAddress = safeAddr;

      if (_isSupabaseConfigured) {
        try {
          final client = Supabase.instance.client;
          final updatePayload = <String, dynamic>{
            'deliveryAddress': safeAddr,
            'isBorrowingContainers': o.isBorrowingContainers,
            'isGallonReturned': o.isGallonReturned,
          };
          if (o.borrowedSlimCount != null) updatePayload['borrowedSlimCount'] = o.borrowedSlimCount;
          if (o.borrowedRoundCount != null) updatePayload['borrowedRoundCount'] = o.borrowedRoundCount;

          try {
            await client.from('orders').update(updatePayload).eq('id', o.id);
          } catch (_) {
            await client.from('orders').update({'deliveryAddress': safeAddr}).eq('id', o.id);
          }
        } catch (e) {
          debugPrint('Supabase customer borrow update failed: $e');
        }
      }
    } else {
      _returnedGallonOrderIds.add(orderId);
    }

    // 5. Complete matching collection job orders in memory and in Supabase
    final matchingCollectionJobs = _orders.where((o) =>
        o.isCollectionJob &&
        (o.customerName.trim().toLowerCase() == customerName.trim().toLowerCase() ||
         o.customerName.trim().toLowerCase().contains(customerName.trim().toLowerCase()) ||
         customerName.trim().toLowerCase().contains(o.customerName.trim().toLowerCase()) ||
         o.id == orderId ||
         o.txnId == orderId) &&
        o.orderStatus != OrderStatus.completed &&
        o.orderStatus != OrderStatus.cancelled).toList();

    for (final job in matchingCollectionJobs) {
      job.orderStatus = OrderStatus.completed;
      job.completedAt = DateTime.now();
      if (_isSupabaseConfigured) {
        try {
          final client = Supabase.instance.client;
          await client.from('orders').update({
            'orderStatus': OrderStatus.completed.name,
            'completedAt': DateTime.now().toIso8601String(),
          }).eq('id', job.id);
        } catch (e) {
          debugPrint('Supabase collection job completion update failed: $e');
        }
      }
    }

    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
    InventoryStorage.saveRestockLogs(_restockLogs);
    InventoryStorage.saveReturnedGallonOrders(_returnedGallonOrderIds);
  }

  Future<OrderModel> createCollectionJobOrder({
    required String customerId,
    required String customerName,
    required String customerPhone,
    required String deliveryAddress,
    required String driverId,
    required String driverName,
    int slimCount = 0,
    int roundCount = 0,
    String? scheduledDate,
    String? notes,
    double? latitude,
    double? longitude,
  }) async {
    _isLoading = true;
    notifyListeners();

    final randomNum = 1000 + Random().nextInt(8999);
    final orderId = '#COL-00$randomNum';
    final txnId = '#TXN-COL$randomNum';
    final totalQty = slimCount + roundCount;

    final scheduleNote = [
      if (scheduledDate != null && scheduledDate.isNotEmpty) 'Schedule: $scheduledDate',
      if (notes != null && notes.isNotEmpty) notes,
      'Weekly empty gallon retrieval',
    ].join(' • ');

    final newOrder = OrderModel(
      id: orderId,
      txnId: txnId,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: deliveryAddress,
      waterType: 'Weekly Gallon Collection',
      quantity: totalQty > 0 ? totalQty : 1,
      pricePerUnit: 0.0,
      totalAmount: 0.0,
      paymentMethod: 'Collection Service',
      paymentStatus: 'Scheduled',
      orderStatus: OrderStatus.assigned,
      driverId: driverId,
      driverName: driverName,
      createdAt: DateTime.now(),
      distance: '1.5 km',
      deliveryNote: scheduleNote,
      latitude: latitude,
      longitude: longitude,
      isCollectionJob: true,
      borrowedSlimCount: slimCount,
      borrowedRoundCount: roundCount,
    );

    _orders.insert(0, newOrder);

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        final insertMap = <String, dynamic>{
          'id': newOrder.id,
          'txnId': newOrder.txnId,
          'customerId': newOrder.customerId,
          'customerName': newOrder.customerName,
          'customerPhone': newOrder.customerPhone,
          'deliveryAddress': newOrder.deliveryNote != null && newOrder.deliveryNote!.isNotEmpty
              ? '${newOrder.deliveryAddress} • Note: ${newOrder.deliveryNote}'
              : newOrder.deliveryAddress,
          'waterType': newOrder.waterType,
          'quantity': newOrder.quantity,
          'pricePerUnit': newOrder.pricePerUnit,
          'totalAmount': newOrder.totalAmount,
          'paymentMethod': newOrder.paymentMethod,
          'paymentStatus': newOrder.paymentStatus,
          'orderStatus': newOrder.orderStatus.name,
          'driverId': newOrder.driverId,
          'driverName': newOrder.driverName,
          'createdAt': newOrder.createdAt.toIso8601String(),
          'distance': newOrder.distance,
        };
        if (newOrder.latitude != null) insertMap['latitude'] = newOrder.latitude!;
        if (newOrder.longitude != null) insertMap['longitude'] = newOrder.longitude!;

        try {
          final richMap = Map<String, dynamic>.from(insertMap);
          richMap['isCollectionJob'] = true;
          richMap['borrowedSlimCount'] = newOrder.borrowedSlimCount;
          richMap['borrowedRoundCount'] = newOrder.borrowedRoundCount;
          if (newOrder.deliveryNote != null) richMap['deliveryNote'] = newOrder.deliveryNote;
          await client.from('orders').insert(richMap);
        } catch (e) {
          debugPrint('Supabase collection job rich insert failed ($e). Retrying with base columns...');
          try {
            await client.from('orders').insert(insertMap);
            debugPrint('Successfully inserted collection job ${newOrder.id} to Supabase with base columns!');
          } catch (retryErr) {
            debugPrint('Supabase collection job retry insert failed: $retryErr');
          }
        }
      } catch (e) {
        debugPrint('Supabase collection job order insert error: $e');
      }
    }

    _isLoading = false;
    notifyListeners();
    return newOrder;
  }

  List<Map<String, dynamic>> getDriverDailyCollections(String driverName) {
    final now = DateTime.now();
    return _restockLogs.where((log) {
      final by = log['restockedBy']?.toString() ?? '';
      if (!by.toLowerCase().contains(driverName.toLowerCase())) return false;
      final ts = log['timestamp'] as DateTime?;
      if (ts == null) return false;
      return ts.year == now.year && ts.month == now.month && ts.day == now.day;
    }).toList();
  }

  int getDriverDailyCollectedGallonsCount(String driverName) {
    final logs = getDriverDailyCollections(driverName);
    return logs.fold<int>(0, (sum, l) => sum + ((l['amount'] as num?)?.toInt() ?? 0));
  }

  void deductProductStock(
    String name,
    int qty, {
    bool isWalkIn = false,
    bool isBorrowingContainers = false,
    int? borrowedSlimQty,
    int? borrowedRoundQty,
  }) {
    final lowerName = name.toLowerCase();
    // 1. Deduct stock only for finite water set products (Purified Water never runs out)
    if (lowerName.contains('complete set') || lowerName.contains('set a')) {
      final setIdx = _inventoryItems.indexWhere((p) => p['id'] == 'prod_set_a');
      if (setIdx != -1) {
        final currentStock = (_inventoryItems[setIdx]['stock'] as num).toDouble();
        _inventoryItems[setIdx]['stock'] = max(0.0, currentStock - qty);
        _syncInventoryToSupabase(_inventoryItems[setIdx], action: 'update');
      }
    }

    // 2. Physical Container Inventory Deduction:
    // In a water refilling station, regular refills with container exchange DO NOT deplete physical container stock!
    final isNewContainerSale =
        lowerName.contains('complete set') ||
        lowerName.contains('set a') ||
        lowerName.contains('new container');

    if (!isNewContainerSale && !isBorrowingContainers && !lowerName.contains('container') && !lowerName.contains('jug')) {
      adjustContainerReserves(emptyChange: qty, refilledChange: -qty);
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      return;
    }

    // Parse or use explicit Slim vs Round breakdown
    int slimQty = borrowedSlimQty ?? 0;
    int roundQty = borrowedRoundQty ?? 0;

    if (slimQty == 0 && roundQty == 0) {
      final slimMatch = RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(lowerName);
      final roundMatch = RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(lowerName);
      slimQty = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
      roundQty = roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;
      if (slimQty == 0 && roundQty == 0) {
        if (lowerName.contains('round')) {
          roundQty = qty;
        } else {
          slimQty = qty;
        }
      }
    }

    if (slimQty > 0) {
      final targetSlimId = isNewContainerSale ? 'brand_new_slim' : 'item_slim_gallon';
      final slimIdx = _inventoryItems.indexWhere(
        (p) =>
            p['id'] == targetSlimId ||
            (!isNewContainerSale &&
                p['id'] != 'brand_new_slim' &&
                p['name'].toString().toLowerCase().contains('slim') &&
                p['category'] == 'container'),
      );
      if (slimIdx != -1) {
        final item = _inventoryItems[slimIdx];
        final currentStock = (item['stock'] as num).toDouble();
        final newStock = max(0.0, currentStock - slimQty);
        item['stock'] = newStock;
        _syncInventoryToSupabase(item, action: 'update');
        if (isNewContainerSale) {
          final logEntry = {
            'id': 'sale_${DateTime.now().millisecondsSinceEpoch}_${item['id']}',
            'itemId': item['id'],
            'itemName': item['name'],
            'amount': -slimQty.toDouble(),
            'previousStock': currentStock,
            'newStock': newStock,
            'unit': item['unit'] ?? 'Units',
            'timestamp': DateTime.now(),
            'restockedBy': 'System (Order Sale)',
            'notes': 'Deducted for Brand New / Complete Set order',
          };
          _restockLogs.insert(0, logEntry);
          InventoryStorage.saveRestockLogs(_restockLogs);
          _syncRestockLogToSupabase(logEntry);
        }
      }
    }

    if (roundQty > 0) {
      final targetRoundId = isNewContainerSale ? 'brand_new_round' : 'item_round_gallon';
      final roundIdx = _inventoryItems.indexWhere(
        (p) =>
            p['id'] == targetRoundId ||
            (!isNewContainerSale &&
                p['id'] != 'brand_new_round' &&
                p['name'].toString().toLowerCase().contains('round') &&
                p['category'] == 'container'),
      );
      if (roundIdx != -1) {
        final item = _inventoryItems[roundIdx];
        final currentStock = (item['stock'] as num).toDouble();
        final newStock = max(0.0, currentStock - roundQty);
        item['stock'] = newStock;
        _syncInventoryToSupabase(item, action: 'update');
        if (isNewContainerSale) {
          final logEntry = {
            'id': 'sale_${DateTime.now().millisecondsSinceEpoch}_${item['id']}',
            'itemId': item['id'],
            'itemName': item['name'],
            'amount': -roundQty.toDouble(),
            'previousStock': currentStock,
            'newStock': newStock,
            'unit': item['unit'] ?? 'Units',
            'timestamp': DateTime.now(),
            'restockedBy': 'System (Order Sale)',
            'notes': 'Deducted for Brand New / Complete Set order',
          };
          _restockLogs.insert(0, logEntry);
          InventoryStorage.saveRestockLogs(_restockLogs);
          _syncRestockLogToSupabase(logEntry);
        }
      }
    }

    // Update container reserves:
    // If selling a brand new container (Set A), customer does not return an empty container
    if (isNewContainerSale) {
      adjustContainerReserves(emptyChange: 0, refilledChange: -qty);
    } else if (isBorrowingContainers) {
      adjustContainerReserves(emptyChange: 0, refilledChange: -(slimQty + roundQty));
    } else {
      adjustContainerReserves(emptyChange: qty, refilledChange: -qty);
    }
    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
  }

  void refundProductStock(
    String name,
    int qty, {
    bool isWalkIn = false,
    bool isBorrowingContainers = false,
    int? borrowedSlimQty,
    int? borrowedRoundQty,
  }) {
    final lowerName = name.toLowerCase();
    // 1. Replenish water product stock
    final waterIdx = _inventoryItems.indexWhere(
      (p) =>
          p['category'] == 'water' &&
          (p['name'] == name ||
              lowerName.contains(p['name'].toString().toLowerCase()) ||
              p['name'].toString().toLowerCase().contains(lowerName) ||
              ((lowerName.contains('complete set') ||
                      lowerName.contains('set a')) &&
                  p['id'] == 'prod_set_a') ||
              (lowerName.contains('purified') && p['id'] == 'prod_purified')),
    );
    if (waterIdx != -1) {
      final capacity = (_inventoryItems[waterIdx]['capacity'] as num).toDouble();
      final currentStock = (_inventoryItems[waterIdx]['stock'] as num).toDouble();
      final newStock = currentStock + qty;
      _inventoryItems[waterIdx]['capacity'] = max(capacity, newStock);
      _inventoryItems[waterIdx]['stock'] = newStock;
      _syncInventoryToSupabase(_inventoryItems[waterIdx], action: 'update');
    }

    // 2. Container Inventory Refund
    final isNewContainerSale =
        lowerName.contains('complete set') ||
        lowerName.contains('set a') ||
        lowerName.contains('new container');

    // Walk-in order with customer's own container did not deduct container inventory
    if (isWalkIn && !isNewContainerSale && !isBorrowingContainers) {
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
      return;
    }

    // Parse exact Slim vs Round breakdown
    int slimQty = borrowedSlimQty ?? 0;
    int roundQty = borrowedRoundQty ?? 0;

    if (slimQty == 0 && roundQty == 0) {
      final slimMatch = RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(lowerName);
      final roundMatch = RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(lowerName);
      slimQty = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
      roundQty = roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;
      if (slimQty == 0 && roundQty == 0) {
        if (lowerName.contains('round')) {
          roundQty = qty;
        } else {
          slimQty = qty;
        }
      }
    }

    if (slimQty > 0) {
      final targetSlimId = isNewContainerSale ? 'brand_new_slim' : 'item_slim_gallon';
      final slimIdx = _inventoryItems.indexWhere(
        (p) =>
            p['id'] == targetSlimId ||
            (!isNewContainerSale &&
                p['id'] != 'brand_new_slim' &&
                p['name'].toString().toLowerCase().contains('slim') &&
                p['category'] == 'container'),
      );
      if (slimIdx != -1) {
        final item = _inventoryItems[slimIdx];
        final capacity = (item['capacity'] as num).toDouble();
        final currentStock = (item['stock'] as num).toDouble();
        final newStock = currentStock + slimQty;
        item['capacity'] = max(capacity, newStock);
        item['stock'] = newStock;
        _syncInventoryToSupabase(item, action: 'update');
        if (isNewContainerSale) {
          final logEntry = {
            'id': 'refund_${DateTime.now().millisecondsSinceEpoch}_${item['id']}',
            'itemId': item['id'],
            'itemName': item['name'],
            'amount': slimQty.toDouble(),
            'previousStock': currentStock,
            'newStock': newStock,
            'unit': item['unit'] ?? 'Units',
            'timestamp': DateTime.now(),
            'restockedBy': 'System (Order Refund)',
            'notes': 'Returned to Brand New stock from cancelled Complete Set order',
          };
          _restockLogs.insert(0, logEntry);
          InventoryStorage.saveRestockLogs(_restockLogs);
          _syncRestockLogToSupabase(logEntry);
        }
      }
    }

    if (roundQty > 0) {
      final targetRoundId = isNewContainerSale ? 'brand_new_round' : 'item_round_gallon';
      final roundIdx = _inventoryItems.indexWhere(
        (p) =>
            p['id'] == targetRoundId ||
            (!isNewContainerSale &&
                p['id'] != 'brand_new_round' &&
                p['name'].toString().toLowerCase().contains('round') &&
                p['category'] == 'container'),
      );
      if (roundIdx != -1) {
        final item = _inventoryItems[roundIdx];
        final capacity = (item['capacity'] as num).toDouble();
        final currentStock = (item['stock'] as num).toDouble();
        final newStock = currentStock + roundQty;
        item['capacity'] = max(capacity, newStock);
        item['stock'] = newStock;
        _syncInventoryToSupabase(item, action: 'update');
        if (isNewContainerSale) {
          final logEntry = {
            'id': 'refund_${DateTime.now().millisecondsSinceEpoch}_${item['id']}',
            'itemId': item['id'],
            'itemName': item['name'],
            'amount': roundQty.toDouble(),
            'previousStock': currentStock,
            'newStock': newStock,
            'unit': item['unit'] ?? 'Units',
            'timestamp': DateTime.now(),
            'restockedBy': 'System (Order Refund)',
            'notes': 'Returned to Brand New stock from cancelled Complete Set order',
          };
          _restockLogs.insert(0, logEntry);
          InventoryStorage.saveRestockLogs(_restockLogs);
          _syncRestockLogToSupabase(logEntry);
        }
      }
    }

    // 3. Refund any accessories included in the order summary
    final addonRegex = RegExp(r'(\d+)\s*x\s*([^,+]+)');
    for (final m in addonRegex.allMatches(name)) {
      final aQty = int.tryParse(m.group(1) ?? '0') ?? 0;
      final aName = (m.group(2) ?? '').trim().toLowerCase();
      if (aQty > 0 && aName.isNotEmpty) {
        final aIdx = _inventoryItems.indexWhere(
          (i) =>
              (i['category'] == 'bottled' ||
                  i['category'] == 'accessory' ||
                  (i['category'] == 'water' && i['is_refill'] != true)) &&
              aName.contains(i['name'].toString().toLowerCase()),
        );
        if (aIdx != -1) {
          refundItemStockById(_inventoryItems[aIdx]['id'] as String, aQty);
        }
      }
    }

    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
  }

  void deductItemStockById(String id, int qty) {
    final idx = _inventoryItems.indexWhere((i) => i['id'] == id);
    if (idx != -1) {
      if (_inventoryItems[idx]['is_refill'] == true ||
          _inventoryItems[idx]['id'] == 'prod_purified') {
        return;
      }
      final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
      _inventoryItems[idx]['stock'] = max(0.0, currentStock - qty);
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
    }
  }

  void refundItemStockById(String id, int qty) {
    final idx = _inventoryItems.indexWhere((i) => i['id'] == id);
    if (idx != -1) {
      final capacity = (_inventoryItems[idx]['capacity'] as num).toDouble();
      final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
      final newStock = currentStock + qty;
      _inventoryItems[idx]['capacity'] = max(capacity, newStock);
      _inventoryItems[idx]['stock'] = newStock;
      _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
      notifyListeners();
      InventoryStorage.saveInventory(_inventoryItems);
    }
  }

  void initializeOperatingStocks() {
    for (final item in _inventoryItems) {
      final id = item['id'];
      if (id == 'prod_purified') {
        item['stock'] = 999999.0;
        item['capacity'] = 999999.0;
        item['unit'] = 'Gallons';
        item['name'] = 'Purified Water';
        item['description'] = 'Purified drinking water refill (Always available)';
      } else if (id == 'prod_set_a') {
        item['stock'] = 30.0;
        item['capacity'] = 50.0;
      } else if (id == 'item_slim_gallon') {
        item['stock'] = 50.0;
        item['capacity'] = 100.0;
      } else if (id == 'item_round_gallon') {
        item['stock'] = 50.0;
        item['capacity'] = 100.0;
      }
      _syncInventoryToSupabase(item, action: 'update');
    }
    notifyListeners();
    InventoryStorage.saveInventory(_inventoryItems);
  }

  Future<String?> updateDeliveryFees({
    required double mainlandFee,
    required double islandFee,
  }) async {
    AppConstants.updateMainlandDeliveryFee(mainlandFee);
    AppConstants.updateIslandAreaFee(islandFee);
    notifyListeners();
    if (!_isSupabaseConfigured) return null;

    final client = Supabase.instance.client;
    final rows = [
      {
        'id': 'config_mainland_fee',
        'name': 'Mainland Bacacay Delivery Fee Config',
        'category': 'config',
        'unit': 'Order',
        'price': AppConstants.mainlandDeliveryFee,
        'stock': 0,
        'capacity': 0,
        'description':
            'Admin-configurable flat delivery fee for Mainland Bacacay orders',
      },
      {
        'id': 'config_island_fee',
        'name': 'Island Area Extra Fee Config',
        'category': 'config',
        'unit': 'Order',
        'price': AppConstants.islandAreaFee,
        'stock': 0,
        'capacity': 0,
        'description':
            'Admin-configurable extra fee for Sula and Island barangay orders',
      },
    ];

    try {
      await client.from('inventory').upsert(
        rows
            .map((r) => {...r, 'is_refill': false, 'is_active': false})
            .toList(),
      );
      return null;
    } catch (e1) {
      debugPrint('Supabase updateDeliveryFees attempt 1 failed: $e1');
      try {
        // Fallback if remote inventory table lacks is_refill / is_active columns
        await client.from('inventory').upsert(rows);
        return null;
      } catch (e2) {
        debugPrint('Supabase updateDeliveryFees attempt 2 failed: $e2');
        try {
          // Fallback if remote inventory table restricts category values
          await client.from('inventory').upsert(
            rows.map((r) => {...r, 'category': 'water'}).toList(),
          );
          return null;
        } catch (e3) {
          debugPrint('Supabase updateDeliveryFees attempt 3 failed: $e3');
          return e3.toString();
        }
      }
    }
  }

  Future<void> updateIslandAreaFee(double newFee) async {
    AppConstants.updateIslandAreaFee(newFee);
    notifyListeners();
    if (_isSupabaseConfigured) {
      try {
        await Supabase.instance.client.from('inventory').upsert({
          'id': 'config_island_fee',
          'name': 'Island Area Extra Fee Config',
          'category': 'config',
          'unit': 'Order',
          'price': AppConstants.islandAreaFee,
          'stock': 0,
          'capacity': 0,
          'description': 'Admin-configurable extra fee for Sula and Island barangay orders',
          'is_refill': false,
          'is_active': false,
        });
      } catch (e) {
        debugPrint('Supabase updateIslandAreaFee error: $e');
      }
    }
  }

  Future<void> _syncInventoryToSupabase(Map<String, dynamic> item, {required String action}) async {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      if (action == 'insert' || action == 'update') {
        final payload = <String, dynamic>{
          'id': item['id'],
          'name': item['name'],
          'category': item['category'],
          'unit': item['unit'],
          'price': item['price'],
          'stock': item['stock'],
          'capacity': item['capacity'],
          'description': item['description'] ?? '',
          'image_url': item['image_url'] ?? '',
          'is_refill': item['is_refill'] ?? false,
          'is_active': item['is_active'] ?? true,
        };
        try {
          await client.from('inventory').upsert(payload);
        } catch (e) {
          // If remote table does not have image_url, is_refill, or is_active column yet,
          // embed image_url safely inside description so Customer app still receives it.
          final rawImg = (item['image_url']?.toString() ?? '').trim();
          if (rawImg.isNotEmpty) {
            final cleanDesc = (item['description']?.toString() ?? '')
                .replaceAll(RegExp(r'\s*\[IMG:[^\]]+\]'), '')
                .trim();
            payload['description'] = cleanDesc.isEmpty
                ? '[IMG:$rawImg]'
                : '$cleanDesc [IMG:$rawImg]';
          }
          payload.remove('image_url');
          payload.remove('is_refill');
          payload.remove('is_active');
          await client.from('inventory').upsert(payload);
        }
      } else if (action == 'delete') {
        await client.from('inventory').delete().eq('id', item['id']);
      }
    } catch (e) {
      debugPrint('Supabase inventory sync: $e');
    }
  }

  Future<void> _syncRestockLogToSupabase(Map<String, dynamic> log) async {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      await client.from('inventory_logs').insert({
        'item_id': log['itemId'],
        'item_name': log['itemName'],
        'amount': log['amount'],
        'previous_stock': log['previousStock'],
        'new_stock': log['newStock'],
        'unit': log['unit'],
        'restocked_by': log['restockedBy'],
        'notes': log['notes'],
        'created_at': (log['timestamp'] as DateTime).toIso8601String(),
      });
    } catch (e) {
      debugPrint('Supabase restock log sync (optional table): $e');
    }
  }

  RealtimeChannel? _inventoryRealtimeChannel;
  StreamSubscription? _inventorySubscription;

  void _listenToSupabaseInventory() {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;

      // 1. Direct channel for instant Postgres Change broadcast
      _inventoryRealtimeChannel = client
          .channel('public:inventory_changes')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'inventory',
            callback: (payload) {
              if (payload.eventType == PostgresChangeEvent.delete) {
                final deletedId = payload.oldRecord['id']?.toString();
                if (deletedId != null && deletedId.isNotEmpty) {
                  _deletedProductIds.add(deletedId);
                  InventoryStorage.saveDeletedProductIds(_deletedProductIds);
                  _inventoryItems.removeWhere((p) => p['id'] == deletedId);
                  InventoryStorage.saveInventory(_inventoryItems);
                  notifyListeners();
                }
              }
              fetchSupabaseInventory(silent: true);
            },
          )
          .subscribe();

      // 2. Realtime Stream
      _inventorySubscription = client
          .from('inventory')
          .stream(primaryKey: ['id'])
          .listen(
            (List<Map<String, dynamic>> response) {
              if (response.isNotEmpty) {
                _processSupabaseInventoryResponse(response);
              }
            },
            onError: (error) {
              debugPrint('Supabase Realtime Inventory stream error: $error');
            },
          );
    } catch (e) {
      debugPrint('Supabase Realtime Inventory stream setup failed: $e');
    }
  }

  void _processSupabaseInventoryResponse(List<dynamic> response) {
    bool hasChanges = false;
    final fetchedIds = <String>{};

    bool clearedStaleDeletedIds = false;
    final now = DateTime.now();

    for (final row in response) {
      final id = row['id']?.toString() ?? '';
      if (id.isEmpty) continue;
      if (id == 'config_mainland_fee') {
        final fee = (row['price'] as num?)?.toDouble();
        if (fee != null && fee >= 0) {
          AppConstants.updateMainlandDeliveryFee(fee);
        }
        continue;
      }
      if (id == 'config_island_fee') {
        final fee = (row['price'] as num?)?.toDouble();
        if (fee != null && fee >= 0) {
          AppConstants.updateIslandAreaFee(fee);
        }
        continue;
      }
      if (id == 'item_electric_pump' ||
          id == 'item_manual_pump' ||
          id == 'item_dispenser_caps') {
        continue;
      }
      final recentlyDeletedAt = _recentlyDeletedProductAt[id];
      if (recentlyDeletedAt != null &&
          now.difference(recentlyDeletedAt).inSeconds < 10) {
        continue;
      }
      if (_deletedProductIds.remove(id)) {
        clearedStaleDeletedIds = true;
      }
      fetchedIds.add(id);

      final idx = _inventoryItems.indexWhere((i) => i['id'] == id);
      final isPurified = id == 'prod_purified';
      final isSetA = id == 'prod_set_a';
      final newStock = isPurified ? 999999.0 : ((row['stock'] as num?)?.toDouble() ?? 0.0);
      final newCap = isPurified ? 999999.0 : ((row['capacity'] as num?)?.toDouble() ?? 100.0);
      final newPrice = (row['price'] as num?)?.toDouble() ?? 0.0;
      final rawRowName = (row['name']?.toString() ?? '').trim();
      final isLegacySetAName =
          isSetA &&
          (rawRowName.isEmpty ||
              rawRowName.toLowerCase() == '19l water + new container (set a)' ||
              rawRowName.toLowerCase().contains('set a'));
      final newName = isPurified
          ? 'Purified Water'
          : (isLegacySetAName ? 'Complete Set' : rawRowName);
      if (isLegacySetAName && _isSupabaseConfigured) {
        Supabase.instance.client
            .from('inventory')
            .update({
              'name': 'Complete Set',
              'category': 'water',
            })
            .eq('id', 'prod_set_a')
            .catchError((_) {});
      }
      final newUnit = isPurified ? 'Gallons' : (row['unit']?.toString() ?? 'Units');
      final newCat = isSetA ? 'water' : (row['category']?.toString() ?? 'water');
      final rawDesc = isPurified
          ? 'Purified drinking water refill (Always available)'
          : (row['description']?.toString() ?? '');
      final imgTagMatch = RegExp(r'\[IMG:([^\]]+)\]').firstMatch(rawDesc);
      final newDesc = rawDesc.replaceAll(RegExp(r'\s*\[IMG:[^\]]+\]'), '').trim();
      final colImageUrl = (row['image_url']?.toString() ?? '').trim();
      final newImageUrl = colImageUrl.isNotEmpty
          ? colImageUrl
          : (imgTagMatch?.group(1)?.trim() ?? '');
      final newIsActive = row['is_active'] is bool ? row['is_active'] as bool : true;
      final newIsRefill = isSetA
          ? true
          : (row['is_refill'] is bool
              ? row['is_refill'] as bool
              : (newCat == 'water' &&
                  (newUnit.toLowerCase() == 'gallons' ||
                      newName.toLowerCase().contains('refill') ||
                      newName.toLowerCase().contains('complete set') ||
                      newName.toLowerCase().contains('19l'))));

      if (idx != -1) {
        final cur = _inventoryItems[idx];
        if (cur['stock'] != newStock ||
            cur['capacity'] != newCap ||
            cur['price'] != newPrice ||
            cur['name'] != newName ||
            cur['unit'] != newUnit ||
            cur['category'] != newCat ||
            cur['description'] != newDesc ||
            (cur['image_url']?.toString() ?? '') != newImageUrl ||
            cur['is_refill'] != newIsRefill ||
            (cur['is_active'] ?? true) != newIsActive) {
          cur['stock'] = newStock;
          cur['capacity'] = newCap;
          cur['price'] = newPrice;
          cur['name'] = newName;
          cur['unit'] = newUnit;
          cur['category'] = newCat;
          cur['description'] = newDesc;
          if (newImageUrl.isNotEmpty || row.containsKey('image_url')) {
            cur['image_url'] = newImageUrl;
          }
          cur['is_refill'] = newIsRefill;
          cur['is_active'] = newIsActive;
          hasChanges = true;
        }
      } else {
        // New item added in Supabase by Admin!
        _inventoryItems.add({
          'id': id,
          'name': newName,
          'category': newCat,
          'unit': newUnit,
          'price': newPrice,
          'stock': newStock,
          'capacity': newCap,
          'description': newDesc,
          'image_url': newImageUrl,
          'is_refill': newIsRefill,
          'is_active': newIsActive,
          'color': defaultColorForCategory(newCat),
          'icon': defaultIconForCategory(newCat),
        });
        hasChanges = true;
      }
    }

    // Remove items ONLY if explicitly deleted by Admin
    final toRemove = _inventoryItems.where((i) {
      final id = i['id']?.toString() ?? '';
      return _deletedProductIds.contains(id);
    }).map((i) => i['id'] as String).toList();

    if (toRemove.isNotEmpty) {
      _inventoryItems.removeWhere((i) => toRemove.contains(i['id']));
      hasChanges = true;
    }

    // Auto-seed/sync local items that are missing from Supabase
    for (final localItem in _inventoryItems) {
      final localId = localItem['id']?.toString() ?? '';
      if (localId.isNotEmpty &&
          !fetchedIds.contains(localId) &&
          !_deletedProductIds.contains(localId)) {
        _syncInventoryToSupabase(localItem, action: 'insert');
      }
    }

    if (clearedStaleDeletedIds) {
      InventoryStorage.saveDeletedProductIds(_deletedProductIds);
    }

    if (hasChanges) {
      InventoryStorage.saveInventory(_inventoryItems);
      notifyListeners();
    }
  }

  Future<void> fetchSupabaseInventory({bool silent = false}) async {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      final List<dynamic> response = await client.from('inventory').select();
      if (response.isNotEmpty) {
        _processSupabaseInventoryResponse(response);
      }
    } catch (e) {
      debugPrint('Supabase direct fetch inventory error: $e');
    }
  }

  bool get isLoading => _isLoading;
  List<OrderModel> get orders => List.unmodifiable(_orders);

  bool get _isSupabaseConfigured =>
      AppConstants.supabaseUrl != 'YOUR_SUPABASE_PROJECT_URL' &&
      AppConstants.supabaseAnonKey != 'YOUR_SUPABASE_PROJECT_ANON_KEY';

  StreamSubscription? _ordersSubscription;

  void _loadLocalInventoryCache() {
    final loadedDeleted = InventoryStorage.loadDeletedProductIds();
    _deletedProductIds.addAll(loadedDeleted);
    _deletedProductIds.add('item_electric_pump');
    _deletedProductIds.add('item_manual_pump');
    _deletedProductIds.add('item_dispenser_caps');
    _inventoryItems.removeWhere((item) => _deletedProductIds.contains(item['id']));

    // Seed core 5-gallon containers only if not explicitly deleted by Admin
    if (!_deletedProductIds.contains('item_slim_gallon') &&
        !_inventoryItems.any((i) => i['id'] == 'item_slim_gallon')) {
      _inventoryItems.add({
        'id': 'item_slim_gallon',
        'name': '5-Gallon Slim Container',
        'category': 'container',
        'unit': 'Units',
        'price': 220.0,
        'stock': 0.0,
        'capacity': 100.0,
        'color': Colors.indigo,
        'icon': Icons.local_drink_rounded,
        'image': 'assets/images/slim_container.jpg',
        'description': 'BPA-free durable slim poly-carbonate gallon jug',
        'is_refill': false,
        'is_active': true,
      });
    }

    if (!_deletedProductIds.contains('item_round_gallon') &&
        !_inventoryItems.any((i) => i['id'] == 'item_round_gallon')) {
      _inventoryItems.add({
        'id': 'item_round_gallon',
        'name': '5-Gallon Round Container',
        'category': 'container',
        'unit': 'Units',
        'price': 200.0,
        'stock': 0.0,
        'capacity': 100.0,
        'color': Colors.deepPurple,
        'icon': Icons.crop_portrait_rounded,
        'image': 'assets/images/round_container.jpg',
        'description': 'Heavy-duty standard round water bottle',
        'is_refill': false,
        'is_active': true,
      });
    }

    final cachedLogs = InventoryStorage.loadRestockLogs();
    if (cachedLogs != null && cachedLogs.isNotEmpty) {
      _restockLogs.clear();
      _restockLogs.addAll(cachedLogs);
    }

    final cachedItems = InventoryStorage.loadInventory();
    if (cachedItems != null && cachedItems.isNotEmpty) {
      for (final cached in cachedItems) {
        final id = cached['id']?.toString() ?? '';
        if (id.isEmpty || _deletedProductIds.contains(id)) continue;

        final idx = _inventoryItems.indexWhere((i) => i['id'] == id);
        if (idx != -1) {
          if (cached['stock'] != null) {
            _inventoryItems[idx]['stock'] = (cached['stock'] as num).toDouble();
          }
          if (cached['capacity'] != null) {
            final cap = (cached['capacity'] as num).toDouble();
            _inventoryItems[idx]['capacity'] = cap > 0 ? cap : 100.0;
          }
          if (cached['price'] != null) {
            _inventoryItems[idx]['price'] = (cached['price'] as num).toDouble();
          }
          if (cached['name'] != null) {
            final cachedName = cached['name'].toString();
            _inventoryItems[idx]['name'] =
                (id == 'prod_set_a' &&
                        cachedName.toLowerCase().contains('set a'))
                    ? 'Complete Set'
                    : cached['name'];
          }
          if (cached['unit'] != null) {
            _inventoryItems[idx]['unit'] = cached['unit'];
          }
          if (cached['description'] != null) {
            _inventoryItems[idx]['description'] = cached['description'];
          }
          if (cached['is_active'] != null) {
            _inventoryItems[idx]['is_active'] = cached['is_active'];
          }
          if (cached['is_refill'] != null) {
            _inventoryItems[idx]['is_refill'] = cached['is_refill'] == true;
          }
        } else {
          // Custom items previously saved
          final cat = cached['category']?.toString() ?? 'container';
          final nameStr = cached['name']?.toString() ?? '';
          final unitStr = cached['unit']?.toString() ?? '';
          final isRefill = cached['is_refill'] is bool
              ? cached['is_refill'] as bool
              : (cat == 'water' &&
                  (unitStr.toLowerCase() == 'gallons' ||
                      nameStr.toLowerCase().contains('refill') ||
                      nameStr.toLowerCase().contains('19l')));
          _inventoryItems.add({
            ...cached,
            'is_refill': isRefill,
            'color': defaultColorForCategory(cat),
            'icon': defaultIconForCategory(cat),
            'is_active': cached['is_active'] ?? true,
          });
        }
      }
    }

    // Ensure container capacities are at least 100 and Purified Water never runs out
    for (final item in _inventoryItems) {
      final id = item['id']?.toString() ?? '';
      if (id == 'prod_purified') {
        item['name'] = 'Purified Water';
        item['unit'] = 'Gallons';
        item['stock'] = 999999.0;
        item['capacity'] = 999999.0;
        item['description'] = 'Purified drinking water refill (Always available)';
      } else if (id == 'item_slim_gallon' || id == 'item_round_gallon') {
        final cap = (item['capacity'] as num?)?.toDouble() ?? 0.0;
        if (cap <= 0.0) item['capacity'] = 100.0;
      }
    }

    final cachedReserves = InventoryStorage.loadReserves();
    if (cachedReserves != null) {
      if (!((cachedReserves['empty'] == 0 || cachedReserves['empty'] == null) &&
          (cachedReserves['refilled'] == 0 || cachedReserves['refilled'] == null))) {
        _emptyContainerStocks = cachedReserves['empty'] ?? 50;
        _refilledContainerStocks = cachedReserves['refilled'] ?? 50;
      }
    }

    final cachedReturns = InventoryStorage.loadReturnedGallonOrders();
    if (cachedReturns != null) {
      _returnedGallonOrderIds.addAll(cachedReturns);
    }
  }

  OrderProvider() {
    _loadLocalInventoryCache();
    if (_isSupabaseConfigured) {
      // 1. Initial direct fetch
      fetchSupabaseOrders();
      fetchSupabaseInventory();
      fetchCustomerBorrows();
      // 2. Realtime Stream
      _listenToSupabaseOrders();
      _listenToSupabaseInventory();
      // 3. Fallback sync polling every 60 seconds (Realtime handles instant updates)
      _pollingTimer = Timer.periodic(const Duration(seconds: 60), (_) {
        fetchSupabaseOrders(silent: true);
        fetchSupabaseInventory(silent: true);
        fetchCustomerBorrows();
      });
    } else {
      _seedMockOrders();
    }
  }

  Future<void> fetchSupabaseOrders({bool silent = false}) async {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      final List<dynamic> response = await client
          .from('orders')
          .select()
          .order('createdAt', ascending: false)
          .limit(100);
      
      final fetched = response
          .map((item) => OrderModel.fromJson(item as Map<String, dynamic>))
          .toList();

      // Sort newest first
      fetched.sort((a, b) => b.createdAt.compareTo(a.createdAt));

      // Heal any 'New User' or missing customer names from Supabase profiles
      final needsHealing = fetched.where((o) => o.customerName.trim().isEmpty || o.customerName.trim().toLowerCase() == 'new user').toList();
      if (needsHealing.isNotEmpty) {
        try {
          final profilesRes = await client.from('profiles').select('id, name, email, phone');
          final Map<String, String> profileNames = {};
          for (final p in (profilesRes as List)) {
            final pid = (p['id'] ?? '').toString();
            final pname = (p['name'] ?? '').toString().trim();
            if (pid.isNotEmpty && pname.isNotEmpty && pname.toLowerCase() != 'new user') {
              profileNames[pid] = pname;
            }
          }
          for (final o in needsHealing) {
            if (profileNames.containsKey(o.customerId)) {
              final healed = profileNames[o.customerId]!;
              o.customerName = healed;
              client.from('orders').update({'customerName': healed}).eq('id', o.id).catchError((_) {});
            }
          }
        } catch (_) {}
      }

      if (fetched.isNotEmpty) {
        // Detect if there are changes compared to current in-memory orders
        bool hasChanges = _orders.length != fetched.length;
        if (!hasChanges) {
          for (int i = 0; i < fetched.length; i++) {
            if (_orders[i].id != fetched[i].id ||
                _orders[i].orderStatus != fetched[i].orderStatus ||
                _orders[i].paymentStatus != fetched[i].paymentStatus ||
                _orders[i].driverId != fetched[i].driverId) {
              hasChanges = true;
              break;
            }
          }
        }

        _orders.clear();
        _orders.addAll(fetched);
        if (hasChanges || !silent) {
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('Supabase direct fetch orders error: $e');
    }
  }

  void _listenToSupabaseOrders() {
    if (!_isSupabaseConfigured) return;
    try {
      final client = Supabase.instance.client;
      _ordersSubscription = client
          .from('orders')
          .stream(primaryKey: ['id'])
          .listen(
            (List<Map<String, dynamic>> response) {
              final fetched = response
                  .map((item) => OrderModel.fromJson(item))
                  .toList();
              
              // Sort newest first
              fetched.sort((a, b) => b.createdAt.compareTo(a.createdAt));

              _orders.clear();
              _orders.addAll(fetched);
              notifyListeners();
            },
            onError: (error) {
              debugPrint('Supabase Realtime Orders stream error: $error');
            },
          );
    } catch (e) {
      debugPrint('Supabase Realtime Orders stream setup failed: $e');
    }
  }

  @override
  void dispose() {
    _inventoryRealtimeChannel?.unsubscribe();
    _inventorySubscription?.cancel();
    _ordersSubscription?.cancel();
    _pollingTimer?.cancel();
    super.dispose();
  }

  // Customer Actions

  Future<OrderModel> placeOrder({
    required String customerId,
    required String customerName,
    required String customerPhone,
    required String deliveryAddress,
    required String waterType,
    required int quantity,
    required double pricePerUnit,
    required String paymentMethod,
    double? customTotalAmount,
    Map<String, int>? addonItems,
    String? paymentStatus,
    OrderStatus? orderStatus,
    String? driverId,
    String? driverName,
    String? deliveryNote,
    double? latitude,
    double? longitude,
    bool isWalkIn = false,
    bool isBorrowingContainers = false,
    int? borrowedSlimQty,
    int? borrowedRoundQty,
  }) async {
    _isLoading = true;
    notifyListeners();

    final randomNum = 1000 + Random().nextInt(8999);
    final orderId = '#ORD-00$randomNum';
    final txnId = '#TXN-88$randomNum';
    final totalAmount = customTotalAmount ?? (pricePerUnit * quantity);

    String taggedAddress = deliveryAddress;
    if (isBorrowingContainers) {
      final slim = borrowedSlimQty ?? 0;
      final round = borrowedRoundQty ?? 0;
      if (!taggedAddress.contains('[BORROWED_SLIM:') && !taggedAddress.contains('[BORROWED_ROUND:')) {
        taggedAddress = '$taggedAddress [BORROWED_SLIM:$slim] [BORROWED_ROUND:$round]';
      }
    }

    final newOrder = OrderModel(
      id: orderId,
      txnId: txnId,
      customerId: customerId,
      customerName: customerName,
      customerPhone: customerPhone,
      deliveryAddress: taggedAddress,
      waterType: waterType,
      quantity: quantity,
      pricePerUnit: pricePerUnit,
      totalAmount: totalAmount,
      paymentMethod: paymentMethod,
      paymentStatus: paymentStatus ?? 'Pending',
      orderStatus: orderStatus ?? (driverId != null ? OrderStatus.assigned : OrderStatus.pending),
      driverId: driverId,
      driverName: driverName,
      createdAt: DateTime.now(),
      distance: '${(1.0 + Random().nextDouble() * 3.0).toStringAsFixed(1)} km',
      deliveryNote: (deliveryNote != null && deliveryNote.trim().isNotEmpty)
          ? deliveryNote.trim()
          : null,
      latitude: latitude,
      longitude: longitude,
      isBorrowingContainers: isBorrowingContainers,
      borrowedSlimCount: borrowedSlimQty,
      borrowedRoundCount: borrowedRoundQty,
    );

    final bool isOrderWalkIn = isWalkIn ||
        customerId == 'usr_walkin_guest' ||
        deliveryAddress.toLowerCase().contains('walk-in') ||
        deliveryAddress.toLowerCase().contains('pickup');

    _orders.insert(0, newOrder);
    deductProductStock(
      waterType,
      quantity,
      isWalkIn: isOrderWalkIn,
      isBorrowingContainers: isBorrowingContainers,
      borrowedSlimQty: borrowedSlimQty,
      borrowedRoundQty: borrowedRoundQty,
    );
    if (addonItems != null) {
      addonItems.forEach((id, qty) {
        if (qty > 0) {
          deductItemStockById(id, qty);
        }
      });
    }

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        
        // Use clean JSON with camelCase and standard columns
        final insertMap = {
          'id': newOrder.id,
          'txnId': newOrder.txnId,
          'customerId': newOrder.customerId,
          'customerName': newOrder.customerName,
          'customerPhone': newOrder.customerPhone,
          'deliveryAddress': newOrder.deliveryAddress,
          'waterType': newOrder.waterType,
          'quantity': newOrder.quantity,
          'pricePerUnit': newOrder.pricePerUnit,
          'totalAmount': newOrder.totalAmount,
          'paymentMethod': newOrder.paymentMethod,
          'paymentStatus': newOrder.paymentStatus,
          'orderStatus': newOrder.orderStatus.name,
          'createdAt': newOrder.createdAt.toIso8601String(),
          'distance': newOrder.distance,
        };
        if (newOrder.driverId != null) {
          insertMap['driverId'] = newOrder.driverId!;
        }
        if (newOrder.driverName != null) {
          insertMap['driverName'] = newOrder.driverName!;
        }
        if (newOrder.deliveryNote != null) {
          insertMap['deliveryNote'] = newOrder.deliveryNote!;
        }
        if (newOrder.latitude != null) {
          insertMap['latitude'] = newOrder.latitude!;
        }
        if (newOrder.longitude != null) {
          insertMap['longitude'] = newOrder.longitude!;
        }
        if (newOrder.isBorrowingContainers) {
          insertMap['isBorrowingContainers'] = true;
          if (newOrder.borrowedSlimCount != null) {
            insertMap['borrowedSlimCount'] = newOrder.borrowedSlimCount!;
          }
          if (newOrder.borrowedRoundCount != null) {
            insertMap['borrowedRoundCount'] = newOrder.borrowedRoundCount!;
          }
        }

        try {
          await client.from('orders').insert(insertMap);
          debugPrint('Successfully inserted order ${newOrder.id} to Supabase!');
        } catch (colErr) {
          debugPrint('Supabase initial insert failed: $colErr. Retrying with safe base columns...');
          // Remove custom columns if they do not exist in the database table
          insertMap.remove('deliveryNote');
          insertMap.remove('isBorrowingContainers');
          insertMap.remove('borrowedSlimCount');
          insertMap.remove('borrowedRoundCount');
          if (newOrder.deliveryNote != null && newOrder.deliveryNote!.isNotEmpty) {
            insertMap['deliveryAddress'] =
                '${newOrder.deliveryAddress} (Note: ${newOrder.deliveryNote})';
          }
          try {
            await client.from('orders').insert(insertMap);
            debugPrint('Successfully inserted order ${newOrder.id} with safe columns!');
          } catch (retryErr) {
            debugPrint('Supabase retry insert failed: $retryErr');
          }
        }
        
        // Refresh immediately with notify
        await fetchSupabaseOrders(silent: false);
      } catch (e) {
        debugPrint('Supabase insert failed: $e');
      }
    }

    _isLoading = false;
    notifyListeners();
    return newOrder;
  }

  // Driver Actions

  Future<bool> acceptJob({
    required String orderId,
    required String driverId,
    required String driverName,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return false;

    // Check if driver already has an active job
    final hasActive = _orders.any(
      (o) => o.driverId == driverId && o.orderStatus == OrderStatus.onDelivery,
    );
    if (hasActive) return false;

    _orders[index].driverId = driverId;
    _orders[index].driverName = driverName;
    _orders[index].orderStatus = OrderStatus.onDelivery;

    // Start live GPS broadcasting for driver
    LocationService().startBroadcasting(
      driverId: driverId,
      driverName: driverName,
      orderId: orderId,
    );

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('orders')
            .update({
              'driverId': driverId,
              'driverName': driverName,
              'orderStatus': OrderStatus.onDelivery.name,
            })
            .eq('id', orderId);
        await fetchSupabaseOrders(silent: true);
      } catch (e) {
        debugPrint('Supabase accept order update error: $e');
      }
    }

    notifyListeners();
    return true;
  }

  Future<bool> completeJob({
    required String orderId,
    required String driverId,
  }) async {
    final index = _orders.indexWhere(
      (o) => o.id == orderId && o.driverId == driverId,
    );
    if (index == -1) return false;

    _orders[index].orderStatus = OrderStatus.completed;
    _orders[index].paymentStatus = 'Paid';
    _orders[index].completedAt = DateTime.now();

    // Stop GPS broadcasting
    LocationService().stopBroadcasting();

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('orders')
            .update({
              'orderStatus': OrderStatus.completed.name,
              'paymentStatus': 'Paid',
              'completedAt': DateTime.now().toIso8601String(),
            })
            .eq('id', orderId);
        await fetchSupabaseOrders(silent: true);
      } catch (e) {
        debugPrint('Supabase complete order update error: $e');
      }
    }

    notifyListeners();
    return true;
  }

  void cashOutDriverEarnings(String driverId) {
    final currentEarnings = getDriverEarnings(driverId);
    if (currentEarnings <= 0) return;

    _driverCashedOutEarnings[driverId] =
        (_driverCashedOutEarnings[driverId] ?? 0.0) + currentEarnings;

    notifyListeners();
  }

  // Admin Actions

  Future<void> confirmOrder(String orderId) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;

    _orders[index].orderStatus = OrderStatus.confirmed;

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('orders')
            .update({'orderStatus': OrderStatus.confirmed.name})
            .eq('id', orderId);
        await fetchSupabaseOrders(silent: true);
      } catch (e) {
        debugPrint('Supabase confirm order update error: $e');
      }
    }

    notifyListeners();
  }

  Future<void> markOrderAsPaid(String orderId) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index != -1) {
      _orders[index].paymentStatus = 'Paid';
      notifyListeners();
    }

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('orders')
            .update({'paymentStatus': 'Paid'})
            .eq('id', orderId);
        await fetchSupabaseOrders(silent: false);
      } catch (e) {
        debugPrint('Supabase mark order paid error: $e');
      }
    }

    notifyListeners();
  }

  Future<void> markOrderRefunded(
    String orderId, {
    String? referenceNote,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    String? updatedNote;
    if (index != -1) {
      _orders[index].paymentStatus = 'Refunded';
      if (referenceNote != null && referenceNote.trim().isNotEmpty) {
        final existing = _orders[index].deliveryNote;
        updatedNote = (existing != null && existing.isNotEmpty)
            ? '$existing | Refund Ref: ${referenceNote.trim()}'
            : 'Refund Ref: ${referenceNote.trim()}';
      }
      notifyListeners();
    }

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        final payload = <String, dynamic>{'paymentStatus': 'Refunded'};
        if (updatedNote != null) {
          payload['deliveryNote'] = updatedNote;
        }
        try {
          await client.from('orders').update(payload).eq('id', orderId);
        } catch (_) {
          await client
              .from('orders')
              .update({'paymentStatus': 'Refunded'})
              .eq('id', orderId);
        }
        // Notify customer account to check their GCash balance
        if (index != -1) {
          final refundedOrder = _orders[index];
          final custId = refundedOrder.customerId.trim();
          if (custId.isNotEmpty) {
            final cleanOrder = orderId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
            final refSuffix =
                (referenceNote != null && referenceNote.trim().isNotEmpty)
                    ? ' (Ref: ${referenceNote.trim()})'
                    : '';
            try {
              await client.from('notifications').upsert(
                {
                  'id': 'notif_refund_confirmed_$cleanOrder',
                  'user_id': custId,
                  'target_role': 'customer',
                  'title': 'GCash Refund Confirmed — $orderId',
                  'message':
                      'Your ₱${refundedOrder.totalAmount.toStringAsFixed(2)} refund for order $orderId$refSuffix has been confirmed. Please check your GCash balance to confirm that the refund has been credited to your account.',
                  'type': 'refund_confirmed',
                  'order_id': orderId,
                  'is_read': false,
                },
                onConflict: 'id',
                ignoreDuplicates: true,
              );
            } catch (notifErr) {
              debugPrint('Supabase refund notification insert skipped: $notifErr');
            }
          }
        }
        await fetchSupabaseOrders(silent: false);
      } catch (e) {
        debugPrint('Supabase mark order refunded error: $e');
      }
    }

    notifyListeners();
  }

  Future<void> declineOrderRefund(
    String orderId, {
    String? reason,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    String? updatedNote;
    if (index != -1) {
      _orders[index].paymentStatus = 'Refund Declined';
      if (reason != null && reason.trim().isNotEmpty) {
        final existing = _orders[index].deliveryNote;
        updatedNote = (existing != null && existing.isNotEmpty)
            ? '$existing | Refund Declined: ${reason.trim()}'
            : 'Refund Declined: ${reason.trim()}';
      }
      notifyListeners();
    }

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        final payload = <String, dynamic>{'paymentStatus': 'Refund Declined'};
        if (updatedNote != null) {
          payload['deliveryNote'] = updatedNote;
        }
        try {
          await client.from('orders').update(payload).eq('id', orderId);
        } catch (_) {
          await client
              .from('orders')
              .update({'paymentStatus': 'Refund Declined'})
              .eq('id', orderId);
        }
        await fetchSupabaseOrders(silent: false);
      } catch (e) {
        debugPrint('Supabase decline order refund error: $e');
      }
    }

    notifyListeners();
  }

  Future<void> assignDriver({
    required String orderId,
    required String driverId,
    required String driverName,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;

    _orders[index].driverId = driverId;
    _orders[index].driverName = driverName;
    _orders[index].orderStatus = OrderStatus.assigned;
    consumePlasticSealsForOrder(_orders[index]);

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client
            .from('orders')
            .update({
              'driverId': driverId,
              'driverName': driverName,
              'orderStatus': OrderStatus.assigned.name,
            })
            .eq('id', orderId);
        await fetchSupabaseOrders(silent: true);
      } catch (e) {
        debugPrint('Supabase assign driver update error: $e');
      }
    }

    notifyListeners();
  }

  Future<void> updateOrderStatus({
    required String orderId,
    required OrderStatus newStatus,
    String? driverId,
    String? driverName,
  }) async {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index == -1) return;

    final previousStatus = _orders[index].orderStatus;
    _orders[index].orderStatus = newStatus;

    if (newStatus == OrderStatus.confirmed ||
        newStatus == OrderStatus.assigned ||
        newStatus == OrderStatus.onDelivery ||
        newStatus == OrderStatus.completed) {
      consumePlasticSealsForOrder(_orders[index]);
    }

    if (newStatus == OrderStatus.completed && previousStatus != OrderStatus.completed) {
      _orders[index].paymentStatus = 'Paid';
      _orders[index].completedAt = DateTime.now();
      LocationService().stopBroadcasting();

      // Automatically resolve borrowed container on delivery completion (driver collects empty exchange jug)
      final lower = _orders[index].waterType.toLowerCase();
      final isNewContainerSale =
          lower.contains('complete set') ||
          lower.contains('set a') ||
          lower.contains('new container');
      if (!isNewContainerSale && !_orders[index].isCollectionJob && !_returnedGallonOrderIds.contains(orderId)) {
        returnBorrowedGallons(
          orderId: orderId,
          gallonType: _orders[index].waterType,
          quantity: _orders[index].quantity,
          customerName: _orders[index].customerName,
        );
      }
    } else if (newStatus == OrderStatus.cancelled && previousStatus != OrderStatus.cancelled) {
      // Auto-replenish stock and void any borrow record on order cancellation
      refundProductStock(
        _orders[index].waterType,
        _orders[index].quantity,
        isWalkIn: _orders[index].isWalkIn,
        isBorrowingContainers: _orders[index].isBorrowingContainers,
        borrowedSlimQty: _orders[index].borrowedSlimCount,
        borrowedRoundQty: _orders[index].borrowedRoundCount,
      );
      refundPlasticSealsForOrder(_orders[index]);
      _returnedGallonOrderIds.remove(orderId);
      _orders[index].paymentStatus =
          _orders[index].paymentStatus == 'Paid' ? 'Refund Pending' : 'Cancelled';
      // If Admin cancels a swap replacement order, restore the customer's free swap credit
      DeliveryIssueService.instance.restoreSwapFromCancelledOrder(
        customerId: _orders[index].customerId,
        customerName: _orders[index].customerName,
        waterType: _orders[index].waterType,
        deliveryNote: _orders[index].deliveryNote,
      );
    }
    if (driverId != null) {
      _orders[index].driverId = driverId;
    }
    if (driverName != null) {
      _orders[index].driverName = driverName;
    }

    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        final updateData = <String, dynamic>{'orderStatus': newStatus.name};
        if (newStatus == OrderStatus.completed) {
          updateData['paymentStatus'] = 'Paid';
          updateData['completedAt'] = DateTime.now().toIso8601String();
        } else if (newStatus == OrderStatus.cancelled) {
          updateData['paymentStatus'] = _orders[index].paymentStatus;
        }
        if (driverId != null) updateData['driverId'] = driverId;
        if (driverName != null) updateData['driverName'] = driverName;

        await client.from('orders').update(updateData).eq('id', orderId);
        await fetchSupabaseOrders(silent: true);
      } catch (e) {
        debugPrint('Supabase admin update order error: $e');
      }
    }

    notifyListeners();
  }

  /// Delete an order transaction permanently
  Future<bool> deleteOrder(String orderId) async {
    _orders.removeWhere((o) => o.id == orderId);
    _returnedGallonOrderIds.remove(orderId);
    bool success = true;
    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client.from('orders').delete().eq('id', orderId);
      } catch (e) {
        debugPrint('Supabase delete order error: $e');
        success = false;
      }
    }
    notifyListeners();
    return success;
  }

  /// Permanently remove ALL orders/transactions from Supabase (syncs across Admin, Driver & Customer)
  Future<bool> clearAllTransactions() async {
    _orders.clear();
    _returnedGallonOrderIds.clear();
    InventoryStorage.saveReturnedGallonOrders(_returnedGallonOrderIds);
    bool success = true;
    if (_isSupabaseConfigured) {
      try {
        final client = Supabase.instance.client;
        await client.from('orders').delete().neq('id', '');
      } catch (e) {
        debugPrint('Supabase clear all orders error: $e');
        success = false;
      }
    }
    notifyListeners();
    return success;
  }

  // Helper Queries

  // Customer Queries
  List<OrderModel> getCustomerOrders(String customerId) {
    if (customerId.isEmpty) return [];
    return _orders.where((o) => o.customerId == customerId).toList();
  }

  List<OrderModel> getCustomerDeliveries(String customerId) {
    if (customerId.isEmpty) return [];
    return _orders.where((o) => o.customerId == customerId).toList();
  }

  int getCustomerRewardPoints(String customerId) {
    if (customerId.isEmpty) return 0;
    final completed = getCustomerOrders(
      customerId,
    ).where((o) => o.orderStatus == OrderStatus.completed);
    int points = 100;
    for (var o in completed) {
      points += o.quantity * 10;
    }
    return points;
  }

  // Driver Queries
  bool _driverMatches(OrderModel o, String driverId, String? driverName, String? driverEmail) {
    final cleanId = driverId.trim();
    final cleanName = driverName?.trim().toLowerCase();
    final cleanEmail = driverEmail?.trim().toLowerCase();

    if (cleanId.isNotEmpty && o.driverId != null && o.driverId == cleanId) {
      return true;
    }
    if (cleanName != null && cleanName.isNotEmpty && o.driverName != null) {
      final oName = o.driverName!.trim().toLowerCase();
      if (oName == cleanName || oName.contains(cleanName) || cleanName.contains(oName)) {
        return true;
      }
    }
    if (cleanEmail != null && cleanEmail.isNotEmpty) {
      if (o.driverId != null && o.driverId!.trim().toLowerCase() == cleanEmail) {
        return true;
      }
      final emailPrefix = cleanEmail.split('@').first;
      if (emailPrefix.length >= 3 && o.driverName != null) {
        if (o.driverName!.toLowerCase().replaceAll(' ', '').contains(emailPrefix)) {
          return true;
        }
      }
    }
    return false;
  }

  List<OrderModel> getAvailableDriverJobs(String driverId, {String? driverName, String? driverEmail}) {
    return _orders
        .where(
          (o) =>
              (o.orderStatus == OrderStatus.assigned || o.orderStatus == OrderStatus.confirmed) &&
              (o.driverId == null || o.driverId!.isEmpty || _driverMatches(o, driverId, driverName, driverEmail)),
        )
        .toList();
  }

  List<OrderModel> getAssignedDriverJobs(String driverId, {String? driverName, String? driverEmail}) {
    return _orders
        .where(
          (o) =>
              o.orderStatus == OrderStatus.assigned && _driverMatches(o, driverId, driverName, driverEmail),
        )
        .toList();
  }

  OrderModel? getActiveDriverJob(String driverId, {String? driverName, String? driverEmail}) {
    final list = _orders.where(
      (o) => o.orderStatus == OrderStatus.onDelivery && _driverMatches(o, driverId, driverName, driverEmail),
    );
    return list.isNotEmpty ? list.first : null;
  }

  List<OrderModel> getDriverCompletedJobs(String driverId, {String? driverName, String? driverEmail}) {
    return _orders
        .where(
          (o) =>
              o.orderStatus == OrderStatus.completed && _driverMatches(o, driverId, driverName, driverEmail),
        )
        .toList();
  }

  double getDriverEarnings(String driverId) {
    final completed = getDriverCompletedJobs(driverId);
    double gross = 0.0;
    for (var job in completed) {
      gross += job.totalAmount * 0.5;
    }
    final cashedOut = _driverCashedOutEarnings[driverId] ?? 0.0;
    return max(0.0, gross - cashedOut);
  }

  /// Applies an immediate local paymentStatus update after Xendit refund API
  /// responds so Total Revenue, GCash Collected, and Total Refunded update
  /// instantaneously before the Supabase refresh completes.
  void applyLocalRefundStatus(String orderId, String newPaymentStatus) {
    final index = _orders.indexWhere((o) => o.id == orderId);
    if (index != -1) {
      _orders[index].paymentStatus = newPaymentStatus;
      notifyListeners();
    }
  }

  // Admin Analytics Queries
  /// True when Xendit/Admin has accepted or completed the refund (deducted from revenue).
  static bool isOrderRefundedOut(OrderModel order) {
    return order.paymentStatus == 'Refunded' ||
        order.paymentStatus == 'Refund Processing';
  }

  /// True when the order's money is currently collected & held by the station.
  /// - Counted while Paid, Refund Pending (not yet refunded), Refund Declined (kept),
  ///   or Completed non-cancelled orders.
  /// - Automatically deducted once status becomes Refund Processing or Refunded.
  static bool isOrderRevenueCollected(OrderModel order) {
    if (order.isCollectionJob ||
        order.waterType.toLowerCase().contains('gallon collection')) {
      return false;
    }
    if (isOrderRefundedOut(order)) return false;
    if (order.paymentStatus == 'Paid' ||
        order.paymentStatus == 'Refund Pending' ||
        order.paymentStatus == 'Refund Declined') {
      return true;
    }
    if (order.orderStatus == OrderStatus.completed &&
        order.paymentStatus != 'Cancelled') {
      return true;
    }
    return false;
  }

  double getTotalRevenue() {
    double total = 0.0;
    for (var order in _orders) {
      if (isOrderRevenueCollected(order)) {
        total += order.totalAmount;
      }
    }
    return total;
  }

  double getTotalRefunded() {
    double total = 0.0;
    for (var order in _orders) {
      if (isOrderRefundedOut(order)) {
        total += order.totalAmount;
      }
    }
    return total;
  }

  double getGcashCollected() {
    double total = 0.0;
    for (var order in _orders) {
      if (isOrderRevenueCollected(order) &&
          order.paymentMethod.toLowerCase().contains('gcash')) {
        total += order.totalAmount;
      }
    }
    return total;
  }

  int getCompletedCount() {
    return _orders.where((o) => o.orderStatus == OrderStatus.completed).length;
  }

  int getPendingCount() {
    return _orders.where((o) => o.orderStatus == OrderStatus.pending).length;
  }

  int getActiveDeliveriesCount() {
    return _orders.where((o) => o.orderStatus == OrderStatus.onDelivery).length;
  }

  Future<void> fetchCustomerBorrows() async {
    if (!_isSupabaseConfigured) return;
    try {
      final response = await Supabase.instance.client
          .from('customer_borrows')
          .select()
          .order('created_at', ascending: false)
          .limit(200);
      _manualBorrows
        ..clear()
        ..addAll(
          (response as List).map(
            (e) => Map<String, dynamic>.from(e as Map),
          ),
        );
      notifyListeners();
    } catch (e) {
      debugPrint('fetchCustomerBorrows skipped: $e');
    }
  }

  final Set<String> _consumedSealOrderIds = {};

  ({int slim, int round}) _parseSlimAndRoundCounts(OrderModel order) {
    final lower = order.waterType.toLowerCase();
    final slimMatch = RegExp(r'(\d+)\s*slim', caseSensitive: false).firstMatch(lower);
    final roundMatch = RegExp(r'(\d+)\s*round', caseSensitive: false).firstMatch(lower);
    int slimQty = slimMatch != null ? int.tryParse(slimMatch.group(1)!) ?? 0 : 0;
    int roundQty = roundMatch != null ? int.tryParse(roundMatch.group(1)!) ?? 0 : 0;
    if (slimQty == 0 && roundQty == 0 && order.quantity > 0) {
      if (lower.contains('round')) {
        roundQty = order.quantity;
      } else {
        slimQty = order.quantity;
      }
    }
    return (slim: slimQty, round: roundQty);
  }

  void _adjustSealStock(String sealId, int delta, {String? orderId}) {
    final idx = _inventoryItems.indexWhere((p) => p['id'] == sealId);
    if (idx == -1) return;
    final item = _inventoryItems[idx];
    final currentStock = (item['stock'] as num).toDouble();
    final capacity = (item['capacity'] as num).toDouble();
    final newStock = max(0.0, currentStock + delta);
    item['stock'] = newStock;
    item['capacity'] = max(capacity, newStock);
    _syncInventoryToSupabase(item, action: 'update');
    if (delta != 0) {
      final isRefund = delta > 0;
      final logEntry = {
        'id':
            '${isRefund ? 'seal_refund' : 'seal_use'}_${DateTime.now().millisecondsSinceEpoch}_$sealId',
        'itemId': item['id'],
        'itemName': item['name'],
        'amount': delta.toDouble(),
        'previousStock': currentStock,
        'newStock': newStock,
        'unit': item['unit'] ?? 'Pieces',
        'timestamp': DateTime.now(),
        'restockedBy': isRefund ? 'System (Order Refund)' : 'System (Order Seal)',
        'notes': isRefund
            ? 'Returned seal from cancelled order${orderId != null ? ' $orderId' : ''}'
            : 'Used for order${orderId != null ? ' $orderId' : ''}',
      };
      _restockLogs.insert(0, logEntry);
      InventoryStorage.saveRestockLogs(_restockLogs);
      _syncRestockLogToSupabase(logEntry);
    }
  }

  /// Consumes plastic seals when water preparation is completed (order confirmed/dispatched):
  /// - Slim Gallon -> Faucet Seal, Big Cap Seal, Small Cap Seal
  /// - Round Gallon -> Round Jug Cap Seal
  void consumePlasticSealsForOrder(OrderModel order) {
    if (order.isCollectionJob || _consumedSealOrderIds.contains(order.id)) return;
    final counts = _parseSlimAndRoundCounts(order);
    if (counts.slim <= 0 && counts.round <= 0) return;

    _consumedSealOrderIds.add(order.id);
    if (counts.slim > 0) {
      _adjustSealStock('seal_faucet', -counts.slim, orderId: order.id);
      _adjustSealStock('seal_big_cap', -counts.slim, orderId: order.id);
      _adjustSealStock('seal_small_cap', -counts.slim, orderId: order.id);
    }
    if (counts.round > 0) {
      _adjustSealStock('seal_round_cap', -counts.round, orderId: order.id);
    }
    InventoryStorage.saveInventory(_inventoryItems);
    notifyListeners();
  }

  void refundPlasticSealsForOrder(OrderModel order) {
    if (!_consumedSealOrderIds.remove(order.id)) return;
    final counts = _parseSlimAndRoundCounts(order);
    if (counts.slim > 0) {
      _adjustSealStock('seal_faucet', counts.slim, orderId: order.id);
      _adjustSealStock('seal_big_cap', counts.slim, orderId: order.id);
      _adjustSealStock('seal_small_cap', counts.slim, orderId: order.id);
    }
    if (counts.round > 0) {
      _adjustSealStock('seal_round_cap', counts.round, orderId: order.id);
    }
    InventoryStorage.saveInventory(_inventoryItems);
    notifyListeners();
  }

  void _adjustContainerStock(String itemId, int delta) {
    if (delta == 0) return;
    final idx = _inventoryItems.indexWhere((p) => p['id'] == itemId);
    if (idx == -1) return;
    final currentStock = (_inventoryItems[idx]['stock'] as num).toDouble();
    final newStock = max(0.0, currentStock + delta);
    final capacity = (_inventoryItems[idx]['capacity'] as num).toDouble();
    _inventoryItems[idx]['stock'] = newStock;
    _inventoryItems[idx]['capacity'] = max(capacity, newStock);
    _syncInventoryToSupabase(_inventoryItems[idx], action: 'update');
  }

  Future<void> addManualCustomerBorrow({
    String? customerId,
    required String customerName,
    String customerPhone = '',
    String deliveryAddress = '',
    required int slimQty,
    required int roundQty,
    String notes = '',
  }) async {
    if (slimQty <= 0 && roundQty <= 0) {
      throw Exception('Please enter at least 1 Slim or Round gallon.');
    }

    final cleanCustomerId =
        (customerId != null && customerId.trim().isNotEmpty)
            ? customerId.trim()
            : null;
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final rowsToInsert = <Map<String, dynamic>>[];
    if (slimQty > 0) {
      rowsToInsert.add({
        'customer_id': ?cleanCustomerId,
        'customer_name': customerName.trim(),
        'customer_phone': customerPhone.trim(),
        'delivery_address': deliveryAddress.trim(),
        'slim_qty': slimQty,
        'round_qty': 0,
        'notes': notes.trim(),
        'is_returned': false,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
    }
    if (roundQty > 0) {
      rowsToInsert.add({
        'customer_id': ?cleanCustomerId,
        'customer_name': customerName.trim(),
        'customer_phone': customerPhone.trim(),
        'delivery_address': deliveryAddress.trim(),
        'slim_qty': 0,
        'round_qty': roundQty,
        'notes': notes.trim(),
        'is_returned': false,
        'created_at': nowIso,
        'updated_at': nowIso,
      });
    }

    if (_isSupabaseConfigured) {
      final inserted = await Supabase.instance.client
          .from('customer_borrows')
          .insert(rowsToInsert)
          .select();
      for (final row in (inserted as List)) {
        _manualBorrows.insert(0, Map<String, dynamic>.from(row as Map));
      }
    } else {
      for (int i = 0; i < rowsToInsert.length; i++) {
        final localRow = Map<String, dynamic>.from(rowsToInsert[i]);
        localRow['id'] = 'local_${DateTime.now().millisecondsSinceEpoch}_$i';
        _manualBorrows.insert(0, localRow);
      }
    }

    _adjustContainerStock('item_slim_gallon', -slimQty);
    _adjustContainerStock('item_round_gallon', -roundQty);
    InventoryStorage.saveInventory(_inventoryItems);
    notifyListeners();
  }

  Future<void> updateManualCustomerBorrow({
    required String manualBorrowId,
    required String gallonType,
    required int newQty,
    String? notes,
  }) async {
    if (newQty <= 0) {
      throw Exception('Quantity must be at least 1.');
    }
    final idx = _manualBorrows.indexWhere(
      (b) => b['id']?.toString() == manualBorrowId,
    );
    if (idx == -1) return;

    final row = _manualBorrows[idx];
    final isSlim = gallonType.toLowerCase().contains('slim');
    final int oldQty = isSlim
        ? ((row['slim_qty'] as num?)?.toInt() ?? 0)
        : ((row['round_qty'] as num?)?.toInt() ?? 0);
    final bool isReturned = row['is_returned'] == true;
    final int delta = newQty - oldQty;

    final payload = <String, dynamic>{
      if (isSlim) 'slim_qty': newQty else 'round_qty': newQty,
      if (notes != null) 'notes': notes.trim(),
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };

    if (_isSupabaseConfigured && !manualBorrowId.startsWith('local_')) {
      await Supabase.instance.client
          .from('customer_borrows')
          .update(payload)
          .eq('id', manualBorrowId);
    }

    if (isSlim) {
      row['slim_qty'] = newQty;
    } else {
      row['round_qty'] = newQty;
    }
    if (notes != null) row['notes'] = notes.trim();

    if (!isReturned && delta != 0) {
      _adjustContainerStock(
        isSlim ? 'item_slim_gallon' : 'item_round_gallon',
        -delta,
      );
      InventoryStorage.saveInventory(_inventoryItems);
    }
    notifyListeners();
  }

  Future<void> deleteManualCustomerBorrow(String manualBorrowId) async {
    final idx = _manualBorrows.indexWhere(
      (b) => b['id']?.toString() == manualBorrowId,
    );
    if (idx == -1) return;

    final row = _manualBorrows[idx];
    final bool isReturned = row['is_returned'] == true;
    final int slimQty = (row['slim_qty'] as num?)?.toInt() ?? 0;
    final int roundQty = (row['round_qty'] as num?)?.toInt() ?? 0;

    if (_isSupabaseConfigured && !manualBorrowId.startsWith('local_')) {
      await Supabase.instance.client
          .from('customer_borrows')
          .delete()
          .eq('id', manualBorrowId);
    }

    _manualBorrows.removeAt(idx);
    if (!isReturned) {
      _adjustContainerStock('item_slim_gallon', slimQty);
      _adjustContainerStock('item_round_gallon', roundQty);
      InventoryStorage.saveInventory(_inventoryItems);
    }
    notifyListeners();
  }

  void _seedMockOrders() {
    // Fallback seed when Supabase is not configured
  }
}
