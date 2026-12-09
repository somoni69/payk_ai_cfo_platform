import 'loyalty_models.dart';

// Модели разделов лояльности, перенесённых из веба: подарки на кассе, личные
// подарки, проверка документов, календарь именинников, сотрудники розыгрышей,
// выдачи промокодов, карточка клиента, прогноз рассылки и diff настроек.

String? _str(dynamic value) {
  if (value == null) return null;
  final s = '$value'.trim();
  return s.isEmpty ? null : s;
}

double? _num(dynamic value) => value == null ? null : jsonNum(value);

List<Map<String, dynamic>> _maps(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

List<String> _strings(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
  ];
}

/// Дата и сумма последней покупки (`{date, amount}`).
class DatedAmount {
  const DatedAmount({required this.date, required this.amount});

  final String date;
  final double amount;

  static DatedAmount? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    return DatedAmount(
      date: '${json['date'] ?? ''}',
      amount: jsonNum(json['amount']),
    );
  }
}

// ---------------------------------------------------------------- подарок ко ДР на кассе

/// Сертификат ко дню рождения в расчёте кассы (`preview.gift`).
class PosGift {
  const PosGift({
    required this.couponId,
    required this.here,
    required this.code,
    required this.applied,
    required this.usable,
    this.type,
    this.nameTj,
    this.nameRu,
    this.amount = 0,
    this.minBill = 0,
    this.photo,
    this.note,
  });

  final int couponId;
  final bool here;

  /// `amount` — подарок-сумма, `item` — товар (торт) по заказу iiko.
  final String? type;
  final String? nameTj;
  final String? nameRu;
  final double amount;
  final double minBill;
  final String? photo;
  final bool code;
  final bool applied;
  final bool usable;
  final String? note;

  bool get isItem => type == 'item';

  String name(String languageCode) =>
      (languageCode == 'tg' ? nameTj ?? nameRu : nameRu ?? nameTj) ?? '';

  static PosGift? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    return PosGift(
      couponId: jsonInt(json['coupon_id']),
      here: json['here'] == true,
      type: _str(json['type']),
      nameTj: _str(json['name_tj']),
      nameRu: _str(json['name_ru']),
      amount: jsonNum(json['amount']),
      minBill: jsonNum(json['min_bill']),
      photo: _str(json['photo']),
      code: json['code'] == true,
      applied: json['applied'] == true,
      usable: json['usable'] == true,
      note: _str(json['note']),
    );
  }
}

/// Ответ «Выдать торт»: подарок отмечен выданным, расчёт без подарка.
class GiftItemResult {
  const GiftItemResult({
    required this.giftId,
    required this.status,
    required this.hint,
    required this.preview,
  });

  final int giftId;
  final String status;
  final String hint;
  final LoyaltyPreview preview;

  factory GiftItemResult.fromJson(Map<String, dynamic> json) {
    final gift = jsonMap(json['gift']);
    return GiftItemResult(
      giftId: jsonInt(gift['id']),
      status: '${gift['status'] ?? ''}',
      hint: '${json['hint'] ?? ''}',
      preview: LoyaltyPreview.fromJson(jsonMap(json['preview'])),
    );
  }
}

// ---------------------------------------------------------------- личные подарки

const kPersonalGiftStatuses = <String>[
  'sent',
  'picked',
  'expired',
  'cancelled',
];

/// Личный подарок в расчёте кассы (`preview.personal_gift`).
class PosPersonalGift {
  const PosPersonalGift({
    required this.id,
    required this.name,
    required this.validTo,
    required this.state,
    required this.text,
    this.size,
    this.photo,
    this.note,
    this.sentByName,
  });

  final int id;
  final String name;
  final String? size;
  final String? photo;
  final String? note;
  final String validTo;
  final String? sentByName;

  /// ready | picked | cancelled | expired.
  final String state;

  /// Подпись кассиру от сервера.
  final String text;

  bool get ready => state == 'ready';

  PosPersonalGift copyWith({String? state, String? text}) => PosPersonalGift(
    id: id,
    name: name,
    size: size,
    photo: photo,
    note: note,
    validTo: validTo,
    sentByName: sentByName,
    state: state ?? this.state,
    text: text ?? this.text,
  );

  static PosPersonalGift? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    return PosPersonalGift(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      size: _str(json['size']),
      photo: _str(json['photo']),
      note: _str(json['note']),
      validTo: '${json['valid_to'] ?? ''}',
      sentByName: _str(json['sent_by_name']),
      state: '${json['state'] ?? 'ready'}',
      text: '${json['text'] ?? ''}',
    );
  }
}

class PersonalGiftView {
  const PersonalGiftView({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.memberPhone,
    required this.memberDeleted,
    required this.name,
    required this.validTo,
    required this.status,
    required this.sentAt,
    this.size,
    this.photo,
    this.note,
    this.productKey,
    this.sentByName,
    this.pickedAt,
    this.pickedByName,
    this.terminalName,
    this.cancelledAt,
    this.cancelledByName,
  });

  final int id;
  final int memberId;
  final String memberName;
  final String memberPhone;
  final bool memberDeleted;
  final String name;
  final String? size;
  final String? photo;
  final String? note;
  final String? productKey;
  final String validTo;
  final String status;
  final String sentAt;
  final String? sentByName;
  final String? pickedAt;
  final String? pickedByName;
  final String? terminalName;
  final String? cancelledAt;
  final String? cancelledByName;

  bool get canCancel => status == 'sent';

  factory PersonalGiftView.fromJson(Map<String, dynamic> json) {
    final member = jsonMap(json['member']);
    return PersonalGiftView(
      id: jsonInt(json['id']),
      memberId: jsonInt(member['id']),
      memberName: '${member['name'] ?? ''}',
      memberPhone: '${member['phone'] ?? ''}',
      memberDeleted: member['deleted'] == true,
      name: '${json['name'] ?? ''}',
      size: _str(json['size']),
      photo: _str(json['photo']),
      note: _str(json['note']),
      productKey: _str(json['product_key']),
      validTo: '${json['valid_to'] ?? ''}',
      status: kPersonalGiftStatuses.contains(json['status'])
          ? json['status'] as String
          : 'sent',
      sentAt: '${json['sent_at'] ?? ''}',
      sentByName: _str(json['sent_by_name']),
      pickedAt: _str(json['picked_at']),
      pickedByName: _str(json['picked_by_name']),
      terminalName: _str(json['terminal_name']),
      cancelledAt: _str(json['cancelled_at']),
      cancelledByName: _str(json['cancelled_by_name']),
    );
  }
}

class PersonalGiftInput {
  const PersonalGiftInput({
    required this.memberId,
    required this.name,
    this.productKey,
    this.size,
    this.photo,
    this.note,
    this.validTo,
  });

  final int memberId;
  final String name;
  final String? productKey;
  final String? size;
  final String? photo;
  final String? note;
  final String? validTo;

  Map<String, dynamic> toJson() {
    String? clean(String? v) {
      final t = v?.trim();
      return t == null || t.isEmpty ? null : t;
    }

    return {
      'member_id': memberId,
      'name': name.trim(),
      'product_key': clean(productKey),
      'size': clean(size),
      'photo': clean(photo),
      'note': clean(note),
      'valid_to': clean(validTo),
    };
  }
}

class PersonalGiftsReport {
  const PersonalGiftsReport({
    required this.from,
    required this.to,
    required this.items,
    required this.counts,
    required this.truncated,
  });

  final String from;
  final String to;
  final List<PersonalGiftView> items;
  final Map<String, int> counts;
  final bool truncated;

  factory PersonalGiftsReport.fromJson(Map<String, dynamic> json) {
    final counts = jsonMap(json['counts']);
    return PersonalGiftsReport(
      from: '${json['from'] ?? ''}',
      to: '${json['to'] ?? ''}',
      items: [
        for (final m in _maps(json['items'])) PersonalGiftView.fromJson(m),
      ],
      counts: {for (final s in kPersonalGiftStatuses) s: jsonInt(counts[s])},
      truncated: json['truncated'] == true,
    );
  }
}

class PersonalGiftPickResult {
  const PersonalGiftPickResult({required this.preview, required this.gift});

  final LoyaltyPreview preview;
  final PersonalGiftView gift;

  factory PersonalGiftPickResult.fromJson(Map<String, dynamic> json) =>
      PersonalGiftPickResult(
        preview: LoyaltyPreview.fromJson(jsonMap(json['preview'])),
        gift: PersonalGiftView.fromJson(jsonMap(json['personal_gift'])),
      );
}

// ---------------------------------------------------------------- проверка документов

const kDocCheckFilters = <String>['waiting', 'disputed', 'spot', 'all'];

class DocCheckCounts {
  const DocCheckCounts({
    this.waiting = 0,
    this.disputed = 0,
    this.spot = 0,
    this.open = 0,
  });

  final int waiting;
  final int disputed;
  final int spot;
  final int open;

  int of(String filter) => switch (filter) {
    'waiting' => waiting,
    'disputed' => disputed,
    'spot' => spot,
    _ => 0,
  };

  factory DocCheckCounts.fromJson(dynamic raw) {
    final json = jsonMap(raw);
    return DocCheckCounts(
      waiting: jsonInt(json['waiting']),
      disputed: jsonInt(json['disputed']),
      spot: jsonInt(json['spot']),
      open: jsonInt(json['open']),
    );
  }
}

class DocCheckAccess {
  const DocCheckAccess({
    required this.allowed,
    required this.isDirector,
    required this.counts,
  });

  final bool allowed;
  final bool isDirector;
  final DocCheckCounts counts;

  factory DocCheckAccess.fromJson(Map<String, dynamic> json) => DocCheckAccess(
    allowed: json['allowed'] == true,
    isDirector: json['is_director'] == true,
    counts: DocCheckCounts.fromJson(json['counts']),
  );
}

class DocCheckRow {
  const DocCheckRow({
    required this.id,
    required this.storeName,
    required this.status,
    required this.disputed,
    required this.decided,
    required this.memberId,
    required this.memberName,
    required this.attempt,
    required this.createdAt,
    this.slaDueAt,
    this.reason,
  });

  final int id;
  final String storeName;
  final String status;
  final bool disputed;
  final bool decided;
  final int memberId;
  final String memberName;
  final int attempt;
  final String createdAt;
  final String? slaDueAt;
  final String? reason;

  factory DocCheckRow.fromJson(Map<String, dynamic> json) {
    final member = jsonMap(json['member']);
    return DocCheckRow(
      id: jsonInt(json['id']),
      storeName: '${json['store_name'] ?? ''}',
      status: '${json['status'] ?? 'queued'}',
      disputed: json['disputed'] == true,
      decided: json['decided'] == true,
      memberId: jsonInt(member['id']),
      memberName: '${member['name'] ?? ''}',
      attempt: jsonInt(json['attempt']),
      createdAt: '${json['created_at'] ?? ''}',
      slaDueAt: _str(json['sla_due_at']),
      reason: _str(json['reason']),
    );
  }
}

class DocCheckList {
  const DocCheckList({required this.items, required this.counts});

  final List<DocCheckRow> items;
  final DocCheckCounts counts;

  factory DocCheckList.fromJson(Map<String, dynamic> json) => DocCheckList(
    items: [for (final m in _maps(json['items'])) DocCheckRow.fromJson(m)],
    counts: DocCheckCounts.fromJson(json['counts']),
  );
}

class DocCheckAi {
  const DocCheckAi({
    this.docType,
    this.birthDate,
    this.surname,
    this.givenNames,
    this.mrzOk,
    this.confidence,
    this.qualityIssues = const [],
    this.tampering,
    this.screenPhoto,
  });

  final String? docType;
  final String? birthDate;
  final String? surname;
  final String? givenNames;
  final bool? mrzOk;
  final double? confidence;
  final List<String> qualityIssues;
  final bool? tampering;
  final bool? screenPhoto;

  static DocCheckAi? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    bool? flag(dynamic v) => v is bool ? v : null;
    return DocCheckAi(
      docType: _str(json['doc_type']),
      birthDate: _str(json['birth_date']),
      surname: _str(json['surname']),
      givenNames: _str(json['given_names']),
      mrzOk: flag(json['mrz_ok']),
      confidence: _num(json['confidence']),
      qualityIssues: _strings(json['quality_issues']),
      tampering: flag(json['tampering']),
      screenPhoto: flag(json['screen_photo']),
    );
  }
}

class DocCheckAttempt {
  const DocCheckAttempt({
    required this.id,
    required this.status,
    required this.attempt,
    required this.createdAt,
  });

  final int id;
  final String status;
  final int attempt;
  final String createdAt;
}

class DocCheckView {
  const DocCheckView({
    required this.id,
    required this.status,
    required this.disputed,
    required this.attempt,
    required this.createdAt,
    required this.memberId,
    required this.profileDobVerified,
    required this.photo,
    required this.actions,
    this.reason,
    this.slaDueAt,
    this.decidedAt,
    this.decidedBy,
    this.ai,
    this.profileFirstName,
    this.profileLastName,
    this.profileBirthDate,
    this.nameMatch,
    this.dobFromDoc,
    this.attempts = const [],
  });

  final int id;
  final String status;
  final bool disputed;
  final String? reason;
  final int attempt;
  final String createdAt;
  final String? slaDueAt;
  final String? decidedAt;
  final String? decidedBy;
  final int memberId;
  final DocCheckAi? ai;
  final String? profileFirstName;
  final String? profileLastName;
  final String? profileBirthDate;
  final bool profileDobVerified;
  final String? nameMatch;
  final String? dobFromDoc;
  final List<DocCheckAttempt> attempts;
  final bool photo;
  final List<String> actions;

  String get profileName =>
      [profileLastName, profileFirstName].whereType<String>().join(' ');

  factory DocCheckView.fromJson(Map<String, dynamic> json) {
    final profile = jsonMap(json['profile']);
    return DocCheckView(
      id: jsonInt(json['id']),
      status: '${json['status'] ?? 'queued'}',
      disputed: json['disputed'] == true,
      reason: _str(json['reason']),
      attempt: jsonInt(json['attempt']),
      createdAt: '${json['created_at'] ?? ''}',
      slaDueAt: _str(json['sla_due_at']),
      decidedAt: _str(json['decided_at']),
      decidedBy: _str(json['decided_by']),
      memberId: jsonInt(json['member_id']),
      ai: DocCheckAi.fromJson(json['ai']),
      profileFirstName: _str(profile['first_name']),
      profileLastName: _str(profile['last_name']),
      profileBirthDate: _str(profile['birth_date']),
      profileDobVerified: profile['dob_verified'] == true,
      nameMatch: _str(json['name_match']),
      dobFromDoc: _str(json['dob_from_doc']),
      attempts: [
        for (final m in _maps(json['attempts']))
          DocCheckAttempt(
            id: jsonInt(m['id']),
            status: '${m['status'] ?? ''}',
            attempt: jsonInt(m['attempt']),
            createdAt: '${m['created_at'] ?? ''}',
          ),
      ],
      photo: json['photo'] == true,
      actions: _strings(json['actions']),
    );
  }
}

class DocChecker {
  const DocChecker({
    required this.userId,
    required this.name,
    required this.role,
    required this.checked,
  });

  final int userId;
  final String name;
  final String role;
  final bool checked;

  factory DocChecker.fromJson(Map<String, dynamic> json) => DocChecker(
    userId: jsonInt(json['user_id']),
    name: '${json['name'] ?? ''}',
    role: '${json['role'] ?? ''}',
    checked: json['checked'] == true,
  );
}

/// Фото документа не открыть: удалено через 30 дней, нет ключа или сбой.
enum DocPhotoError { purged, noKey, failed }

class DocPhotoException implements Exception {
  const DocPhotoException(this.kind);

  final DocPhotoError kind;

  static DocPhotoError fromStatus(int? status) => switch (status) {
    410 => DocPhotoError.purged,
    503 => DocPhotoError.noKey,
    _ => DocPhotoError.failed,
  };

  @override
  String toString() => 'DocPhotoException($kind)';
}

// ---------------------------------------------------------------- календарь именинников

class BirthdayCalendar {
  const BirthdayCalendar({
    required this.month,
    required this.total,
    required this.max,
    required this.days,
  });

  /// «2026-12».
  final String month;
  final int total;
  final int max;

  /// День месяца → число именинников (только дни с людьми).
  final Map<int, int> days;

  int countOn(int day) => days[day] ?? 0;

  factory BirthdayCalendar.fromJson(Map<String, dynamic> json) {
    final raw = jsonMap(json['days']);
    final days = <int, int>{};
    raw.forEach((key, value) {
      final day = int.tryParse(key);
      final count = jsonInt(value);
      if (day != null && day >= 1 && day <= 31 && count > 0) {
        days[day] = count;
      }
    });
    return BirthdayCalendar(
      month: '${json['month'] ?? ''}',
      total: jsonInt(json['total']),
      max: jsonInt(json['max']),
      days: days,
    );
  }
}

class BirthdayDayRow {
  const BirthdayDayRow({
    required this.memberId,
    required this.name,
    required this.status,
    required this.formats,
    required this.giftState,
    this.avatarUrl,
    this.age,
    this.segment,
    this.lastPurchase,
    this.giftAmount,
    this.giftValidTo,
    this.shoe,
    this.pants,
    this.top,
  });

  final int memberId;
  final String name;
  final String? avatarUrl;
  final int? age;
  final int status;
  final String? segment;
  final List<String> formats;
  final DatedAmount? lastPurchase;
  final String giftState;
  final double? giftAmount;
  final String? giftValidTo;
  final String? shoe;
  final String? pants;
  final String? top;

  factory BirthdayDayRow.fromJson(Map<String, dynamic> json) {
    final gift = jsonMap(json['gift']);
    final sizes = jsonMap(json['sizes']);
    final status = jsonInt(json['status']);
    return BirthdayDayRow(
      memberId: jsonInt(json['member_id']),
      name: '${json['name'] ?? ''}',
      avatarUrl: _str(json['avatar_url']),
      age: json['age'] == null ? null : jsonInt(json['age']),
      status: status.clamp(1, 5),
      segment: _str(json['segment']),
      formats: _strings(json['formats']),
      lastPurchase: DatedAmount.fromJson(json['last_purchase']),
      giftState: '${gift['state'] ?? 'none'}',
      giftAmount: _num(gift['amount']),
      giftValidTo: _str(gift['valid_to']),
      shoe: _str(sizes['shoe']),
      pants: _str(sizes['pants']),
      top: _str(sizes['top']),
    );
  }
}

class BirthdayDay {
  const BirthdayDay({
    required this.date,
    required this.count,
    required this.items,
  });

  final String date;
  final int count;
  final List<BirthdayDayRow> items;

  factory BirthdayDay.fromJson(Map<String, dynamic> json) => BirthdayDay(
    date: '${json['date'] ?? ''}',
    count: jsonInt(json['count']),
    items: [for (final m in _maps(json['items'])) BirthdayDayRow.fromJson(m)],
  );
}

// ---------------------------------------------------------------- розыгрыши: проверка, выдачи, сотрудники

class RaffleWinnerBill {
  const RaffleWinnerBill({
    required this.id,
    required this.extId,
    required this.format,
    required this.saleAt,
    required this.amount,
    required this.returned,
    required this.codes,
    this.ident,
  });

  final int id;
  final String extId;
  final String format;
  final String saleAt;
  final double amount;
  final double returned;
  final String? ident;
  final List<String> codes;

  factory RaffleWinnerBill.fromJson(Map<String, dynamic> json) =>
      RaffleWinnerBill(
        id: jsonInt(json['id']),
        extId: '${json['ext_id'] ?? ''}',
        format: '${json['format'] ?? ''}',
        saleAt: '${json['sale_at'] ?? ''}',
        amount: jsonNum(json['amount']),
        returned: jsonNum(json['returned']),
        ident: _str(json['ident']),
        codes: _strings(json['codes']),
      );
}

class RaffleIssueCode {
  const RaffleIssueCode({
    required this.code,
    required this.state,
    this.cancelReason,
  });

  final String code;
  final String state;
  final String? cancelReason;
}

class RaffleIssueRow {
  const RaffleIssueRow({
    required this.id,
    required this.format,
    required this.amount,
    required this.tickets,
    required this.via,
    required this.state,
    required this.attempts,
    required this.memberId,
    required this.name,
    required this.phone,
    required this.codes,
    this.billExtId,
    this.terminal,
    this.cashier,
    this.saleAt,
    this.ident,
    this.error,
  });

  final int id;
  final String? billExtId;
  final String format;
  final String? terminal;
  final String? cashier;
  final String? saleAt;
  final double amount;
  final int tickets;
  final String? ident;
  final String via;

  /// ok | retry.
  final String state;
  final String? error;
  final int attempts;
  final int memberId;
  final String name;
  final String phone;
  final List<RaffleIssueCode> codes;

  factory RaffleIssueRow.fromJson(Map<String, dynamic> json) => RaffleIssueRow(
    id: jsonInt(json['id']),
    billExtId: _str(json['bill_ext_id']),
    format: '${json['format'] ?? ''}',
    terminal: _str(json['terminal']),
    cashier: _str(json['cashier']),
    saleAt: _str(json['sale_at']),
    amount: jsonNum(json['amount']),
    tickets: jsonInt(json['tickets']),
    ident: _str(json['ident']),
    via: '${json['via'] ?? 'sale'}',
    state: json['state'] == 'retry' ? 'retry' : 'ok',
    error: _str(json['error']),
    attempts: jsonInt(json['attempts']),
    memberId: jsonInt(json['member_id']),
    name: '${json['name'] ?? ''}',
    phone: '${json['phone'] ?? ''}',
    codes: [
      for (final m in _maps(json['codes']))
        RaffleIssueCode(
          code: '${m['code'] ?? ''}',
          state: '${m['state'] ?? 'active'}',
          cancelReason: _str(m['cancel_reason']),
        ),
    ],
  );
}

class RaffleIssuesPage {
  const RaffleIssuesPage({required this.items, required this.more});

  final List<RaffleIssueRow> items;
  final bool more;

  factory RaffleIssuesPage.fromJson(Map<String, dynamic> json) =>
      RaffleIssuesPage(
        items: [
          for (final m in _maps(json['items'])) RaffleIssueRow.fromJson(m),
        ],
        more: json['more'] == true,
      );
}

class RaffleBackfillSample {
  const RaffleBackfillSample({
    required this.format,
    required this.amount,
    required this.saleAt,
    required this.name,
    required this.codes,
    this.billExtId,
  });

  final String? billExtId;
  final String format;
  final double amount;
  final String saleAt;
  final String name;
  final int codes;
}

class RaffleBackfill {
  const RaffleBackfill({
    required this.bills,
    required this.members,
    required this.codes,
    required this.since,
    required this.until,
    required this.applied,
    required this.sample,
  });

  final int bills;
  final int members;
  final int codes;
  final String since;
  final String until;
  final bool applied;
  final List<RaffleBackfillSample> sample;

  factory RaffleBackfill.fromJson(Map<String, dynamic> json) => RaffleBackfill(
    bills: jsonInt(json['bills']),
    members: jsonInt(json['members']),
    codes: jsonInt(json['codes']),
    since: '${json['since'] ?? ''}',
    until: '${json['until'] ?? ''}',
    applied: json['applied'] == true,
    sample: [
      for (final m in _maps(json['sample']))
        RaffleBackfillSample(
          billExtId: _str(m['bill_ext_id']),
          format: '${m['format'] ?? ''}',
          amount: jsonNum(m['amount']),
          saleAt: '${m['sale_at'] ?? ''}',
          name: '${m['name'] ?? ''}',
          codes: jsonInt(m['codes']),
        ),
    ],
  );
}

class RaffleStaffRow {
  const RaffleStaffRow({
    required this.memberId,
    required this.name,
    required this.phone,
    required this.isStaff,
    required this.staffRelative,
    this.employees = const [],
  });

  final int memberId;
  final String name;
  final String phone;
  final bool isStaff;
  final bool staffRelative;
  final List<String> employees;

  RaffleStaffRow copyWith({bool? isStaff, bool? staffRelative}) =>
      RaffleStaffRow(
        memberId: memberId,
        name: name,
        phone: phone,
        isStaff: isStaff ?? this.isStaff,
        staffRelative: staffRelative ?? this.staffRelative,
        employees: employees,
      );

  factory RaffleStaffRow.fromJson(Map<String, dynamic> json) => RaffleStaffRow(
    memberId: jsonInt(json['member_id']),
    name: '${json['name'] ?? ''}',
    phone: '${json['phone'] ?? ''}',
    isStaff: json['is_staff'] == true,
    staffRelative: json['staff_relative'] == true,
    employees: _strings(json['employees']),
  );
}

class RaffleStaffView {
  const RaffleStaffView({
    required this.marked,
    required this.candidates,
    required this.missingPhones,
  });

  final List<RaffleStaffRow> marked;
  final List<RaffleStaffRow> candidates;
  final int missingPhones;

  factory RaffleStaffView.fromJson(Map<String, dynamic> json) =>
      RaffleStaffView(
        marked: [
          for (final m in _maps(json['marked'])) RaffleStaffRow.fromJson(m),
        ],
        candidates: [
          for (final m in _maps(json['candidates'])) RaffleStaffRow.fromJson(m),
        ],
        missingPhones: jsonInt(json['missing_phones']),
      );
}

class RaffleStaffMarkResult {
  const RaffleStaffMarkResult({
    required this.memberId,
    required this.isStaff,
    required this.staffRelative,
    required this.added,
    required this.cancelled,
  });

  final int memberId;
  final bool isStaff;
  final bool staffRelative;
  final int added;
  final int cancelled;

  factory RaffleStaffMarkResult.fromJson(Map<String, dynamic> json) =>
      RaffleStaffMarkResult(
        memberId: jsonInt(json['member_id']),
        isStaff: json['is_staff'] == true,
        staffRelative: json['staff_relative'] == true,
        added: jsonInt(json['added']),
        cancelled: jsonInt(json['cancelled']),
      );
}

// ---------------------------------------------------------------- карточка клиента, прогноз, diff

/// Итоги покупок для вкладки «Карточка» (`/loyalty/members/:id/card`).
class MemberCardSummary {
  const MemberCardSummary({
    required this.sum,
    required this.bills,
    this.segment,
    this.avg,
    this.lastPurchase,
    this.favGroups,
  });

  final String? segment;
  final double sum;
  final int bills;
  final double? avg;
  final DatedAmount? lastPurchase;

  /// null — нет права «покупки клиентов».
  final List<String>? favGroups;

  factory MemberCardSummary.fromJson(Map<String, dynamic> json) {
    final totals = jsonMap(json['totals']);
    return MemberCardSummary(
      segment: _str(json['segment']),
      sum: jsonNum(totals['sum']),
      bills: jsonInt(totals['bills']),
      avg: _num(totals['avg']),
      lastPurchase: DatedAmount.fromJson(json['last_purchase']),
      favGroups: json['fav_groups'] is List
          ? _strings(json['fav_groups'])
          : null,
    );
  }
}

class ForecastItem {
  const ForecastItem({
    required this.memberId,
    required this.memberName,
    required this.telegram,
    required this.kind,
    required this.text,
  });

  final int memberId;
  final String memberName;
  final bool telegram;
  final String kind;
  final String text;
}

class LoyaltyForecast {
  const LoyaltyForecast({
    required this.date,
    required this.time,
    required this.sameMonth,
    required this.daysLeft,
    required this.subscribed,
    required this.counts,
    required this.total,
    required this.items,
  });

  final String date;
  final String time;
  final bool sameMonth;
  final int daysLeft;
  final int subscribed;
  final Map<String, int> counts;
  final int total;
  final List<ForecastItem> items;

  factory LoyaltyForecast.fromJson(Map<String, dynamic> json) {
    final counts = jsonMap(json['counts']);
    return LoyaltyForecast(
      date: '${json['date'] ?? ''}',
      time: '${json['time'] ?? ''}',
      sameMonth: json['same_month'] == true,
      daysLeft: jsonInt(json['days_left']),
      subscribed: jsonInt(json['subscribed']),
      counts: {
        for (final e in counts.entries)
          if (jsonInt(e.value) > 0) e.key: jsonInt(e.value),
      },
      total: jsonInt(json['total']),
      items: [
        for (final m in _maps(json['items']))
          ForecastItem(
            memberId: jsonInt(jsonMap(m['member'])['id']),
            memberName: '${jsonMap(m['member'])['name'] ?? ''}',
            telegram: jsonMap(m['member'])['telegram'] == true,
            kind: '${m['kind'] ?? ''}',
            text: '${m['text'] ?? ''}',
          ),
      ],
    );
  }
}

class LoyaltyConfigChange {
  const LoyaltyConfigChange({
    required this.path,
    required this.oldValue,
    required this.newValue,
  });

  final String path;
  final Object? oldValue;
  final Object? newValue;

  /// Значение для показа: null — «—», списки и словари — компактно.
  static String show(Object? value) {
    if (value == null) return '—';
    if (value is bool) return value ? '✓' : '✗';
    if (value is List) return '[${value.map(show).join(', ')}]';
    if (value is Map) {
      return '{${value.entries.map((e) => '${e.key}: ${show(e.value)}').join(', ')}}';
    }
    return '$value';
  }

  static List<LoyaltyConfigChange> listFromJson(dynamic raw) {
    final json = jsonMap(raw);
    return [
      for (final m in _maps(json['changes']))
        LoyaltyConfigChange(
          path: '${m['path'] ?? ''}',
          oldValue: m['old'],
          newValue: m['new'],
        ),
    ];
  }
}
