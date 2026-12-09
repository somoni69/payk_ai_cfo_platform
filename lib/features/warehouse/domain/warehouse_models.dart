/// Модель товара на складе.
class WarehouseProduct {
  final String id;
  final String name;
  final String? sku;
  final String? barcode;
  final String? categoryId;
  final String? categoryName;
  final double? minStock;
  final String? imageUrl;
  final String unit;
  final double price;
  final double? costPrice;
  final double stockQty;
  final String? externalId;

  const WarehouseProduct({
    required this.id,
    required this.name,
    this.sku,
    this.barcode,
    this.categoryId,
    this.categoryName,
    this.minStock,
    this.imageUrl,
    required this.unit,
    required this.price,
    this.costPrice,
    required this.stockQty,
    this.externalId,
  });

  WarehouseProduct copyWith({
    String? id,
    String? name,
    String? sku,
    String? barcode,
    bool clearBarcode = false,
    String? categoryId,
    bool clearCategory = false,
    String? categoryName,
    double? minStock,
    bool clearMinStock = false,
    String? imageUrl,
    bool clearImage = false,
    String? unit,
    double? price,
    double? costPrice,
    double? stockQty,
    String? externalId,
  }) {
    return WarehouseProduct(
      id: id ?? this.id,
      name: name ?? this.name,
      sku: sku ?? this.sku,
      barcode: clearBarcode ? null : (barcode ?? this.barcode),
      categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
      categoryName: clearCategory ? null : (categoryName ?? this.categoryName),
      minStock: clearMinStock ? null : (minStock ?? this.minStock),
      imageUrl: clearImage ? null : (imageUrl ?? this.imageUrl),
      unit: unit ?? this.unit,
      price: price ?? this.price,
      costPrice: costPrice ?? this.costPrice,
      stockQty: stockQty ?? this.stockQty,
      externalId: externalId ?? this.externalId,
    );
  }
}

/// Модель складской операции перемещения товара (приход/расход).
class ProductCategory {
  final String id;
  final String name;

  const ProductCategory({required this.id, required this.name});
}

class WarehouseMovement {
  final String id;
  final String productId;
  final String productName;
  final String direction; // 'income' (приход) или 'expense' (расход)
  final double qty;
  final double amount;
  final String? note;
  final DateTime occurredAt;
  final String? cashOperationId;

  const WarehouseMovement({
    required this.id,
    required this.productId,
    required this.productName,
    required this.direction,
    required this.qty,
    required this.amount,
    this.note,
    required this.occurredAt,
    this.cashOperationId,
  });
}

/// Сводные метрики склада.
class WarehouseSummaryData {
  final int productsCount;
  final double totalStockValue;

  const WarehouseSummaryData({
    required this.productsCount,
    required this.totalStockValue,
  });

  WarehouseSummaryData copyWith({int? productsCount, double? totalStockValue}) {
    return WarehouseSummaryData(
      productsCount: productsCount ?? this.productsCount,
      totalStockValue: totalStockValue ?? this.totalStockValue,
    );
  }
}

/// Партия завоза со сроком годности (`/warehouse/batches`).
class WarehouseBatch {
  final String id;
  final String productId;
  final String productName;
  final String? unit;
  final String? code;
  final double qty;
  final DateTime? expiryDate;
  final DateTime? receivedAt;
  final String? note;
  final int? daysLeft;
  final int? suggestedDiscount;

  const WarehouseBatch({
    required this.id,
    required this.productId,
    required this.productName,
    this.unit,
    this.code,
    required this.qty,
    this.expiryDate,
    this.receivedAt,
    this.note,
    this.daysLeft,
    this.suggestedDiscount,
  });

  bool get isExpired => daysLeft != null && daysLeft! < 0;
  bool get isUrgent => daysLeft != null && daysLeft! >= 0 && daysLeft! < 7;
}

/// AI stock analysis (`GET /warehouse/analysis`) — opt-in, long-running.
class WarehouseStockAnalysis {
  final int totalItems;
  final int zeroItems;
  final double stockValue;
  final int expiringCount;
  final int expiredCount;
  final double atRiskAmount;
  final List<WarehouseLowStockRow> lowStock;
  final List<WarehouseExpiringRow> expiring;
  final String summary;

  const WarehouseStockAnalysis({
    required this.totalItems,
    required this.zeroItems,
    required this.stockValue,
    required this.expiringCount,
    required this.expiredCount,
    required this.atRiskAmount,
    this.lowStock = const [],
    this.expiring = const [],
    this.summary = '',
  });
}

class WarehouseLowStockRow {
  final String name;
  final double qty;
  final String unit;

  const WarehouseLowStockRow({
    required this.name,
    required this.qty,
    required this.unit,
  });
}

class WarehouseExpiringRow {
  final String batchId;
  final String productId;
  final String productName;
  final String? code;
  final String unit;
  final double qty;
  final DateTime? expiryDate;
  final int daysLeft;
  final bool expired;
  final double price;
  final int suggestedDiscount;
  final double? discountedPrice;
  final double atRiskAmount;

  const WarehouseExpiringRow({
    required this.batchId,
    required this.productId,
    required this.productName,
    this.code,
    required this.unit,
    required this.qty,
    this.expiryDate,
    required this.daysLeft,
    required this.expired,
    required this.price,
    required this.suggestedDiscount,
    this.discountedPrice,
    required this.atRiskAmount,
  });
}

/// Партия с истекающим сроком (`GET /warehouse/expiring`).
class ExpiringBatch {
  final int batchId;
  final int productId;
  final String productName;
  final String? code;
  final String unit;
  final double qty;
  final DateTime? expiryDate;
  final int daysLeft;
  final bool expired;
  final double price;
  final double suggestedDiscount;

  /// null — уценка не нужна (в т.ч. у просрочки: её списывают).
  final double? discountedPrice;
  final double atRiskAmount;

  const ExpiringBatch({
    required this.batchId,
    required this.productId,
    required this.productName,
    this.code,
    this.unit = '',
    this.qty = 0,
    this.expiryDate,
    this.daysLeft = 0,
    this.expired = false,
    this.price = 0,
    this.suggestedDiscount = 0,
    this.discountedPrice,
    this.atRiskAmount = 0,
  });

  factory ExpiringBatch.fromJson(Map<String, dynamic> j) {
    double d(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;
    int i(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
    final discounted = j['discounted_price'];
    return ExpiringBatch(
      batchId: i(j['batch_id']),
      productId: i(j['product_id']),
      productName: '${j['product_name'] ?? ''}',
      code: j['code']?.toString(),
      unit: '${j['unit'] ?? ''}',
      qty: d(j['qty']),
      expiryDate: DateTime.tryParse('${j['expiry_date'] ?? ''}'),
      daysLeft: i(j['days_left']),
      expired: j['expired'] == true,
      price: d(j['price']),
      suggestedDiscount: d(j['suggested_discount']),
      discountedPrice: discounted == null ? null : d(discounted),
      atRiskAmount: d(j['at_risk_amount']),
    );
  }
}
