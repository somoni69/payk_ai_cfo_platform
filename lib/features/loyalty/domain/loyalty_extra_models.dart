import 'loyalty_models.dart';
import 'loyalty_sizes.dart';

double? _optNum(dynamic value) => value == null ? null : jsonNum(value);
int? _optInt(dynamic value) => value == null ? null : jsonInt(value);
String? _optStr(dynamic value) {
  if (value == null) return null;
  final s = '$value'.trim();
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _mapList(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

// ---------------------------------------------------------------- версии настроек и подарки участника

class LoyaltyConfigVersion {
  const LoyaltyConfigVersion({
    required this.id,
    required this.effectiveFrom,
    required this.createdAt,
    required this.current,
    required this.future,
    this.note,
    this.author,
    this.changed = const [],
  });

  final int id;
  final String effectiveFrom;
  final String createdAt;
  final bool current;
  final bool future;
  final String? note;
  final String? author;
  final List<String> changed;

  factory LoyaltyConfigVersion.fromJson(Map<String, dynamic> json) {
    final rawChanged = json['changed'];
    return LoyaltyConfigVersion(
      id: jsonInt(json['id']),
      effectiveFrom: '${json['effective_from'] ?? ''}',
      createdAt: '${json['created_at'] ?? ''}',
      current: json['current'] == true,
      future: json['future'] == true,
      note: _optStr(json['note']),
      author: _optStr(json['author']),
      changed: rawChanged is List
          ? [for (final item in rawChanged) '$item']
          : const [],
    );
  }
}

class LoyaltyWelcomeGift {
  const LoyaltyWelcomeGift({
    required this.amount,
    required this.at,
    required this.source,
  });

  final double amount;
  final String at;
  final String source;

  factory LoyaltyWelcomeGift.fromJson(Map<String, dynamic> json) {
    return LoyaltyWelcomeGift(
      amount: jsonNum(json['amount']),
      at: '${json['at'] ?? ''}',
      source: '${json['source'] ?? 'register'}',
    );
  }
}

class LoyaltyMemberCoupon {
  const LoyaltyMemberCoupon({
    required this.id,
    required this.amount,
    required this.minBillSm,
    required this.minBillCl,
    this.minBillRs = 0,
    required this.validFrom,
    required this.validTo,
    required this.status,
    required this.year,
    this.usedAt,
  });

  final int id;
  final double amount;
  final double minBillSm;
  final double minBillCl;
  final double minBillRs;
  final String validFrom;
  final String validTo;
  final String status;
  final int year;
  final String? usedAt;

  factory LoyaltyMemberCoupon.fromJson(Map<String, dynamic> json) {
    return LoyaltyMemberCoupon(
      id: jsonInt(json['id']),
      amount: jsonNum(json['amount']),
      minBillSm: jsonNum(json['min_bill_sm']),
      minBillCl: jsonNum(json['min_bill_cl']),
      minBillRs: jsonNum(json['min_bill_rs']),
      validFrom: '${json['valid_from'] ?? ''}',
      validTo: '${json['valid_to'] ?? ''}',
      status: '${json['status'] ?? ''}',
      year: jsonInt(json['year']),
      usedAt: _optStr(json['used_at']),
    );
  }
}

class LoyaltyMemberMonth {
  const LoyaltyMemberMonth({
    required this.month,
    required this.statusStart,
    required this.statusEnd,
    required this.spend,
    this.spendSm = 0,
    this.spendCl = 0,
    this.spendRs = 0,
    required this.statusNext,
  });

  final String month;
  final int statusStart;
  final int statusEnd;
  final double spend;
  final double spendSm;
  final double spendCl;
  final double spendRs;
  final int statusNext;

  factory LoyaltyMemberMonth.fromJson(Map<String, dynamic> json) {
    return LoyaltyMemberMonth(
      month: '${json['month'] ?? ''}',
      statusStart: jsonInt(json['status_start']),
      statusEnd: jsonInt(json['status_end']),
      spend: jsonNum(json['spend']),
      spendSm: jsonNum(json['spend_sm']),
      spendCl: jsonNum(json['spend_cl']),
      spendRs: jsonNum(json['spend_rs']),
      statusNext: jsonInt(json['status_next']),
    );
  }
}

class LoyaltyReferrer {
  const LoyaltyReferrer({
    required this.id,
    required this.name,
    required this.phone,
    this.source,
  });

  final int id;
  final String name;
  final String phone;
  final String? source;

  factory LoyaltyReferrer.fromJson(Map<String, dynamic> json) {
    return LoyaltyReferrer(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      source: _optStr(json['source']),
    );
  }
}

class LoyaltyInvitee {
  const LoyaltyInvitee({
    required this.id,
    required this.name,
    required this.phone,
    required this.createdAt,
  });

  final int id;
  final String name;
  final String phone;
  final String createdAt;

  factory LoyaltyInvitee.fromJson(Map<String, dynamic> json) {
    return LoyaltyInvitee(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      createdAt: '${json['created_at'] ?? ''}',
    );
  }
}

class LoyaltyLedgerEntry {
  const LoyaltyLedgerEntry({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.createdAt,
    this.format,
    this.note,
    this.billExtId,
    this.expiresAt,
  });

  final int id;
  final String type;
  final double amount;
  final double balanceAfter;
  final String createdAt;
  final String? format;
  final String? note;
  final String? billExtId;
  final String? expiresAt;

  factory LoyaltyLedgerEntry.fromJson(Map<String, dynamic> json) {
    final bill = json['bill'] is Map ? jsonMap(json['bill']) : null;
    return LoyaltyLedgerEntry(
      id: jsonInt(json['id']),
      type: '${json['type'] ?? ''}',
      amount: jsonNum(json['amount']),
      balanceAfter: jsonNum(json['balance_after']),
      createdAt: '${json['created_at'] ?? ''}',
      format: _optStr(json['format']),
      note: _optStr(json['note']),
      billExtId: bill == null ? null : _optStr(bill['ext_id']),
      expiresAt: _optStr(json['expires_at']),
    );
  }
}

// ---------------------------------------------------------------- акции по размерам

class SizeOfferRow {
  const SizeOfferRow({
    required this.id,
    required this.type,
    required this.category,
    required this.targetSizes,
    required this.title,
    required this.currency,
    required this.status,
    required this.createdAt,
    required this.sentCount,
    required this.readCount,
    required this.claimedCount,
    required this.issuedCount,
    this.description,
    this.imageUrl,
    this.originalPrice,
    this.discountPrice,
    this.validHours,
    this.expiresAt,
    this.createdByName,
  });

  final int id;
  final String type;
  final String category;
  final List<String> targetSizes;
  final String title;
  final String? description;
  final String? imageUrl;
  final String? originalPrice;
  final String? discountPrice;
  final String currency;
  final int? validHours;
  final String? expiresAt;
  final String status;
  final String createdAt;
  final String? createdByName;
  final int sentCount;
  final int readCount;
  final int claimedCount;
  final int issuedCount;

  factory SizeOfferRow.fromJson(Map<String, dynamic> json) {
    return SizeOfferRow(
      id: jsonInt(json['id']),
      type: '${json['type'] ?? 'FLASH_SALE'}',
      category: '${json['category'] ?? 'SHOE'}',
      targetSizes: sizeList(json['target_sizes']),
      title: '${json['title'] ?? ''}',
      description: _optStr(json['description']),
      imageUrl: _optStr(json['image_url']),
      originalPrice: _optStr(json['original_price']),
      discountPrice: _optStr(json['discount_price']),
      currency: '${json['currency'] ?? 'TJS'}',
      validHours: _optInt(json['valid_hours']),
      expiresAt: _optStr(json['expires_at']),
      status: '${json['status'] ?? 'ACTIVE'}',
      createdAt: '${json['created_at'] ?? ''}',
      createdByName: _optStr(json['created_by_name']),
      sentCount: jsonInt(json['sent_count']),
      readCount: jsonInt(json['read_count']),
      claimedCount: jsonInt(json['claimed_count']),
      issuedCount: jsonInt(json['issued_count']),
    );
  }
}

class SizeOffersPage {
  const SizeOffersPage({
    required this.items,
    this.nextBeforeId,
    this.serverNow,
  });

  final List<SizeOfferRow> items;
  final int? nextBeforeId;
  final String? serverNow;

  factory SizeOffersPage.fromJson(Map<String, dynamic> json) {
    return SizeOffersPage(
      items: [
        for (final m in _mapList(json['items'])) SizeOfferRow.fromJson(m),
      ],
      nextBeforeId: _optInt(json['next_before_id']),
      serverNow: _optStr(json['server_now']),
    );
  }
}

class SizeOfferClaim {
  const SizeOfferClaim({
    required this.deliveryId,
    required this.memberId,
    required this.memberName,
    required this.phone,
    this.size,
    this.promoCode,
    this.claimedAt,
    this.issuedAt,
    this.issuedByName,
  });

  final int deliveryId;
  final int memberId;
  final String memberName;
  final String phone;
  final String? size;
  final String? promoCode;
  final String? claimedAt;
  final String? issuedAt;
  final String? issuedByName;

  factory SizeOfferClaim.fromJson(Map<String, dynamic> json) {
    return SizeOfferClaim(
      deliveryId: jsonInt(json['delivery_id']),
      memberId: jsonInt(json['member_id']),
      memberName: '${json['member_name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      size: _optStr(json['size']),
      promoCode: _optStr(json['promo_code']),
      claimedAt: _optStr(json['claimed_at']),
      issuedAt: _optStr(json['issued_at']),
      issuedByName: _optStr(json['issued_by_name']),
    );
  }
}

class SizeOfferDetail {
  const SizeOfferDetail({required this.offer, required this.claims});

  final SizeOfferRow offer;
  final List<SizeOfferClaim> claims;

  factory SizeOfferDetail.fromJson(Map<String, dynamic> json) {
    return SizeOfferDetail(
      offer: SizeOfferRow.fromJson(json),
      claims: [
        for (final m in _mapList(json['claims'])) SizeOfferClaim.fromJson(m),
      ],
    );
  }
}

class SizeOfferCreateResult {
  const SizeOfferCreateResult({
    required this.id,
    required this.matchedClientsCount,
    required this.sentCount,
    required this.truncated,
    required this.status,
    this.expiresAt,
    this.queuedCount,
    this.notQueuedReason,
  });

  final int id;
  final int matchedClientsCount;
  final int sentCount;
  final bool truncated;
  final String status;
  final String? expiresAt;
  final int? queuedCount;
  final String? notQueuedReason;

  factory SizeOfferCreateResult.fromJson(Map<String, dynamic> json) {
    return SizeOfferCreateResult(
      id: jsonInt(json['id']),
      matchedClientsCount: jsonInt(json['matched_clients_count']),
      sentCount: jsonInt(json['sent_count']),
      truncated: json['truncated'] == true,
      status: '${json['status'] ?? 'ACTIVE'}',
      expiresAt: _optStr(json['expires_at']),
      queuedCount: _optInt(json['queued_count']),
      notQueuedReason: _optStr(json['not_queued_reason']),
    );
  }
}

class OfferCodeView {
  const OfferCodeView({
    required this.promoCode,
    required this.offerId,
    required this.offerTitle,
    required this.offerType,
    required this.offerCategory,
    required this.offerStatus,
    required this.currency,
    required this.memberId,
    required this.memberName,
    required this.memberPhone,
    required this.canIssue,
    this.imageUrl,
    this.originalPrice,
    this.discountPrice,
    this.expiresAt,
    this.memberStatus,
    this.memberStatusName,
    this.size,
    this.claimedAt,
    this.issuedAt,
    this.issuedByName,
    this.reason,
  });

  final String promoCode;
  final int offerId;
  final String offerTitle;
  final String offerType;
  final String offerCategory;
  final String offerStatus;
  final String currency;
  final String? imageUrl;
  final String? originalPrice;
  final String? discountPrice;
  final String? expiresAt;
  final int memberId;
  final String memberName;
  final String memberPhone;
  final int? memberStatus;
  final String? memberStatusName;
  final String? size;
  final String? claimedAt;
  final String? issuedAt;
  final String? issuedByName;
  final bool canIssue;
  final String? reason;

  factory OfferCodeView.fromJson(Map<String, dynamic> json) {
    final offer = jsonMap(json['offer']);
    final member = jsonMap(json['member']);
    return OfferCodeView(
      promoCode: '${json['promo_code'] ?? ''}',
      offerId: jsonInt(offer['id']),
      offerTitle: '${offer['title'] ?? ''}',
      offerType: '${offer['type'] ?? 'FLASH_SALE'}',
      offerCategory: '${offer['category'] ?? 'SHOE'}',
      offerStatus: '${offer['status'] ?? ''}',
      currency: '${offer['currency'] ?? 'TJS'}',
      imageUrl: _optStr(offer['image_url']),
      originalPrice: _optStr(offer['original_price']),
      discountPrice: _optStr(offer['discount_price']),
      expiresAt: _optStr(offer['expires_at']),
      memberId: jsonInt(member['id']),
      memberName: '${member['name'] ?? ''}',
      memberPhone: '${member['phone'] ?? ''}',
      memberStatus: _optInt(member['status']),
      memberStatusName: _optStr(member['status_name']),
      size: _optStr(json['size']),
      claimedAt: _optStr(json['claimed_at']),
      issuedAt: _optStr(json['issued_at']),
      issuedByName: _optStr(json['issued_by_name']),
      canIssue: json['can_issue'] == true,
      reason: _optStr(json['reason']),
    );
  }
}

// ---------------------------------------------------------------- розыгрыши

class RaffleRow {
  const RaffleRow({
    required this.id,
    required this.title,
    required this.prizes,
    required this.startsOn,
    required this.endsOn,
    required this.stepAmount,
    required this.winnersCount,
    required this.state,
    required this.codes,
    required this.cancelled,
    required this.members,
    this.drawnAt,
  });

  final int id;
  final String title;
  final String prizes;
  final String startsOn;
  final String endsOn;
  final double stepAmount;
  final int winnersCount;
  final String state;
  final String? drawnAt;
  final int codes;
  final int cancelled;
  final int members;

  bool get hasCodes => codes + cancelled > 0;

  factory RaffleRow.fromJson(Map<String, dynamic> json) {
    final stats = jsonMap(json['stats']);
    return RaffleRow(
      id: jsonInt(json['id']),
      title: '${json['title'] ?? ''}',
      prizes: '${json['prizes'] ?? ''}',
      startsOn: '${json['starts_on'] ?? ''}',
      endsOn: '${json['ends_on'] ?? ''}',
      stepAmount: jsonNum(json['step_amount']),
      winnersCount: jsonInt(json['winners_count']),
      state: '${json['state'] ?? 'upcoming'}',
      drawnAt: _optStr(json['drawn_at']),
      codes: jsonInt(stats['codes']),
      cancelled: jsonInt(stats['cancelled']),
      members: jsonInt(stats['members']),
    );
  }
}

class RaffleWinner {
  const RaffleWinner({
    required this.place,
    required this.code,
    required this.memberId,
    required this.name,
    required this.phone,
    this.id,
    this.status = 'confirmed',
    this.reason,
    this.decidedAt,
    this.isStaff = false,
    this.staffRelative = false,
    this.bills = const [],
  });

  /// null — розыгрыш до проверки победителей.
  final int? id;
  final int place;

  /// check | confirmed | rejected.
  final String status;
  final String? reason;
  final String? decidedAt;
  final String code;
  final int memberId;
  final String name;
  final String phone;
  final bool isStaff;
  final bool staffRelative;
  final List<RaffleWinnerBill> bills;

  bool get needsCheck => id != null && status == 'check';

  factory RaffleWinner.fromJson(Map<String, dynamic> json) {
    final status = '${json['status'] ?? 'confirmed'}';
    return RaffleWinner(
      id: _optInt(json['id']),
      place: jsonInt(json['place']),
      status: const ['check', 'confirmed', 'rejected'].contains(status)
          ? status
          : 'confirmed',
      reason: _optStr(json['reason']),
      decidedAt: _optStr(json['decided_at']),
      code: '${json['code'] ?? ''}',
      memberId: jsonInt(json['member_id']),
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      isStaff: json['is_staff'] == true,
      staffRelative: json['staff_relative'] == true,
      bills: [
        for (final m in _mapList(json['bills'])) RaffleWinnerBill.fromJson(m),
      ],
    );
  }
}

class RaffleDetail {
  const RaffleDetail({required this.raffle, required this.winners});

  final RaffleRow raffle;
  final List<RaffleWinner> winners;

  factory RaffleDetail.fromJson(Map<String, dynamic> json) {
    return RaffleDetail(
      raffle: RaffleRow.fromJson(json),
      winners: [
        for (final m in _mapList(json['winners'])) RaffleWinner.fromJson(m),
      ],
    );
  }
}

class RaffleCodeRow {
  const RaffleCodeRow({
    required this.id,
    required this.code,
    required this.state,
    required this.createdAt,
    required this.memberId,
    required this.name,
    required this.phone,
    this.place,
    this.cancelReason,
    this.billExtId,
    this.billAmount,
    this.billFormat,
  });

  final int id;
  final String code;
  final String state;
  final int? place;
  final String? cancelReason;
  final String createdAt;
  final int memberId;
  final String name;
  final String phone;
  final String? billExtId;
  final double? billAmount;
  final String? billFormat;

  factory RaffleCodeRow.fromJson(Map<String, dynamic> json) {
    final bill = json['bill'] is Map ? jsonMap(json['bill']) : null;
    return RaffleCodeRow(
      id: jsonInt(json['id']),
      code: '${json['code'] ?? ''}',
      state: '${json['state'] ?? 'active'}',
      place: _optInt(json['place']),
      cancelReason: _optStr(json['cancel_reason']),
      createdAt: '${json['created_at'] ?? ''}',
      memberId: jsonInt(json['member_id']),
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      billExtId: bill == null ? null : _optStr(bill['ext_id']),
      billAmount: bill == null ? null : _optNum(bill['amount']),
      billFormat: bill == null ? null : _optStr(bill['format']),
    );
  }
}

class RaffleCodesPage {
  const RaffleCodesPage({required this.items, required this.more});

  final List<RaffleCodeRow> items;
  final bool more;

  factory RaffleCodesPage.fromJson(Map<String, dynamic> json) {
    return RaffleCodesPage(
      items: [
        for (final m in _mapList(json['items'])) RaffleCodeRow.fromJson(m),
      ],
      more: json['more'] == true,
    );
  }
}

class RaffleInput {
  const RaffleInput({
    required this.title,
    required this.prizes,
    required this.startsOn,
    required this.endsOn,
    required this.stepAmount,
    required this.winnersCount,
  });

  final String title;
  final String prizes;
  final String startsOn;
  final String endsOn;
  final String stepAmount;
  final int winnersCount;

  Map<String, dynamic> toJson() => {
    'title': title.trim(),
    'prizes': prizes.trim(),
    'starts_on': startsOn.trim(),
    'ends_on': endsOn.trim(),
    'step_amount': stepAmount.trim().replaceAll(',', '.'),
    'winners_count': winnersCount,
  };
}

// ---------------------------------------------------------------- обращения «Хато дар чек?»

class LoyaltyClaimRow {
  const LoyaltyClaimRow({
    required this.id,
    required this.memberName,
    required this.billNumber,
    required this.billTs,
    required this.billAmount,
    required this.kind,
    required this.status,
    required this.overdue,
    required this.reversed,
    this.memberId,
    this.memberPhone,
    this.billId,
    this.billFormat,
    this.text,
    this.decision,
    this.dueAt,
    this.createdAt,
    this.answerText,
    this.answeredAt,
    this.answeredBy,
  });

  final int id;
  final int? memberId;
  final String memberName;
  final String? memberPhone;
  final int? billId;
  final String billNumber;
  final String billTs;
  final double billAmount;
  final String? billFormat;
  final String kind;
  final String? text;
  final String status;
  final String? decision;
  final String? dueAt;
  final bool overdue;
  final String? createdAt;
  final String? answerText;
  final String? answeredAt;
  final String? answeredBy;
  final bool reversed;

  factory LoyaltyClaimRow.fromJson(Map<String, dynamic> json) {
    final rawMember = json['member'];
    int? memberId;
    var memberName = '';
    String? memberPhone;
    if (rawMember is Map) {
      final m = Map<String, dynamic>.from(rawMember);
      memberId = _optInt(m['id']);
      memberName = '${m['name'] ?? ''}';
      memberPhone = _optStr(m['phone']);
    } else if (rawMember != null) {
      memberName = '$rawMember';
    }
    final bill = jsonMap(json['bill']);
    return LoyaltyClaimRow(
      id: jsonInt(json['id']),
      memberId: memberId,
      memberName: memberName,
      memberPhone: memberPhone,
      billId: _optInt(bill['id']),
      billNumber: '${bill['number'] ?? '—'}',
      billTs: '${bill['ts'] ?? ''}',
      billAmount: jsonNum(bill['amount']),
      billFormat: _optStr(bill['format']),
      kind: '${json['kind'] ?? 'items'}',
      text: _optStr(json['text']),
      status: '${json['status'] ?? 'open'}',
      decision: _optStr(json['decision']),
      dueAt: _optStr(json['due_at']),
      overdue: json['overdue'] == true,
      createdAt: _optStr(json['created_at']),
      answerText: _optStr(json['answer_text']),
      answeredAt: _optStr(json['answered_at']),
      answeredBy: _optStr(json['answered_by']),
      reversed: json['reversed'] == true,
    );
  }
}

class LoyaltyClaimsPage {
  const LoyaltyClaimsPage({
    required this.items,
    required this.total,
    required this.open,
    required this.overdue,
  });

  final List<LoyaltyClaimRow> items;
  final int total;
  final int open;
  final int overdue;

  factory LoyaltyClaimsPage.fromJson(Map<String, dynamic> json) {
    return LoyaltyClaimsPage(
      items: [
        for (final m in _mapList(json['items'])) LoyaltyClaimRow.fromJson(m),
      ],
      total: jsonInt(json['total']),
      open: jsonInt(json['open']),
      overdue: jsonInt(json['overdue']),
    );
  }
}

class LoyaltyClaimDetail {
  const LoyaltyClaimDetail({required this.claim, this.receipt});

  final LoyaltyClaimRow claim;
  final MemberPurchase? receipt;

  factory LoyaltyClaimDetail.fromJson(Map<String, dynamic> json) {
    return LoyaltyClaimDetail(
      claim: LoyaltyClaimRow.fromJson(json),
      receipt: json['receipt'] is Map
          ? MemberPurchase.fromJson(jsonMap(json['receipt']))
          : null,
    );
  }
}

// ---------------------------------------------------------------- покупки, ABC, сегмент, фильтр

class PurchaseCond {
  const PurchaseCond({
    required this.target,
    required this.ref,
    required this.cond,
    required this.window,
    this.fmt,
    this.notFmt,
    this.label,
  });

  final String target; // 'product' | 'group'
  final String ref;
  final String cond; // 'class_a' | 'regular' | 'bought' | 'not_bought'
  final int window; // 30 | 90 | 365
  final String? fmt;
  final String? notFmt;
  final String? label;

  Map<String, dynamic> toBody() => {
    'target': target,
    'ref': ref,
    'cond': cond,
    'window': window,
    'fmt': fmt,
    'not_fmt': notFmt,
  };
}

class LoyaltyProductHit {
  const LoyaltyProductHit({
    required this.key,
    required this.name,
    this.group,
    this.fmt,
  });

  final String key;
  final String name;
  final String? group;
  final String? fmt;

  factory LoyaltyProductHit.fromJson(Map<String, dynamic> json) {
    return LoyaltyProductHit(
      key: '${json['key'] ?? ''}',
      name: '${json['name'] ?? ''}',
      group: _optStr(json['group']),
      fmt: _optStr(json['fmt']),
    );
  }
}

class LoyaltyProductGroup {
  const LoyaltyProductGroup({
    required this.ref,
    required this.name,
    this.products = 0,
    this.fmt,
  });

  final String ref;
  final String name;
  final int products;
  final String? fmt;

  factory LoyaltyProductGroup.fromJson(Map<String, dynamic> json) {
    final code = _optStr(json['code']) ?? _optStr(json['key']) ?? '';
    final name = '${json['name'] ?? code}';
    return LoyaltyProductGroup(
      ref: code.isEmpty ? name : code,
      name: name,
      products: jsonInt(json['products']),
      fmt: _optStr(json['fmt']),
    );
  }
}

class PurchaseLine {
  const PurchaseLine({
    required this.lineNo,
    required this.name,
    required this.qty,
    required this.price,
    required this.amount,
    required this.returnedQty,
    required this.returnedAmount,
    required this.state,
    this.group,
    this.unit,
    this.estimated = false,
  });

  final int lineNo;
  final String name;
  final String? group;
  final double qty;
  final String? unit;
  final double price;
  final double amount;
  final double returnedQty;
  final double returnedAmount;
  final String state;
  final bool estimated;

  factory PurchaseLine.fromJson(Map<String, dynamic> json) {
    return PurchaseLine(
      lineNo: jsonInt(json['line_no']),
      name: '${json['name'] ?? ''}',
      group: _optStr(json['group']),
      qty: jsonNum(json['qty']),
      unit: _optStr(json['unit']),
      price: jsonNum(json['price']),
      amount: jsonNum(json['amount']),
      returnedQty: jsonNum(json['returned_qty']),
      returnedAmount: jsonNum(json['returned_amount']),
      state: '${json['state'] ?? 'none'}',
      estimated: json['estimated'] == true,
    );
  }
}

class PurchaseReturn {
  const PurchaseReturn({
    required this.ts,
    required this.amount,
    required this.reversedEarn,
    required this.refundedBurn,
    required this.refundedRound,
    required this.linesState,
    this.reason,
  });

  final String ts;
  final double amount;
  final double reversedEarn;
  final double refundedBurn;
  final double refundedRound;
  final String linesState;
  final String? reason;

  factory PurchaseReturn.fromJson(Map<String, dynamic> json) {
    return PurchaseReturn(
      ts: '${json['ts'] ?? ''}',
      amount: jsonNum(json['amount']),
      reversedEarn: jsonNum(json['reversed_earn']),
      refundedBurn: jsonNum(json['refunded_burn']),
      refundedRound: jsonNum(json['refunded_round']),
      linesState: '${json['lines_state'] ?? 'none'}',
      reason: _optStr(json['reason']),
    );
  }
}

class MemberPurchase {
  const MemberPurchase({
    required this.id,
    required this.number,
    required this.extId,
    required this.format,
    required this.ts,
    required this.amount,
    required this.mode,
    required this.earn,
    required this.burn,
    required this.round,
    required this.coupon,
    required this.state,
    this.terminalName,
    this.itemsStatus,
    this.lines = const [],
    this.returns = const [],
  });

  final int id;
  final String number;
  final String extId;
  final String format;
  final String ts;
  final double amount;
  final String mode;
  final double earn;
  final double burn;
  final double round;
  final double coupon;
  final String state;
  final String? terminalName;
  final String? itemsStatus;
  final List<PurchaseLine> lines;
  final List<PurchaseReturn> returns;

  factory MemberPurchase.fromJson(Map<String, dynamic> json) {
    final rawTerminal = json['terminal'];
    String? terminalName;
    if (rawTerminal is Map) {
      terminalName = _optStr(rawTerminal['name']);
    } else if (rawTerminal != null) {
      terminalName = _optStr(rawTerminal);
    }
    return MemberPurchase(
      id: jsonInt(json['id']),
      number: '${json['number'] ?? json['ext_id'] ?? ''}',
      extId: '${json['ext_id'] ?? ''}',
      format: '${json['format'] ?? ''}',
      ts: '${json['ts'] ?? ''}',
      amount: jsonNum(json['amount']),
      mode: '${json['mode'] ?? 'earn'}',
      earn: jsonNum(json['earn']),
      burn: jsonNum(json['burn']),
      round: jsonNum(json['round']),
      coupon: jsonNum(json['coupon']),
      state: '${json['state'] ?? 'posted'}',
      terminalName: terminalName,
      itemsStatus: _optStr(json['items_status']),
      lines: [
        for (final m in _mapList(json['lines'])) PurchaseLine.fromJson(m),
      ],
      returns: [
        for (final m in _mapList(json['returns'])) PurchaseReturn.fromJson(m),
      ],
    );
  }
}

class MemberPurchasesPage {
  const MemberPurchasesPage({required this.items, this.nextBeforeId});

  final List<MemberPurchase> items;
  final int? nextBeforeId;

  factory MemberPurchasesPage.fromJson(Map<String, dynamic> json) {
    return MemberPurchasesPage(
      items: [
        for (final m in _mapList(json['items'])) MemberPurchase.fromJson(m),
      ],
      nextBeforeId: _optInt(json['next_before_id']),
    );
  }
}

class AbcRow {
  const AbcRow({
    required this.key,
    required this.name,
    required this.amount,
    required this.qty,
    required this.share,
    required this.abcClass,
    required this.visits,
    required this.isRegular,
    this.group,
    this.lastTs,
  });

  final String key;
  final String name;
  final String? group;
  final double amount;
  final double qty;
  final double share;
  final String abcClass;
  final int visits;
  final bool isRegular;
  final String? lastTs;

  factory AbcRow.fromJson(Map<String, dynamic> json) {
    return AbcRow(
      key: '${json['key'] ?? ''}',
      name: '${json['name'] ?? ''}',
      group: _optStr(json['group']),
      amount: jsonNum(json['amount']),
      qty: jsonNum(json['qty']),
      share: jsonNum(json['share']),
      abcClass: '${json['class'] ?? 'C'}',
      visits: jsonInt(json['visits']),
      isRegular: json['is_regular'] == true,
      lastTs: _optStr(json['last_ts']),
    );
  }
}

class MemberAbc {
  const MemberAbc({
    required this.visits,
    required this.fewData,
    required this.totalAmount,
    required this.totalItems,
    required this.rows,
    required this.favourites,
    required this.favouriteGroups,
  });

  final int visits;
  final bool fewData;
  final double totalAmount;
  final int totalItems;
  final List<AbcRow> rows;
  final List<String> favourites;
  final List<String> favouriteGroups;

  factory MemberAbc.fromJson(Map<String, dynamic> json) {
    final totals = jsonMap(json['totals']);
    final favs = json['favourites'];
    final favGroups = json['favourite_groups'];
    return MemberAbc(
      visits: jsonInt(json['visits']),
      fewData: json['few_data'] == true,
      totalAmount: jsonNum(totals['amount']),
      totalItems: jsonInt(totals['items']),
      rows: [for (final m in _mapList(json['rows'])) AbcRow.fromJson(m)],
      favourites: favs is List ? [for (final f in favs) '$f'] : const [],
      favouriteGroups: favGroups is List
          ? [for (final f in favGroups) '$f']
          : const [],
    );
  }
}

class SegmentWindowCard {
  const SegmentWindowCard({
    required this.segment,
    required this.classSum,
    required this.classFreq,
    required this.amount,
    required this.visitDays,
  });

  final String segment;
  final String classSum;
  final String classFreq;
  final double amount;
  final int visitDays;

  factory SegmentWindowCard.fromJson(Map<String, dynamic> json) {
    return SegmentWindowCard(
      segment: '${json['segment'] ?? ''}',
      classSum: '${json['class_sum'] ?? ''}',
      classFreq: '${json['class_freq'] ?? ''}',
      amount: jsonNum(json['amount']),
      visitDays: jsonInt(json['visit_days']),
    );
  }
}

class LoyaltySegmentCard {
  const LoyaltySegmentCard({
    required this.windows,
    required this.isRegular,
    this.regularOn,
    this.wholesaleFlag,
    this.months = const [],
  });

  final Map<String, SegmentWindowCard> windows;
  final bool isRegular;
  final String? regularOn;
  final String? wholesaleFlag;
  final List<({String month, double amount, int visits})> months;

  factory LoyaltySegmentCard.fromJson(Map<String, dynamic> json) {
    final rawWin = jsonMap(json['windows']);
    final windows = <String, SegmentWindowCard>{};
    for (final entry in rawWin.entries) {
      if (entry.value is Map) {
        windows[entry.key] = SegmentWindowCard.fromJson(
          Map<String, dynamic>.from(entry.value as Map),
        );
      }
    }
    return LoyaltySegmentCard(
      windows: windows,
      isRegular: json['is_regular'] == true,
      regularOn: _optStr(json['regular_on']),
      wholesaleFlag: _optStr(json['wholesale_flag']),
      months: [
        for (final m in _mapList(json['months']))
          (
            month: '${m['month'] ?? ''}',
            amount: jsonNum(m['amount']),
            visits: jsonInt(m['visit_days']),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- рассылки

class LoyaltyBroadcastRow {
  const LoyaltyBroadcastRow({
    required this.id,
    required this.createdAt,
    required this.recipients,
    this.author,
    this.textRu,
    this.textTj,
    this.delivered = const {},
  });

  final int id;
  final String createdAt;
  final String? author;
  final String? textRu;
  final String? textTj;
  final int recipients;
  final Map<String, int> delivered;

  factory LoyaltyBroadcastRow.fromJson(Map<String, dynamic> json) {
    final rawAuthor = json['author'];
    final author = rawAuthor is Map
        ? _optStr(rawAuthor['name'])
        : _optStr(rawAuthor);
    final rawDel = jsonMap(json['delivered']);
    return LoyaltyBroadcastRow(
      id: jsonInt(json['id']),
      createdAt: '${json['created_at'] ?? ''}',
      author: author,
      textRu: _optStr(json['text_ru']),
      textTj: _optStr(json['text_tj']),
      recipients: jsonInt(json['recipients']),
      delivered: {for (final e in rawDel.entries) e.key: jsonInt(e.value)},
    );
  }
}

// ---------------------------------------------------------------- 1С подключения, API и журнал обмена

class OnecConnection {
  const OnecConnection({
    required this.url,
    required this.login,
    required this.hasPassword,
    required this.source,
  });

  final String url;
  final String login;
  final bool hasPassword;
  final String source; // 'own' | 'global' | 'none'

  factory OnecConnection.fromJson(Map<String, dynamic> json) {
    return OnecConnection(
      url: '${json['url'] ?? ''}',
      login: '${json['login'] ?? ''}',
      hasPassword: json['has_password'] == true,
      source: '${json['source'] ?? 'none'}',
    );
  }
}

class OnecCheckResult {
  const OnecCheckResult({
    required this.ok,
    this.rows,
    this.missing = false,
    this.error,
  });

  final bool ok;
  final int? rows;
  final bool missing;
  final String? error;

  factory OnecCheckResult.fromJson(Map<String, dynamic> json) {
    return OnecCheckResult(
      ok: json['ok'] == true,
      rows: _optInt(json['rows']),
      missing: json['missing'] == true,
      error: _optStr(json['error']),
    );
  }
}

class OnecApiKey {
  const OnecApiKey({
    required this.id,
    required this.name,
    required this.prefix,
    required this.createdAt,
    this.createdBy,
    this.revokedAt,
    this.lastUsedAt,
    this.secretKey,
  });

  final int id;
  final String name;
  final String prefix;
  final String createdAt;
  final String? createdBy;
  final String? revokedAt;
  final String? lastUsedAt;
  final String? secretKey;

  bool get revoked => revokedAt != null;

  factory OnecApiKey.fromJson(Map<String, dynamic> json) {
    return OnecApiKey(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      prefix: '${json['prefix'] ?? ''}',
      createdAt: '${json['created_at'] ?? ''}',
      createdBy: _optStr(json['created_by']),
      revokedAt: _optStr(json['revoked_at']),
      lastUsedAt: _optStr(json['last_used_at']),
      secretKey: _optStr(json['key']),
    );
  }
}

class OnecApiPoint {
  const OnecApiPoint({
    required this.id,
    required this.organization,
    required this.shop,
    required this.createdAt,
    this.terminalId,
    this.terminalName,
    this.format,
    this.terminalActive,
    this.lastSeenAt,
  });

  final int id;
  final String organization;
  final String shop;
  final int? terminalId;
  final String? terminalName;
  final String? format;
  final bool? terminalActive;
  final String? lastSeenAt;
  final String createdAt;

  factory OnecApiPoint.fromJson(Map<String, dynamic> json) {
    return OnecApiPoint(
      id: jsonInt(json['id']),
      organization: '${json['organization'] ?? ''}',
      shop: '${json['shop'] ?? ''}',
      terminalId: _optInt(json['terminal_id']),
      terminalName: _optStr(json['terminal_name']),
      format: _optStr(json['format']),
      terminalActive: json['terminal_active'] is bool
          ? json['terminal_active'] as bool
          : null,
      lastSeenAt: _optStr(json['last_seen_at']),
      createdAt: '${json['created_at'] ?? ''}',
    );
  }
}

class OnecApiState {
  const OnecApiState({
    required this.keys,
    required this.points,
    required this.basePath,
  });

  final List<OnecApiKey> keys;
  final List<OnecApiPoint> points;
  final String basePath;

  factory OnecApiState.fromJson(Map<String, dynamic> json) {
    return OnecApiState(
      keys: [for (final m in _mapList(json['keys'])) OnecApiKey.fromJson(m)],
      points: [
        for (final m in _mapList(json['points'])) OnecApiPoint.fromJson(m),
      ],
      basePath: '${json['base_path'] ?? '/api/ext/1c/v1'}',
    );
  }
}

class OnecLogEntry {
  const OnecLogEntry({
    required this.id,
    required this.at,
    required this.method,
    required this.status,
    required this.ok,
    required this.durationMs,
    this.errorCode,
    this.errorMessage,
    this.number,
    this.externalId,
    this.organization,
    this.shop,
    this.amount,
    this.customer,
    this.operationId,
    this.client,
  });

  final int id;
  final String at;
  final String method;
  final int status;
  final bool ok;
  final String? errorCode;
  final String? errorMessage;
  final int durationMs;
  final String? number;
  final String? externalId;
  final String? organization;
  final String? shop;
  final double? amount;
  final String? customer;
  final String? operationId;

  /// Кто прислал запрос (`X-Payk-Client`): например `iiko/1.0.0` у плагина iiko.
  final String? client;

  /// Короткое имя клиента для списка (`iiko/1.0.0` → `iiko`).
  String? get clientShort {
    final raw = client;
    if (raw == null || raw.isEmpty) return null;
    final name = raw.split('/').first.trim();
    if (name.isEmpty) return raw;
    return name.length > 16 ? '${name.substring(0, 15)}…' : name;
  }

  factory OnecLogEntry.fromJson(Map<String, dynamic> json) {
    return OnecLogEntry(
      id: jsonInt(json['id']),
      at: '${json['at'] ?? ''}',
      method: '${json['method'] ?? 'other'}',
      status: jsonInt(json['status']),
      ok: json['ok'] == true,
      errorCode: _optStr(json['error_code']),
      errorMessage: _optStr(json['error_message']),
      durationMs: jsonInt(json['duration_ms']),
      number: _optStr(json['number']),
      externalId: _optStr(json['external_id']),
      organization: _optStr(json['organization']),
      shop: _optStr(json['shop']),
      amount: _optNum(json['amount']),
      customer: _optStr(json['customer']),
      operationId: _optStr(json['operation_id']),
      client: _optStr(json['client']),
    );
  }
}

class OnecLogEntryFull {
  const OnecLogEntryFull({
    required this.entry,
    required this.request,
    required this.response,
  });

  final OnecLogEntry entry;
  final dynamic request;
  final dynamic response;

  factory OnecLogEntryFull.fromJson(Map<String, dynamic> json) {
    return OnecLogEntryFull(
      entry: OnecLogEntry.fromJson(json),
      request: json['request'],
      response: json['response'],
    );
  }
}

class OnecLogPage {
  const OnecLogPage({
    required this.items,
    required this.more,
    required this.keepDays,
  });

  final List<OnecLogEntry> items;
  final bool more;
  final int keepDays;

  factory OnecLogPage.fromJson(Map<String, dynamic> json) {
    return OnecLogPage(
      items: [
        for (final m in _mapList(json['items'])) OnecLogEntry.fromJson(m),
      ],
      more: json['more'] == true,
      keepDays: jsonInt(json['keep_days']),
    );
  }
}

// ---------------------------------------------------------------- отчёты и финансы

class LoyaltyFinanceSummary {
  const LoyaltyFinanceSummary({
    required this.month,
    required this.cost,
    required this.threshold,
    required this.burned,
    required this.balance,
    required this.onHold,
    required this.debt,
    required this.debtors,
    this.pct,
    this.prevMonth,
    this.prevCost,
    this.prevPct,
  });

  final String month;
  final double cost;
  final double? pct;
  final double threshold;
  final double burned;
  final double balance;
  final double onHold;
  final double debt;
  final int debtors;
  final String? prevMonth;
  final double? prevCost;
  final double? prevPct;

  factory LoyaltyFinanceSummary.fromJson(Map<String, dynamic> json) {
    final prev = jsonMap(json['previous']);
    final liab = jsonMap(json['liability']);
    return LoyaltyFinanceSummary(
      month: '${json['month'] ?? ''}',
      cost: jsonNum(json['cost']),
      pct: _optNum(json['pct']),
      threshold: jsonNum(json['threshold']),
      burned: jsonNum(json['burned']),
      balance: jsonNum(liab['balance']),
      onHold: jsonNum(liab['on_hold']),
      debt: jsonNum(liab['debt']),
      debtors: jsonInt(liab['debtors']),
      prevMonth: _optStr(prev['month']),
      prevCost: _optNum(prev['cost']),
      prevPct: _optNum(prev['pct']),
    );
  }
}

class LoyaltyGiftsReport {
  const LoyaltyGiftsReport({
    required this.couponsIssued,
    required this.couponsUsed,
    required this.couponsExpired,
    required this.couponsUsedAmount,
    required this.dobCount,
    required this.dobAmount,
    required this.welcomeCount,
    required this.welcomeAmount,
    this.avgWithCoupon,
    this.avgWithoutCoupon,
    this.birthdayMembers = 0,
    this.birthdayReturned = 0,
    this.birthdayShare,
  });

  final int couponsIssued;
  final int couponsUsed;
  final int couponsExpired;
  final double couponsUsedAmount;
  final int dobCount;
  final double dobAmount;
  final int welcomeCount;
  final double welcomeAmount;
  final double? avgWithCoupon;
  final double? avgWithoutCoupon;
  final int birthdayMembers;
  final int birthdayReturned;
  final double? birthdayShare;

  factory LoyaltyGiftsReport.fromJson(Map<String, dynamic> json) {
    final c = jsonMap(json['coupons']);
    final dob = jsonMap(json['dob_bonus']);
    final w = jsonMap(json['welcome_bonus']);
    final bd = jsonMap(json['birthday']);
    return LoyaltyGiftsReport(
      couponsIssued: jsonInt(c['issued']),
      couponsUsed: jsonInt(c['used']),
      couponsExpired: jsonInt(c['expired']),
      couponsUsedAmount: jsonNum(c['used_amount']),
      dobCount: jsonInt(dob['count']),
      dobAmount: jsonNum(dob['amount']),
      welcomeCount: jsonInt(w['count']),
      welcomeAmount: jsonNum(w['amount']),
      avgWithCoupon: _optNum(json['avg_bill_with_coupon']),
      avgWithoutCoupon: _optNum(json['avg_bill_without_coupon']),
      birthdayMembers: jsonInt(bd['members']),
      birthdayReturned: jsonInt(bd['returned']),
      birthdayShare: _optNum(bd['share']),
    );
  }
}

class ProductsRow {
  const ProductsRow({
    required this.key,
    required this.name,
    required this.amount,
    required this.qty,
    required this.bills,
    required this.clients,
    required this.abcClass,
    required this.share,
    this.group,
    this.clientsAShare,
  });

  final String key;
  final String name;
  final String? group;
  final double amount;
  final double qty;
  final int bills;
  final int clients;
  final String abcClass;
  final double share;
  final double? clientsAShare;

  factory ProductsRow.fromJson(Map<String, dynamic> json) {
    return ProductsRow(
      key: '${json['key'] ?? ''}',
      name: '${json['name'] ?? ''}',
      group: _optStr(json['group']),
      amount: jsonNum(json['amount']),
      qty: jsonNum(json['qty']),
      bills: jsonInt(json['bills']),
      clients: jsonInt(json['clients']),
      abcClass: '${json['class'] ?? 'C'}',
      share: jsonNum(json['share']),
      clientsAShare: _optNum(json['clients_a_share']),
    );
  }
}

class ProductsReport {
  const ProductsReport({
    required this.totalAmount,
    required this.totalItems,
    required this.rows,
  });

  final double totalAmount;
  final int totalItems;
  final List<ProductsRow> rows;

  factory ProductsReport.fromJson(Map<String, dynamic> json) {
    final totals = jsonMap(json['totals']);
    return ProductsReport(
      totalAmount: jsonNum(totals['amount']),
      totalItems: jsonInt(totals['items']),
      rows: [for (final m in _mapList(json['rows'])) ProductsRow.fromJson(m)],
    );
  }
}

class PairRow {
  const PairRow({
    required this.aName,
    required this.bName,
    required this.bills,
    required this.support,
    required this.confAb,
    required this.confBa,
  });

  final String aName;
  final String bName;
  final int bills;
  final double support;
  final double confAb;
  final double confBa;

  factory PairRow.fromJson(Map<String, dynamic> json) {
    final a = jsonMap(json['a']);
    final b = jsonMap(json['b']);
    return PairRow(
      aName: '${a['name'] ?? ''}',
      bName: '${b['name'] ?? ''}',
      bills: jsonInt(json['bills']),
      support: jsonNum(json['support']),
      confAb: jsonNum(json['conf_ab']),
      confBa: jsonNum(json['conf_ba']),
    );
  }
}

class ItemsQuality {
  const ItemsQuality({
    required this.bills,
    required this.ok,
    required this.none,
    required this.mismatch,
    required this.target,
    this.shareWithItems,
    this.shareMismatch,
  });

  final int bills;
  final int ok;
  final int none;
  final int mismatch;
  final double? shareWithItems;
  final double? shareMismatch;
  final double target;

  factory ItemsQuality.fromJson(Map<String, dynamic> json) {
    final target = jsonNum(json['target']);
    return ItemsQuality(
      bills: jsonInt(json['bills']),
      ok: jsonInt(json['ok']),
      none: jsonInt(json['none']),
      mismatch: jsonInt(json['mismatch']),
      shareWithItems: _optNum(json['share_with_items']),
      shareMismatch: _optNum(json['share_mismatch']),
      target: target <= 0 ? 0.98 : target,
    );
  }
}

class LoyaltyCostReport {
  const LoyaltyCostReport({
    required this.day,
    required this.threshold,
    required this.mtdCost,
    required this.mtdMargin,
    required this.mtdPct,
    required this.r30Cost,
    required this.r30Margin,
    required this.r30Pct,
    required this.alertsCount,
  });

  final String day;
  final double threshold;
  final double mtdCost;
  final double mtdMargin;
  final double? mtdPct;
  final double r30Cost;
  final double r30Margin;
  final double? r30Pct;
  final int alertsCount;

  factory LoyaltyCostReport.fromJson(Map<String, dynamic> json) {
    final mtd = jsonMap(json['mtd']);
    final r30 = jsonMap(json['r30']);
    final alerts = json['alerts'];
    return LoyaltyCostReport(
      day: '${json['day'] ?? ''}',
      threshold: jsonNum(json['threshold']),
      mtdCost: jsonNum(mtd['cost']),
      mtdMargin: jsonNum(mtd['margin']),
      mtdPct: _optNum(mtd['pct']),
      r30Cost: jsonNum(r30['cost']),
      r30Margin: jsonNum(r30['margin']),
      r30Pct: _optNum(r30['pct']),
      alertsCount: alerts is List ? alerts.length : 0,
    );
  }
}

class LoyaltyDebtsReport {
  const LoyaltyDebtsReport({
    required this.count,
    required this.total,
    required this.items,
  });

  final int count;
  final double total;
  final List<({int memberId, String name, String phone, double debt})> items;

  factory LoyaltyDebtsReport.fromJson(Map<String, dynamic> json) {
    return LoyaltyDebtsReport(
      count: jsonInt(json['count']),
      total: jsonNum(json['total']),
      items: [
        for (final m in _mapList(json['items']))
          (
            memberId: jsonInt(m['member_id']),
            name: '${m['name'] ?? ''}',
            phone: '${m['phone'] ?? ''}',
            debt: jsonNum(m['debt']),
          ),
      ],
    );
  }
}

class LoyaltySuspiciousReport {
  const LoyaltySuspiciousReport({required this.items});

  final List<
    ({
      String kind,
      String day,
      String name,
      String phone,
      double? amount,
      int? count,
    })
  >
  items;

  factory LoyaltySuspiciousReport.fromJson(Map<String, dynamic> json) {
    return LoyaltySuspiciousReport(
      items: [
        for (final m in _mapList(json['items']))
          (
            kind: '${m['kind'] ?? ''}',
            day: '${m['day'] ?? ''}',
            name: '${m['name'] ?? ''}',
            phone: '${m['phone'] ?? ''}',
            amount: _optNum(m['amount']),
            count: _optInt(m['count']),
          ),
      ],
    );
  }
}

class LoyaltyOnecChecksReport {
  const LoyaltyOnecChecksReport({
    required this.day,
    required this.onecChecks,
    required this.onecReturns,
    required this.matched,
    required this.amountMismatch,
    required this.missingInOnec,
    this.syncOk,
    this.syncError,
  });

  final String day;
  final int onecChecks;
  final int onecReturns;
  final int matched;
  final int amountMismatch;
  final int missingInOnec;
  final bool? syncOk;
  final String? syncError;

  factory LoyaltyOnecChecksReport.fromJson(Map<String, dynamic> json) {
    final counts = jsonMap(json['counts']);
    final sync = json['sync'] is Map ? jsonMap(json['sync']) : null;
    return LoyaltyOnecChecksReport(
      day: '${json['day'] ?? ''}',
      onecChecks: jsonInt(json['onec_checks']),
      onecReturns: jsonInt(json['onec_returns']),
      matched: jsonInt(counts['matched']),
      amountMismatch: jsonInt(counts['amount_mismatch']),
      missingInOnec: jsonInt(counts['missing_in_onec']),
      syncOk: sync == null ? null : sync['ok'] == true,
      syncError: sync == null ? null : _optStr(sync['error']),
    );
  }
}

class PosRegisterLite {
  const PosRegisterLite({
    required this.id,
    required this.name,
    this.isActive = true,
  });

  final int id;
  final String name;
  final bool isActive;

  factory PosRegisterLite.fromJson(Map<String, dynamic> json) {
    return PosRegisterLite(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      isActive: json['is_active'] != false,
    );
  }
}

// ---------------------------------------------------------------- шаблоны сообщений

class LoyaltyTemplateLocale {
  const LoyaltyTemplateLocale({
    required this.body,
    required this.isDefault,
    required this.preview,
    this.version,
    this.updatedAt,
    this.author,
    this.note,
  });

  final String body;
  final int? version;
  final bool isDefault;
  final String? updatedAt;
  final String? author;
  final String? note;
  final String preview;

  factory LoyaltyTemplateLocale.fromJson(Map<String, dynamic> json) {
    return LoyaltyTemplateLocale(
      body: '${json['body'] ?? ''}',
      version: _optInt(json['version']),
      isDefault: json['is_default'] != false,
      updatedAt: _optStr(json['updated_at']),
      author: _optStr(json['author']),
      note: _optStr(json['note']),
      preview: '${json['preview'] ?? ''}',
    );
  }
}

class LoyaltyTemplate {
  const LoyaltyTemplate({
    required this.kind,
    required this.vars,
    required this.defaultTj,
    required this.defaultRu,
    required this.tj,
    required this.ru,
  });

  final String kind;
  final List<String> vars;
  final String defaultTj;
  final String defaultRu;
  final LoyaltyTemplateLocale tj;
  final LoyaltyTemplateLocale ru;

  LoyaltyTemplateLocale ofLocale(String locale) => locale == 'ru' ? ru : tj;
  String defaultOf(String locale) => locale == 'ru' ? defaultRu : defaultTj;

  factory LoyaltyTemplate.fromJson(Map<String, dynamic> json) {
    final rawVars = json['vars'];
    final defs = jsonMap(json['defaults']);
    return LoyaltyTemplate(
      kind: '${json['kind'] ?? ''}',
      vars: rawVars is List ? [for (final v in rawVars) '$v'] : const [],
      defaultTj: '${defs['tj'] ?? ''}',
      defaultRu: '${defs['ru'] ?? ''}',
      tj: LoyaltyTemplateLocale.fromJson(jsonMap(json['tj'])),
      ru: LoyaltyTemplateLocale.fromJson(jsonMap(json['ru'])),
    );
  }
}

class LoyaltyTemplateVersion {
  const LoyaltyTemplateVersion({
    required this.version,
    required this.body,
    this.note,
    this.author,
    this.createdAt,
  });

  final int version;
  final String body;
  final String? note;
  final String? author;
  final String? createdAt;

  factory LoyaltyTemplateVersion.fromJson(Map<String, dynamic> json) {
    return LoyaltyTemplateVersion(
      version: jsonInt(json['version']),
      body: '${json['body'] ?? ''}',
      note: _optStr(json['note']),
      author: _optStr(json['author']),
      createdAt: _optStr(json['created_at']),
    );
  }
}
