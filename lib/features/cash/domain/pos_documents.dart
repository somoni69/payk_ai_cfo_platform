import '../../loyalty/domain/loyalty_models.dart';
import 'pos_pricing.dart';
import 'transaction_model.dart';

double _num(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.replaceAll(',', '.')) ?? 0;
}

double? _optNum(dynamic value) => value == null ? null : _num(value);

int _int(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

DateTime _time(dynamic value) =>
    DateTime.tryParse('${value ?? ''}')?.toLocal() ?? DateTime.now();

Map<String, dynamic>? _map(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

// ---------------------------------------------------------------- Касса PAYK ↔ «ПАЙК»

class PosLoyaltyLink {
  const PosLoyaltyLink({
    required this.enabled,
    this.terminalId,
    this.terminalName,
    this.formatCode,
  });

  final bool enabled;
  final int? terminalId;
  final String? terminalName;
  final String? formatCode;

  bool get available => enabled && terminalId != null;
  bool get programOff => !enabled && terminalId != null;

  factory PosLoyaltyLink.fromJson(Map<String, dynamic> json) {
    final t = _map(json['terminal']);
    return PosLoyaltyLink(
      enabled: json['enabled'] == true,
      terminalId: t == null ? null : _int(t['id']),
      terminalName: t?['name']?.toString(),
      formatCode: t?['format_code']?.toString(),
    );
  }
}

class PosLoyaltyInput {
  const PosLoyaltyInput({
    required this.previewId,
    required this.expectedCash,
    required this.expectedCoupon,
    required this.expectedPayk,
  });

  final int previewId;
  final double expectedCash;
  final double expectedCoupon;
  final double expectedPayk;

  Map<String, dynamic> toJson() => {
    'preview_id': previewId,
    'expected_cash': moneyApi(expectedCash),
    'expected_coupon': moneyApi(expectedCoupon),
    'expected_payk': moneyApi(expectedPayk),
  };
}

class PosLoyaltyCart {
  const PosLoyaltyCart({
    required this.pos,
    required this.beforeCoupon,
    required this.coupon,
    required this.total,
  });

  final LoyaltyPosState pos;
  final double beforeCoupon;
  final double coupon;
  final double total;

  factory PosLoyaltyCart.fromJson(Map<String, dynamic> json) {
    final cart = _map(json['cart']) ?? const <String, dynamic>{};
    return PosLoyaltyCart(
      pos: LoyaltyPosState.fromJson(json),
      beforeCoupon: _num(cart['before_coupon']),
      coupon: _num(cart['coupon']),
      total: _num(cart['total']),
    );
  }
}

class PosLookupBill {
  const PosLookupBill({
    required this.posReceiptId,
    required this.extId,
    required this.ts,
    required this.amount,
    required this.mode,
    required this.format,
    required this.state,
    this.receiptNo,
  });

  final int posReceiptId;
  final int? receiptNo;
  final String extId;
  final String ts;
  final double amount;
  final String mode;
  final String format;
  final String state;

  factory PosLookupBill.fromJson(Map<String, dynamic> json) {
    return PosLookupBill(
      posReceiptId: _int(json['pos_receipt_id']),
      receiptNo: json['receipt_no'] == null ? null : _int(json['receipt_no']),
      extId: '${json['ext_id'] ?? ''}',
      ts: '${json['ts'] ?? ''}',
      amount: _num(json['amount']),
      mode: '${json['mode'] ?? 'earn'}',
      format: '${json['format'] ?? ''}',
      state: '${json['state'] ?? ''}',
    );
  }
}

class PosLookupResult {
  const PosLookupResult({required this.member, required this.bills});

  final LoyaltyMember member;
  final List<PosLookupBill> bills;

  factory PosLookupResult.fromJson(Map<String, dynamic> json) {
    final rawBills = json['bills'];
    return PosLookupResult(
      member: LoyaltyMember.fromJson(_map(json['member']) ?? const {}),
      bills: rawBills is List
          ? [
              for (final item in rawBills)
                if (item is Map)
                  PosLookupBill.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

class ReturnQuote {
  const ReturnQuote({
    required this.total,
    required this.paykBack,
    required this.moneyBack,
    required this.reversedEarn,
    required this.burnLost,
    required this.memberDeleted,
    this.paykKept = 0,
    this.couponAction,
    this.reversedCoupon = 0,
    this.couponValidTo,
  });

  final double total;
  final double paykBack;
  final double moneyBack;
  final double reversedEarn;
  final double burnLost;
  final bool memberDeleted;
  final double paykKept;
  final String? couponAction;
  final double reversedCoupon;
  final String? couponValidTo;

  factory ReturnQuote.fromJson(Map<String, dynamic> json) {
    return ReturnQuote(
      total: _num(json['total']),
      paykBack: _num(json['payk_back']),
      moneyBack: _num(json['money_back']),
      reversedEarn: _num(json['reversed_earn']),
      burnLost: _num(json['burn_lost']),
      memberDeleted: json['member_deleted'] == true,
      paykKept: _num(json['payk_kept']),
      couponAction: json['coupon_action']?.toString(),
      reversedCoupon: _num(json['reversed_coupon']),
      couponValidTo: json['coupon_valid_to']?.toString(),
    );
  }
}

class ReceiptLoyalty {
  const ReceiptLoyalty({
    required this.billId,
    required this.earn,
    required this.burn,
    required this.round,
    required this.coupon,
    this.mode,
    this.memberName,
    this.memberPhone,
    this.memberStatus,
  });

  final int billId;
  final String? memberName;
  final String? memberPhone;
  final int? memberStatus;
  final double earn;
  final double burn;
  final double round;
  final double coupon;
  final String? mode;

  factory ReceiptLoyalty.fromJson(Map<String, dynamic> json) {
    final bill = _map(json['bill']);
    final src = bill ?? json;
    final member = _map(json['member']);
    final name =
        member?['name']?.toString() ?? member?['first_name']?.toString();
    return ReceiptLoyalty(
      billId: _int(json['bill_id'] ?? src['id']),
      memberName: name,
      memberPhone: member?['phone']?.toString(),
      memberStatus: member?['status'] == null ? null : _int(member!['status']),
      earn: _num(src['earn']),
      burn: _num(src['burn']),
      round: _num(src['round']),
      coupon: _num(src['coupon']),
      mode: src['mode']?.toString(),
    );
  }
}

// ---------------------------------------------------------------- чеки, списания, отложенные

class PosReceiptLine {
  const PosReceiptLine({
    required this.movementId,
    required this.kind,
    required this.productId,
    required this.productName,
    required this.unit,
    required this.qty,
    required this.price,
    required this.discount,
    required this.amount,
    required this.returnedQty,
    required this.toWriteoff,
  });

  final int movementId;
  final String kind;
  final int productId;
  final String productName;
  final String unit;
  final double qty;
  final double price;
  final double discount;
  final double amount;
  final double returnedQty;
  final bool toWriteoff;

  double get leftQty {
    final left = qty - returnedQty;
    if (left < 0) return 0;
    if (left > qty) return qty;
    return left;
  }

  factory PosReceiptLine.fromJson(Map<String, dynamic> json) {
    return PosReceiptLine(
      movementId: _int(json['movement_id']),
      kind: '${json['kind'] ?? 'sale'}',
      productId: _int(json['product_id']),
      productName: '${json['product_name'] ?? ''}',
      unit: '${json['unit'] ?? ''}',
      qty: _num(json['qty']),
      price: _num(json['price']),
      discount: _num(json['discount']),
      amount: _num(json['amount']),
      returnedQty: _num(json['returned_qty']),
      toWriteoff: json['to_writeoff'] == true,
    );
  }
}

class PosReceipt {
  const PosReceipt({
    required this.id,
    required this.receiptNo,
    required this.kind,
    required this.amount,
    required this.paymentMethod,
    required this.registerId,
    required this.registerName,
    required this.cashierName,
    required this.occurredAt,
    required this.linesCount,
    required this.returnState,
    required this.discountAmount,
    required this.comment,
    this.lines = const [],
    this.refundTotal = 0,
    this.saleTotal = 0,
    this.paykAmount,
    this.loyalty,
    this.paykBack,
    this.burnLost,
    this.paykKept,
    this.loyaltyNote,
    this.loyaltyNoteCode,
  });

  final int id;
  final int? receiptNo;
  final String kind;
  final double amount;
  final String paymentMethod;
  final int registerId;
  final String? registerName;
  final String? cashierName;
  final DateTime occurredAt;
  final int linesCount;
  final String returnState;
  final double discountAmount;
  final String? comment;
  final List<PosReceiptLine> lines;
  final double refundTotal;
  final double saleTotal;
  final double? paykAmount;
  final ReceiptLoyalty? loyalty;
  final double? paykBack;
  final double? burnLost;
  final double? paykKept;
  final String? loyaltyNote;
  final String? loyaltyNoteCode;

  bool get canAct => kind == 'sale' && returnState != 'full';

  factory PosReceipt.fromJson(Map<String, dynamic> json) {
    final rawLines = json['lines'];
    final rawLoyalty = _map(json['loyalty']);
    return PosReceipt(
      id: _int(json['id']),
      receiptNo: json['receipt_no'] == null ? null : _int(json['receipt_no']),
      kind: '${json['pos_kind'] ?? 'sale'}',
      amount: _num(json['amount']),
      paymentMethod: '${json['payment_method'] ?? 'cash'}',
      registerId: _int(json['register_id']),
      registerName: json['register_name']?.toString(),
      cashierName: json['created_by_name']?.toString(),
      occurredAt: _time(json['occurred_at']),
      linesCount: _int(json['lines_count']),
      returnState: '${json['return_state'] ?? 'none'}',
      discountAmount: _num(json['discount_amount']),
      comment: json['comment']?.toString(),
      lines: rawLines is List
          ? [
              for (final item in rawLines)
                if (item is Map)
                  PosReceiptLine.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      refundTotal: _num(json['refund_total']),
      saleTotal: _num(json['sale_total']),
      paykAmount: _optNum(json['payk_amount']),
      loyalty: rawLoyalty == null ? null : ReceiptLoyalty.fromJson(rawLoyalty),
      paykBack: _optNum(json['payk_back']),
      burnLost: _optNum(json['burn_lost']),
      paykKept: _optNum(json['payk_kept']),
      loyaltyNote: json['loyalty_note']?.toString(),
      loyaltyNoteCode: json['loyalty_note_code']?.toString(),
    );
  }
}

class PosReceiptPage {
  const PosReceiptPage({required this.items, required this.total});

  final List<PosReceipt> items;
  final int total;

  factory PosReceiptPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return PosReceiptPage(
      items: raw is List
          ? [
              for (final item in raw)
                if (item is Map)
                  PosReceipt.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      total: _int(json['total']),
    );
  }
}

class WriteoffLine {
  const WriteoffLine({
    required this.productName,
    required this.unit,
    required this.qty,
    required this.cost,
  });

  final String productName;
  final String unit;
  final double qty;
  final double cost;

  factory WriteoffLine.fromJson(Map<String, dynamic> json) {
    return WriteoffLine(
      productName: '${json['product_name'] ?? ''}',
      unit: '${json['unit'] ?? ''}',
      qty: _num(json['qty']),
      cost: _num(json['cost']),
    );
  }
}

class WriteoffDoc {
  const WriteoffDoc({
    required this.id,
    required this.number,
    required this.reason,
    required this.comment,
    required this.totalCost,
    required this.author,
    required this.registerName,
    required this.returnReceiptNo,
    required this.occurredAt,
    required this.lines,
  });

  final int id;
  final int number;
  final String reason;
  final String? comment;
  final double totalCost;
  final String? author;
  final String? registerName;
  final int? returnReceiptNo;
  final DateTime occurredAt;
  final List<WriteoffLine> lines;

  factory WriteoffDoc.fromJson(Map<String, dynamic> json) {
    final raw = json['lines'];
    return WriteoffDoc(
      id: _int(json['id']),
      number: _int(json['number']),
      reason: '${json['reason'] ?? 'other'}',
      comment: json['comment']?.toString(),
      totalCost: _num(json['total_cost']),
      author: json['created_by_name']?.toString(),
      registerName: json['register_name']?.toString(),
      returnReceiptNo: json['return_receipt_no'] == null
          ? null
          : _int(json['return_receipt_no']),
      occurredAt: _time(json['occurred_at']),
      lines: raw is List
          ? [
              for (final item in raw)
                if (item is Map)
                  WriteoffLine.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

class WriteoffPage {
  const WriteoffPage({
    required this.items,
    required this.total,
    required this.totalCost,
  });

  final List<WriteoffDoc> items;
  final int total;
  final double totalCost;

  factory WriteoffPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    return WriteoffPage(
      items: raw is List
          ? [
              for (final item in raw)
                if (item is Map)
                  WriteoffDoc.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      total: _int(json['total']),
      totalCost: _num(json['total_cost']),
    );
  }
}

class HeldCart {
  const HeldCart({
    required this.id,
    required this.registerId,
    required this.label,
    required this.lines,
    required this.receiptDiscount,
    required this.total,
    required this.createdByName,
    required this.createdAt,
    this.products = const [],
  });

  final int id;
  final int registerId;
  final String? label;
  final List<Map<String, dynamic>> lines;
  final Map<String, dynamic>? receiptDiscount;
  final double total;
  final String? createdByName;
  final DateTime createdAt;
  final List<SaleProduct> products;

  factory HeldCart.fromJson(Map<String, dynamic> json) {
    final rawLines = json['lines'];
    final rawProducts = json['products'];
    return HeldCart(
      id: _int(json['id']),
      registerId: _int(json['register_id']),
      label: json['label']?.toString(),
      lines: rawLines is List
          ? [
              for (final item in rawLines)
                if (item is Map) Map<String, dynamic>.from(item),
            ]
          : const [],
      receiptDiscount: _map(json['receipt_discount']),
      total: _num(json['total']),
      createdByName: json['created_by_name']?.toString(),
      createdAt: _time(json['created_at']),
      products: rawProducts is List
          ? [
              for (final item in rawProducts)
                if (item is Map) _product(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

SaleProduct _product(Map<String, dynamic> json) {
  return SaleProduct(
    id: '${json['id'] ?? ''}',
    name: '${json['name'] ?? ''}',
    sku: json['sku']?.toString(),
    barcode: json['barcode']?.toString(),
    unit: '${json['unit'] ?? 'шт'}',
    price: _num(json['price']),
    stockQty: _num(json['stock_qty']),
    imageUrl: json['image_url']?.toString(),
  );
}

class PosSaleLine {
  const PosSaleLine({
    required this.productId,
    required this.qty,
    required this.price,
    this.discountPercent,
  });

  final int productId;
  final double qty;
  final double price;
  final double? discountPercent;

  Map<String, dynamic> toJson() => {
    'product_id': productId,
    'qty': qtyApi(qty),
    'price': moneyApi(price),
    if (discountPercent != null && discountPercent! > 0)
      'discount': {'percent': moneyApi(discountPercent!)},
  };
}

class ReturnLineInput {
  const ReturnLineInput({
    required this.movementId,
    required this.qty,
    this.toWriteoff = false,
  });

  final int movementId;
  final double qty;
  final bool toWriteoff;

  Map<String, dynamic> toJson() => {
    'movement_id': movementId,
    'qty': qtyApi(qty),
    'to_writeoff': toWriteoff,
  };
}

/// Чеки, возвраты, обмены, списания, отложенные корзины, движения ящика и связка с «ПАЙК».
abstract class PosDocumentsRepository {
  Future<PosLoyaltyLink> posLoyalty(int registerId);

  Future<PosLoyaltyCart> pricePosLoyaltyCart({
    required int previewId,
    required int registerId,
    required List<PosSaleLine> lines,
    double? receiptDiscountPercent,
    required String pay,
    double? cardAmount,
  });

  Future<PosLookupResult> lookupPosLoyalty({
    required int terminalId,
    required String code,
  });

  Future<ReturnQuote> quoteReturn({
    required int receiptId,
    required int registerId,
    required List<ReturnLineInput> lines,
  });

  Future<PosReceipt> sell({
    required int registerId,
    required List<PosSaleLine> lines,
    required String paymentMethod,
    required double expectedTotal,
    double? cashAmount,
    int? bankId,
    double? receiptDiscountPercent,
    int? heldId,
    String? pin,
    PosLoyaltyInput? loyalty,
    required String requestId,
  });

  Future<PosReceiptPage> receipts({
    String? kind,
    int? number,
    String? barcode,
    int page = 1,
  });

  Future<PosReceipt> receipt(int id);

  Future<PosReceipt> returnReceipt({
    required int receiptId,
    required int registerId,
    required List<ReturnLineInput> lines,
    required String paymentMethod,
    String? writeoffReason,
    String? comment,
    String? pin,
    double? expectedTotal,
    double? expectedPayk,
    double? expectedPaykKept,
    required String requestId,
  });

  Future<PosReceipt> exchangeReceipt({
    required int receiptId,
    required int registerId,
    required List<ReturnLineInput> lines,
    required List<PosSaleLine> newLines,
    required String paymentMethod,
    String? writeoffReason,
    String? comment,
    String? pin,
    double? expectedTotal,
    double? expectedPayk,
    double? expectedPaykKept,
    required String requestId,
  });

  Future<WriteoffPage> writeoffs({String? reason, int page = 1});

  Future<WriteoffDoc> createWriteoff({
    int? registerId,
    required String reason,
    String? comment,
    required List<PosSaleLine> lines,
    String? pin,
  });

  Future<List<HeldCart>> heldCarts({int? registerId});

  Future<HeldCart> holdCart({
    required int registerId,
    String? label,
    required List<PosSaleLine> lines,
    double? receiptDiscountPercent,
  });

  Future<HeldCart> restoreHeld(int id);

  Future<void> archiveHeld(int id, {String? pin});

  Future<void> cashMove({
    required int registerId,
    required String direction,
    required double amount,
    required String comment,
    String? pin,
    required String requestId,
  });
}
