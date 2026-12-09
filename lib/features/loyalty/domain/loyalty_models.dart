import 'loyalty_care_models.dart';
import 'loyalty_extra_models.dart';
import 'loyalty_sizes.dart';

export 'loyalty_care_models.dart';
export 'loyalty_extra_models.dart';

/// Форматы касс программы: SM — супермаркет, CL — «Либос», RS — ресторан.
const kLoyaltyFormats = <String>['SM', 'CL', 'RS'];

/// Где пробивают чек кассы программы (0080): 1С, iiko или другая касса.
const kLoyaltyPosSystems = <String>['1c', 'iiko', 'other'];

String normalizePosSystem(dynamic value) {
  final s = '${value ?? ''}'.trim();
  return kLoyaltyPosSystems.contains(s) ? s : '1c';
}

int _level(dynamic value) {
  final level = jsonInt(value);
  if (level < 1) return 1;
  if (level > 5) return 5;
  return level;
}

double jsonNum(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse('${value ?? ''}'.replaceAll(',', '.')) ?? 0;
}

int jsonInt(dynamic value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

Map<String, dynamic> jsonMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

String? _pickSize(Map<String, dynamic> json, String key) {
  final nested = json['sizes'] is Map ? jsonMap(json['sizes']) : null;
  final val = nested != null && nested.containsKey(key)
      ? nested[key]
      : json[key];
  if (val == null) return null;
  final s = '$val'.trim();
  return s.isEmpty ? null : s;
}

class LoyaltyProgram {
  const LoyaltyProgram({
    required this.id,
    required this.title,
    required this.slug,
    required this.enabled,
  });

  final int id;
  final String title;
  final String slug;
  final bool enabled;

  factory LoyaltyProgram.fromJson(Map<String, dynamic> json) {
    return LoyaltyProgram(
      id: jsonInt(json['id']),
      title: '${json['title'] ?? ''}',
      slug: '${json['slug'] ?? ''}',
      enabled: json['enabled'] == true,
    );
  }
}

class LoyaltyTerminal {
  const LoyaltyTerminal({
    required this.id,
    required this.name,
    required this.formatCode,
    required this.isActive,
    required this.coinEnabled,
    this.onecRegister,
    this.posRegisterId,
    this.posSystem = '1c',
  });

  final int id;
  final String name;
  final String formatCode;
  final bool isActive;
  final bool coinEnabled;
  final String? onecRegister;
  final int? posRegisterId;
  final String posSystem;

  factory LoyaltyTerminal.fromJson(Map<String, dynamic> json) {
    return LoyaltyTerminal(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      formatCode: '${json['format_code'] ?? 'SM'}',
      isActive: json['is_active'] != false,
      coinEnabled: json['coin_enabled'] == true,
      onecRegister: json['onec_register']?.toString(),
      posRegisterId: json['pos_register_id'] == null
          ? null
          : jsonInt(json['pos_register_id']),
      posSystem: normalizePosSystem(json['pos_system']),
    );
  }
}

class LoyaltyProgramState {
  const LoyaltyProgramState({
    required this.program,
    required this.config,
    required this.terminals,
    required this.members,
    required this.appLink,
    this.configVersionId,
    this.defaults = const {},
    this.versions = const [],
    this.welcomeDoneAt,
    this.welcomePending = 0,
  });

  final LoyaltyProgram? program;
  final Map<String, dynamic> config;
  final int? configVersionId;
  final Map<String, dynamic> defaults;
  final List<LoyaltyConfigVersion> versions;
  final List<LoyaltyTerminal> terminals;
  final int members;
  final String? appLink;
  final String? welcomeDoneAt;
  final int welcomePending;

  int get codeDigits {
    final n = jsonInt(config['code_digits']);
    return n >= 4 ? n : kDefaultPaykCodeDigits;
  }

  factory LoyaltyProgramState.fromJson(Map<String, dynamic> json) {
    final rawTerminals = json['terminals'];
    final rawVersions = json['versions'];
    final welcome = json['welcome'] is Map ? jsonMap(json['welcome']) : null;
    return LoyaltyProgramState(
      program: json['program'] is Map
          ? LoyaltyProgram.fromJson(jsonMap(json['program']))
          : null,
      config: jsonMap(json['config']),
      configVersionId: json['config_version_id'] == null
          ? null
          : jsonInt(json['config_version_id']),
      defaults: jsonMap(json['defaults']),
      versions: rawVersions is List
          ? [
              for (final item in rawVersions)
                if (item is Map)
                  LoyaltyConfigVersion.fromJson(
                    Map<String, dynamic>.from(item),
                  ),
            ]
          : const [],
      terminals: rawTerminals is List
          ? [
              for (final item in rawTerminals)
                if (item is Map)
                  LoyaltyTerminal.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      members: jsonInt(json['members']),
      appLink: json['app_link']?.toString(),
      welcomeDoneAt: welcome?['done_at']?.toString(),
      welcomePending: welcome == null ? 0 : jsonInt(welcome['pending']),
    );
  }
}

class LoyaltyMember {
  const LoyaltyMember({
    required this.id,
    required this.firstName,
    required this.lastName,
    required this.phone,
    required this.status,
    required this.balance,
    required this.debt,
    required this.spendMonth,
    required this.isStaff,
    required this.segment,
    required this.isRegular,
    required this.wholesaleFlag,
    required this.messages,
    this.clientId,
    this.spendSm = 0,
    this.spendCl = 0,
    this.spendRs = 0,
    this.birthDate,
    this.country,
    this.shoeSize,
    this.pantsSize,
    this.topSize,
    this.sizesUpdatedAt,
  });

  final int id;
  final int? clientId;
  final String firstName;
  final String lastName;
  final String phone;
  final int status;
  final double balance;
  final double debt;
  final double spendMonth;
  final double spendSm;
  final double spendCl;
  final double spendRs;
  final bool isStaff;
  final String? segment;
  final bool isRegular;
  final String? wholesaleFlag;
  final bool messages;
  final String? birthDate;
  final String? country;
  final String? shoeSize;
  final String? pantsSize;
  final String? topSize;
  final String? sizesUpdatedAt;

  String get name => '$firstName $lastName'.trim();

  LoyaltyMember copyWithSizes({
    String? shoeSize,
    String? pantsSize,
    String? topSize,
    String? sizesUpdatedAt,
  }) {
    return LoyaltyMember(
      id: id,
      clientId: clientId,
      firstName: firstName,
      lastName: lastName,
      phone: phone,
      status: status,
      balance: balance,
      debt: debt,
      spendMonth: spendMonth,
      spendSm: spendSm,
      spendCl: spendCl,
      spendRs: spendRs,
      isStaff: isStaff,
      segment: segment,
      isRegular: isRegular,
      wholesaleFlag: wholesaleFlag,
      messages: messages,
      birthDate: birthDate,
      country: country,
      shoeSize: shoeSize,
      pantsSize: pantsSize,
      topSize: topSize,
      sizesUpdatedAt: sizesUpdatedAt ?? this.sizesUpdatedAt,
    );
  }

  factory LoyaltyMember.fromJson(Map<String, dynamic> json) {
    return LoyaltyMember(
      id: jsonInt(json['id']),
      clientId: json['client_id'] == null ? null : jsonInt(json['client_id']),
      firstName: '${json['first_name'] ?? ''}',
      lastName: '${json['last_name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      status: _level(json['status']),
      balance: jsonNum(json['balance']),
      debt: jsonNum(json['debt']),
      spendMonth: jsonNum(json['spend_month']),
      spendSm: jsonNum(json['spend_sm']),
      spendCl: jsonNum(json['spend_cl']),
      spendRs: jsonNum(json['spend_rs']),
      isStaff: json['is_staff'] == true,
      segment: json['segment']?.toString(),
      isRegular: json['is_regular'] == true,
      wholesaleFlag: json['wholesale_flag']?.toString(),
      messages: json['messages'] == true,
      birthDate: json['birth_date']?.toString(),
      country: json['country']?.toString(),
      shoeSize: _pickSize(json, 'shoe_size'),
      pantsSize: _pickSize(json, 'pants_size'),
      topSize: _pickSize(json, 'top_size'),
      sizesUpdatedAt: _pickSize(json, 'sizes_updated_at'),
    );
  }
}

class LoyaltyMembersPage {
  const LoyaltyMembersPage({
    required this.items,
    required this.total,
    required this.byStatus,
  });

  final List<LoyaltyMember> items;
  final int total;
  final Map<String, int> byStatus;

  factory LoyaltyMembersPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final counts = jsonMap(json['by_status']);
    return LoyaltyMembersPage(
      items: raw is List
          ? [
              for (final item in raw)
                if (item is Map)
                  LoyaltyMember.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      total: jsonInt(json['total']),
      byStatus: {
        for (final entry in counts.entries) entry.key: jsonInt(entry.value),
      },
    );
  }
}

class LoyaltyBillBrief {
  const LoyaltyBillBrief({
    required this.extId,
    required this.amount,
    required this.mode,
    required this.format,
    required this.state,
    required this.ts,
    required this.earn,
    required this.burn,
    this.id = 0,
    this.round = 0,
    this.coupon = 0,
    this.itemsStatus,
  });

  final int id;
  final String extId;
  final double amount;
  final String mode;
  final String format;
  final String state;
  final String ts;
  final double earn;
  final double burn;
  final double round;
  final double coupon;
  final String? itemsStatus;

  factory LoyaltyBillBrief.fromJson(Map<String, dynamic> json) {
    return LoyaltyBillBrief(
      id: jsonInt(json['id']),
      extId: '${json['ext_id'] ?? ''}',
      amount: jsonNum(json['amount']),
      mode: '${json['mode'] ?? 'earn'}',
      format: '${json['format'] ?? ''}',
      state: '${json['state'] ?? ''}',
      ts: '${json['ts'] ?? ''}',
      earn: jsonNum(json['earn']),
      burn: jsonNum(json['burn']),
      round: jsonNum(json['round']),
      coupon: jsonNum(json['coupon']),
      itemsStatus: json['items_status']?.toString(),
    );
  }
}

class LoyaltyMemberCard {
  const LoyaltyMemberCard({
    required this.member,
    required this.bills,
    this.email,
    this.google = false,
    this.googleEmail,
    this.birthYear,
    this.dobBonusAt,
    this.welcome,
    this.coupons = const [],
    this.referralCode = '',
    this.telegram = false,
    this.onHold = 0,
    this.rates = const {},
    this.months = const [],
    this.referrer,
    this.invitees = const [],
    this.referralTotal = 0,
    this.ledger = const [],
    this.messageLog = const [],
  });

  final LoyaltyMember member;
  final List<LoyaltyBillBrief> bills;
  final String? email;
  final bool google;
  final String? googleEmail;
  final int? birthYear;
  final String? dobBonusAt;
  final LoyaltyWelcomeGift? welcome;
  final List<LoyaltyMemberCoupon> coupons;
  final String referralCode;
  final bool telegram;
  final double onHold;
  final Map<String, ({double earn, double burnCap})> rates;
  final List<LoyaltyMemberMonth> months;
  final LoyaltyReferrer? referrer;
  final List<LoyaltyInvitee> invitees;
  final double referralTotal;
  final List<LoyaltyLedgerEntry> ledger;
  final List<LoyaltyMessageRow> messageLog;

  factory LoyaltyMemberCard.fromJson(Map<String, dynamic> json) {
    final rawBills = json['bills'];
    final rawCoupons = json['coupons'];
    final rawInvitees = json['invitees'];
    final rawLedger = json['ledger'];
    final rawMsg = json['message_log'];
    final rawMonths = json['months'];
    final card = jsonMap(json['card']);
    final rawRates = jsonMap(card['rates']);
    final rates = <String, ({double earn, double burnCap})>{};
    for (final entry in rawRates.entries) {
      if (entry.value is Map) {
        final m = Map<String, dynamic>.from(entry.value as Map);
        rates[entry.key] = (
          earn: jsonNum(m['earn']),
          burnCap: jsonNum(m['burn_cap']),
        );
      }
    }
    final rawGoogleEmail = json['google_email']?.toString().trim();
    return LoyaltyMemberCard(
      member: LoyaltyMember.fromJson(json),
      email: json['email']?.toString(),
      google: json['google'] == true,
      googleEmail: (rawGoogleEmail == null || rawGoogleEmail.isEmpty)
          ? null
          : rawGoogleEmail,
      birthYear: json['birth_year'] == null
          ? null
          : jsonInt(json['birth_year']),
      dobBonusAt: json['dob_bonus_at']?.toString(),
      welcome: json['welcome'] is Map
          ? LoyaltyWelcomeGift.fromJson(jsonMap(json['welcome']))
          : null,
      coupons: rawCoupons is List
          ? [
              for (final item in rawCoupons)
                if (item is Map)
                  LoyaltyMemberCoupon.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      referralCode: '${json['referral_code'] ?? ''}',
      telegram: json['telegram'] == true,
      onHold: jsonNum(card['on_hold']),
      rates: rates,
      months: rawMonths is List
          ? [
              for (final item in rawMonths)
                if (item is Map)
                  LoyaltyMemberMonth.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      referrer: json['referrer'] is Map
          ? LoyaltyReferrer.fromJson(jsonMap(json['referrer']))
          : null,
      invitees: rawInvitees is List
          ? [
              for (final item in rawInvitees)
                if (item is Map)
                  LoyaltyInvitee.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      referralTotal: jsonNum(json['referral_total']),
      ledger: rawLedger is List
          ? [
              for (final item in rawLedger)
                if (item is Map)
                  LoyaltyLedgerEntry.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      messageLog: rawMsg is List
          ? [
              for (final item in rawMsg)
                if (item is Map)
                  LoyaltyMessageRow.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      bills: rawBills is List
          ? [
              for (final item in rawBills)
                if (item is Map)
                  LoyaltyBillBrief.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

class LoyaltyCoupon {
  const LoyaltyCoupon({
    required this.applied,
    required this.amount,
    required this.offer,
    required this.usable,
    this.minBill = 0,
  });

  final bool applied;
  final double amount;
  final double offer;
  final bool usable;
  final double minBill;

  factory LoyaltyCoupon.fromJson(Map<String, dynamic>? json) {
    if (json == null) {
      return const LoyaltyCoupon(
        applied: false,
        amount: 0,
        offer: 0,
        usable: false,
      );
    }
    return LoyaltyCoupon(
      applied: json['applied'] == true,
      amount: jsonNum(json['amount']),
      offer: jsonNum(json['offer']),
      usable: json['usable'] == true,
      minBill: jsonNum(json['min_bill']),
    );
  }
}

class LoyaltyPreview {
  const LoyaltyPreview({
    required this.id,
    required this.state,
    required this.format,
    required this.amount,
    required this.mode,
    required this.earn,
    required this.burn,
    required this.cashToPay,
    required this.payk,
    required this.coin,
    required this.clientConfirmed,
    required this.coupon,
    required this.coinSuggested,
    required this.expiresAt,
    required this.why,
    this.billExtId,
    this.amountBeforeCoupon,
    this.toPay,
    this.roundBurn,
    this.roundCash,
    this.roundSuggested = false,
    this.coin10Available = false,
    this.source,
    this.identifiedUntil,
    this.serverNow,
    this.gift,
    this.personalGift,
  });

  final int id;
  final String state;
  final String format;
  final String? billExtId;
  final double? amount;
  final double? amountBeforeCoupon;
  final String? mode;
  final double earn;
  final double burn;
  final double cashToPay;
  final double? toPay;
  final double payk;
  final double coin;
  final bool clientConfirmed;
  final LoyaltyCoupon coupon;
  final bool coinSuggested;
  final bool coin10Available;
  final double? roundBurn;
  final double? roundCash;
  final bool roundSuggested;
  final String? source;
  final String? expiresAt;
  final String? identifiedUntil;
  final String? serverNow;
  final String? why;

  /// Сертификат ко дню рождения на этой кассе (null — подарка нет).
  final PosGift? gift;

  /// Личный подарок: расчёт опознан кодом подарка (иначе null).
  final PosPersonalGift? personalGift;

  bool get priced => state == 'pending' && amount != null;
  bool get isOpen => state == 'draft' || state == 'pending';
  bool get canSuggestRound =>
      roundBurn != null &&
      roundCash != null &&
      source != 'sms' &&
      source != 'late';

  factory LoyaltyPreview.fromJson(Map<String, dynamic> json) {
    final burn = jsonNum(json['v'] ?? json['burn_amount']);
    final coin = jsonNum(json['r']);
    final payk = json['b'] != null ? jsonNum(json['b']) : burn + coin;
    return LoyaltyPreview(
      id: jsonInt(json['id']),
      state: '${json['state'] ?? 'draft'}',
      format: '${json['format'] ?? ''}',
      billExtId: json['bill_ext_id']?.toString(),
      amount: json['amount'] == null ? null : jsonNum(json['amount']),
      amountBeforeCoupon: json['amount_before_coupon'] == null
          ? null
          : jsonNum(json['amount_before_coupon']),
      mode: json['mode']?.toString(),
      earn: jsonNum(json['x']),
      burn: burn,
      cashToPay: jsonNum(json['cash_to_pay'] ?? json['to_pay']),
      toPay: json['to_pay'] == null ? null : jsonNum(json['to_pay']),
      payk: payk,
      coin: coin,
      clientConfirmed: json['client_confirmed'] == true,
      coupon: LoyaltyCoupon.fromJson(
        json['coupon'] is Map ? jsonMap(json['coupon']) : null,
      ),
      coinSuggested: json['coin_suggested'] == true,
      coin10Available: json['coin10_available'] == true,
      roundBurn: json['round_burn'] == null
          ? null
          : jsonNum(json['round_burn']),
      roundCash: json['round_cash'] == null
          ? null
          : jsonNum(json['round_cash']),
      roundSuggested: json['round_suggested'] == true,
      source: json['source']?.toString(),
      expiresAt: json['expires_at']?.toString(),
      identifiedUntil: json['identified_until']?.toString(),
      serverNow: json['server_now']?.toString(),
      why: json['why']?.toString(),
      gift: PosGift.fromJson(json['gift']),
      personalGift: PosPersonalGift.fromJson(json['personal_gift']),
    );
  }
}

class LoyaltyPosState {
  const LoyaltyPosState({required this.preview, required this.member});

  final LoyaltyPreview preview;
  final LoyaltyMember member;

  factory LoyaltyPosState.fromJson(Map<String, dynamic> json) {
    return LoyaltyPosState(
      preview: LoyaltyPreview.fromJson(jsonMap(json['preview'])),
      member: LoyaltyMember.fromJson(jsonMap(json['member'])),
    );
  }
}

class LoyaltyBillRow {
  const LoyaltyBillRow({
    required this.extId,
    required this.member,
    required this.phone,
    required this.amount,
    required this.mode,
    required this.state,
    required this.ts,
    required this.format,
  });

  final String extId;
  final String member;
  final String phone;
  final double amount;
  final String mode;
  final String state;
  final String ts;
  final String format;

  factory LoyaltyBillRow.fromJson(Map<String, dynamic> json) {
    return LoyaltyBillRow(
      extId: '${json['ext_id'] ?? ''}',
      member: '${json['member'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      amount: jsonNum(json['amount']),
      mode: '${json['mode'] ?? ''}',
      state: '${json['state'] ?? ''}',
      ts: '${json['ts'] ?? ''}',
      format: '${json['format'] ?? ''}',
    );
  }
}

class LoyaltyBirthday {
  const LoyaltyBirthday({
    required this.memberId,
    required this.name,
    required this.phone,
    required this.dayMonth,
    required this.daysUntil,
    required this.status,
    required this.segment,
    required this.couponState,
    required this.couponAmount,
    this.favGroups = const [],
  });

  final int memberId;
  final String name;
  final String phone;
  final String dayMonth;
  final int daysUntil;
  final int status;
  final String? segment;
  final String couponState;
  final double couponAmount;
  final List<String> favGroups;

  factory LoyaltyBirthday.fromJson(Map<String, dynamic> json) {
    final coupon = jsonMap(json['coupon']);
    final favs = json['fav_groups'];
    return LoyaltyBirthday(
      memberId: jsonInt(json['member_id']),
      name: '${json['name'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      dayMonth: '${json['day_month'] ?? json['birthday'] ?? ''}',
      daysUntil: jsonInt(json['days_until']),
      status: _level(json['status']),
      segment: json['segment']?.toString(),
      couponState: '${coupon['state'] ?? 'none'}',
      couponAmount: jsonNum(coupon['amount']),
      favGroups: favs is List ? [for (final f in favs) '$f'] : const [],
    );
  }
}

class LoyaltyMessageRow {
  const LoyaltyMessageRow({
    required this.id,
    required this.kind,
    required this.state,
    required this.channel,
    required this.text,
    required this.memberName,
    required this.createdAt,
  });

  final int id;
  final String kind;
  final String state;
  final String channel;
  final String text;
  final String memberName;
  final String createdAt;

  factory LoyaltyMessageRow.fromJson(Map<String, dynamic> json) {
    final member = jsonMap(json['member']);
    return LoyaltyMessageRow(
      id: jsonInt(json['id']),
      kind: '${json['kind'] ?? ''}',
      state: '${json['state'] ?? ''}',
      channel: '${json['channel'] ?? ''}',
      text: '${json['text'] ?? ''}',
      memberName: '${member['name'] ?? ''}',
      createdAt: '${json['created_at'] ?? ''}',
    );
  }
}

class LoyaltyMessageSummary {
  const LoyaltyMessageSummary({
    required this.fcm,
    required this.telegram,
    required this.sms,
    required this.app,
    required this.failed,
    required this.smsUsed,
    required this.smsLimit,
    required this.subscribed,
    this.pending = 0,
    this.lastRuns = const {},
  });

  final int fcm;
  final int telegram;
  final int sms;
  final int app;
  final int failed;
  final int pending;
  final int smsUsed;
  final int smsLimit;
  final int subscribed;
  final Map<String, String> lastRuns;

  factory LoyaltyMessageSummary.fromJson(Map<String, dynamic> json) {
    final counts = jsonMap(json['counts']);
    final runs = jsonMap(json['last_runs']);
    return LoyaltyMessageSummary(
      fcm: jsonInt(counts['fcm']),
      telegram: jsonInt(counts['telegram']),
      sms: jsonInt(counts['sms']),
      app: jsonInt(counts['app']),
      failed: jsonInt(counts['failed']),
      pending: jsonInt(counts['pending']),
      smsUsed: jsonInt(json['sms_used']),
      smsLimit: jsonInt(json['sms_limit']),
      subscribed: jsonInt(json['subscribed']),
      lastRuns: {
        for (final e in runs.entries)
          if (e.value != null) e.key: '${e.value}',
      },
    );
  }
}

class LoyaltyDashboard {
  const LoyaltyDashboard({
    required this.membersTotal,
    required this.membersNew,
    required this.billsCount,
    required this.billsAmount,
    required this.billsAverage,
    required this.accrued,
    required this.burned,
    required this.balance,
    required this.debt,
    required this.byStatus,
    required this.segments,
    required this.couponUsed,
    required this.dobBonus,
    this.welcomeBonusAmount = 0,
    this.welcomeBonusCount = 0,
    this.onHold = 0,
    this.costPct,
    this.costThreshold = 0,
  });

  final int membersTotal;
  final int membersNew;
  final int billsCount;
  final double billsAmount;
  final double billsAverage;
  final double accrued;
  final double burned;
  final double balance;
  final double onHold;
  final double debt;
  final Map<String, int> byStatus;

  /// Код сегмента → число клиентов за 30 дней.
  final Map<String, int> segments;
  final double couponUsed;
  final double dobBonus;
  final double welcomeBonusAmount;
  final int welcomeBonusCount;
  final double? costPct;
  final double costThreshold;

  factory LoyaltyDashboard.fromJson(Map<String, dynamic> json) {
    final members = jsonMap(json['members']);
    final bills = jsonMap(json['bills']);
    final cashback = jsonMap(json['cashback']);
    final liability = jsonMap(json['liability']);
    final gifts = jsonMap(json['gifts']);
    final coupons = jsonMap(gifts['coupons']);
    final dob = jsonMap(gifts['dob_bonus']);
    final welcome = jsonMap(gifts['welcome_bonus']);
    final cost = jsonMap(json['cost']);
    final segments = jsonMap(json['segments']);
    final window = jsonMap(segments['30']);
    final matrix = jsonMap(window['matrix']);
    final cells = <String, int>{};
    for (final entry in matrix.entries) {
      cells[entry.key] = jsonInt(jsonMap(entry.value)['members']);
    }
    final byStatus = <String, int>{};
    for (final entry in jsonMap(members['by_status']).entries) {
      byStatus[entry.key] = jsonInt(entry.value);
    }
    return LoyaltyDashboard(
      membersTotal: jsonInt(members['total']),
      membersNew: jsonInt(members['new']),
      billsCount: jsonInt(bills['count']),
      billsAmount: jsonNum(bills['amount']),
      billsAverage: jsonNum(bills['average']),
      accrued: jsonNum(cashback['accrued']),
      burned: jsonNum(cashback['burned']),
      balance: jsonNum(liability['balance']),
      onHold: jsonNum(liability['on_hold']),
      debt: jsonNum(liability['debt']),
      byStatus: byStatus,
      segments: cells,
      couponUsed: jsonNum(coupons['used_amount']),
      dobBonus: jsonNum(dob['amount']),
      welcomeBonusAmount: jsonNum(welcome['amount']),
      welcomeBonusCount: jsonInt(welcome['count']),
      costPct: cost['pct'] == null ? null : jsonNum(cost['pct']),
      costThreshold: jsonNum(cost['threshold']),
    );
  }
}

class IdentifiedSlice {
  const IdentifiedSlice({
    required this.name,
    required this.bills,
    required this.shareAmount,
    required this.shareCount,
  });

  final String name;
  final int bills;
  final double? shareAmount;
  final double? shareCount;

  factory IdentifiedSlice.fromJson(Map<String, dynamic> json, String name) {
    return IdentifiedSlice(
      name: name,
      bills: jsonInt(json['bills']),
      shareAmount: json['share_amount'] == null
          ? null
          : jsonNum(json['share_amount']),
      shareCount: json['share_count'] == null
          ? null
          : jsonNum(json['share_count']),
    );
  }
}

class BroadcastPreview {
  const BroadcastPreview({
    required this.recipients,
    required this.skipped,
    required this.smsLeft,
  });

  final int recipients;
  final int skipped;
  final int smsLeft;

  factory BroadcastPreview.fromJson(Map<String, dynamic> json) {
    return BroadcastPreview(
      recipients: jsonInt(json['recipients']),
      skipped: jsonInt(json['skipped_no_consent']),
      smsLeft: jsonInt(json['sms_left']),
    );
  }
}

class MemberQuery {
  const MemberQuery({
    this.q,
    this.status,
    this.segment,
    this.window = 30,
    this.regular,
    this.format,
    this.wholesale,
    this.purchase,
    this.noVisitDays,
    this.page = 1,
  });

  final String? q;
  final int? status;
  final String? segment;
  final int window;
  final bool? regular;
  final String? format;
  final String? wholesale;
  final PurchaseCond? purchase;
  final int? noVisitDays;
  final int page;

  Map<String, String> filters({bool withWindow = true}) {
    final out = <String, String>{};
    final text = q?.trim() ?? '';
    if (text.isNotEmpty) out['q'] = text;
    if (status != null) out['status_level'] = '$status';
    if (segment != null && segment!.isNotEmpty) out['segment'] = segment!;
    if (withWindow || segment != null || regular != null || format != null) {
      out['window'] = '$window';
    }
    if (regular != null) out['regular'] = regular! ? 'true' : 'false';
    if (format != null && format!.isNotEmpty) out['fmt'] = format!;
    if (wholesale != null && wholesale!.isNotEmpty) {
      out['wholesale'] = wholesale!;
    }
    if (purchase != null) {
      out['p_target'] = purchase!.target;
      out['p_ref'] = purchase!.ref;
      out['p_cond'] = purchase!.cond;
      out['p_window'] = '${purchase!.window}';
      if (purchase!.fmt != null && purchase!.fmt!.isNotEmpty) {
        out['p_fmt'] = purchase!.fmt!;
      }
      if (purchase!.notFmt != null && purchase!.notFmt!.isNotEmpty) {
        out['p_not_fmt'] = purchase!.notFmt!;
      }
    }
    if (noVisitDays != null && noVisitDays! > 0) {
      out['no_visit_days'] = '$noVisitDays';
    }
    return out;
  }

  /// Тело отбора для рассылки: плоские фильтры + вложенный `purchase` и `no_visit_days`.
  Map<String, dynamic> broadcastFilters() {
    final flat = <String, dynamic>{};
    for (final entry in filters(withWindow: false).entries) {
      if (entry.key.startsWith('p_') || entry.key == 'no_visit_days') continue;
      flat[entry.key] = entry.value;
    }
    if (purchase != null) flat['purchase'] = purchase!.toBody();
    if (noVisitDays != null && noVisitDays! > 0) {
      flat['no_visit_days'] = noVisitDays;
    }
    return flat;
  }
}
