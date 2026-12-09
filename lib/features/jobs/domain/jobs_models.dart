/// Раздел «Вакансии» (HR магазина и модерация владельца сети) — модели API.
///
/// Повторяют `entities/jobs/model/types.ts` и `entities/jobs/api/jobs-api.ts`
/// веба: сервер один, поля те же.
library;

int jInt(Object? v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  return int.tryParse('${v ?? ''}') ?? fallback;
}

int? jIntOrNull(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toInt();
  return int.tryParse('$v');
}

double? jDoubleOrNull(Object? v) {
  if (v == null) return null;
  if (v is num) return v.toDouble();
  return double.tryParse('$v');
}

bool? jBoolOrNull(Object? v) => v is bool ? v : null;

String? jStr(Object? v) {
  if (v == null) return null;
  final s = '$v';
  return s.isEmpty ? null : s;
}

DateTime? jDate(Object? v) {
  final s = jStr(v);
  return s == null ? null : DateTime.tryParse(s);
}

Map<String, dynamic> jMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> jList(Object? v) => v is List
    ? [
        for (final item in v)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

List<String> jStrings(Object? v) =>
    v is List ? [for (final item in v) '$item'] : const [];

const kJobCategories = <String>[
  'seller',
  'cashier',
  'cook',
  'waiter',
  'driver',
  'warehouse',
  'accountant',
  'security',
  'cleaning',
  'admin',
  'other',
];
const kJobSalaryKinds = <String>['fixed', 'range', 'negotiable', 'base_plus'];
const kJobSchedules = <String>['full', 'shift', 'part', 'side'];
const kJobPerks = <String>['food', 'transport', 'uniform', 'official'];
const kJobExperience = <String>['none', '1_3', '3_plus'];
const kJobLanguages = <String>['tj', 'ru', 'en', 'uz'];

/// Действия кабинета над вакансией: `POST /hr/vacancies/{id}/{action}`.
enum VacancyAction { submit, extend, pause, resume, close }

/// Какие действия доступны в статусе — как кнопки карточки на вебе
/// (`views/hr/ui/VacanciesTab.tsx`).
List<VacancyAction> vacancyActionsFor(String status) => [
  if (status == 'draft') VacancyAction.submit,
  if (const ['published', 'paused', 'expired'].contains(status))
    VacancyAction.extend,
  if (status == 'published') VacancyAction.pause,
  if (status == 'paused') VacancyAction.resume,
  if (status != 'closed') VacancyAction.close,
];

/// Правка доступна, пока вакансия не закрыта и не скрыта модерацией.
bool vacancyEditable(String status) => status != 'closed' && status != 'hidden';

/// Продвижение — только у опубликованной.
bool vacancyPromotable(String status) => status == 'published';

/// Поля формы вакансии (`VacancyInput`): все ключи с дефолтами веба.
Map<String, dynamic> emptyVacancyInput() => <String, dynamic>{
  'category': null,
  'title': '',
  'branch_id': null,
  'salary_kind': 'fixed',
  'salary_from': null,
  'salary_to': null,
  'schedule': null,
  'schedule_note': null,
  'hours_text': null,
  'employment': null,
  'perks': <String>[],
  'duties': <String>[],
  'req_experience': null,
  'req_age_min': null,
  'req_age_max': null,
  'req_languages': <String>[],
  'req_documents': null,
  'requirements_text': '',
  'city': null,
  'district': null,
  'address': null,
  'lat': null,
  'lng': null,
  'phone': null,
  'show_phone': true,
  'call_from': null,
  'call_to': null,
  'places': 1,
  'publish_days': 30,
};

class VacancyStats {
  const VacancyStats({
    this.views = 0,
    this.phoneShows = 0,
    this.calls = 0,
    this.chats = 0,
    this.applications = 0,
    this.invites = 0,
    this.hires = 0,
  });

  factory VacancyStats.fromJson(Map<String, dynamic> j) => VacancyStats(
    views: jInt(j['views']),
    phoneShows: jInt(j['phone_shows']),
    calls: jInt(j['calls']),
    chats: jInt(j['chats']),
    applications: jInt(j['applications']),
    invites: jInt(j['invites']),
    hires: jInt(j['hires']),
  );

  final int views;
  final int phoneShows;
  final int calls;
  final int chats;
  final int applications;
  final int invites;
  final int hires;
}

class Vacancy {
  const Vacancy({
    required this.id,
    required this.storeId,
    required this.title,
    required this.status,
    required this.raw,
    this.category,
    this.salaryText = '',
    this.city,
    this.address,
    this.publishedAt,
    this.expiresAt,
    this.pinnedUntil,
    this.raisedAt,
    this.rejectReason,
    this.hasPending = false,
    this.complaintsOpen = 0,
    this.companyName = '',
    this.stats = const VacancyStats(),
  });

  factory Vacancy.fromJson(Map<String, dynamic> j) => Vacancy(
    id: jInt(j['id']),
    storeId: jInt(j['store_id']),
    title: jStr(j['title']) ?? '',
    status: jStr(j['status']) ?? 'draft',
    raw: j,
    category: jStr(j['category']),
    salaryText: jStr(j['salary_text']) ?? '',
    city: jStr(j['city']),
    address: jStr(j['address']),
    publishedAt: jDate(j['published_at']),
    expiresAt: jDate(j['expires_at']),
    pinnedUntil: jDate(j['pinned_until']),
    raisedAt: jDate(j['raised_at']),
    rejectReason: jStr(j['reject_reason']),
    hasPending: j['pending'] is Map,
    complaintsOpen: jInt(j['complaints_open']),
    companyName: jStr(jMap(j['company'])['name']) ?? '',
    stats: VacancyStats.fromJson(jMap(j['stats'])),
  );

  final int id;
  final int storeId;
  final String title;
  final String status;
  final String? category;
  final String salaryText;
  final String? city;
  final String? address;
  final DateTime? publishedAt;
  final DateTime? expiresAt;
  final DateTime? pinnedUntil;
  final DateTime? raisedAt;
  final String? rejectReason;
  final bool hasPending;
  final int complaintsOpen;
  final String companyName;
  final VacancyStats stats;

  /// Ответ сервера целиком — из него собирается форма правки.
  final Map<String, dynamic> raw;

  /// Поля формы из вакансии (или из её правки на проверке — её и правим).
  Map<String, dynamic> toInput() {
    final pending = raw['pending'];
    final src = <String, dynamic>{...raw, if (pending is Map) ...pending};
    final out = emptyVacancyInput();
    for (final key in out.keys.toList()) {
      final value = src[key];
      if (value == null) continue;
      out[key] = value is List ? List<dynamic>.of(value) : value;
    }
    return out;
  }
}

class JobPartner {
  const JobPartner({
    required this.storeId,
    required this.name,
    this.logo,
    this.about = '',
    this.city,
    this.verified = false,
    this.blocked = false,
    this.blockedReason,
  });

  factory JobPartner.fromJson(Map<String, dynamic> j) => JobPartner(
    storeId: jInt(j['store_id']),
    name: jStr(j['name']) ?? '',
    logo: jStr(j['logo']),
    about: jStr(j['about']) ?? '',
    city: jStr(j['city']),
    verified: j['verified'] == true,
    blocked: j['blocked'] == true,
    blockedReason: jStr(j['blocked_reason']),
  );

  final int storeId;
  final String name;
  final String? logo;
  final String about;
  final String? city;
  final bool verified;
  final bool blocked;
  final String? blockedReason;
}

class JobPartnerPayload {
  const JobPartnerPayload({
    required this.partner,
    this.promoPrices = '',
    this.jobsEnabled = false,
  });

  factory JobPartnerPayload.fromJson(Map<String, dynamic> j) =>
      JobPartnerPayload(
        partner: JobPartner.fromJson(jMap(j['partner'])),
        promoPrices: jStr(j['promo_prices']) ?? '',
        jobsEnabled: j['jobs_enabled'] == true,
      );

  final JobPartner partner;
  final String promoPrices;
  final bool jobsEnabled;
}

class JobChatFile {
  const JobChatFile({
    required this.id,
    required this.name,
    required this.kind,
    this.mime = '',
    this.size = 0,
    this.seconds,
    this.url,
  });

  factory JobChatFile.fromJson(Map<String, dynamic> j) => JobChatFile(
    id: jInt(j['id']),
    name: jStr(j['name']) ?? '',
    kind: jStr(j['kind']) ?? 'file',
    mime: jStr(j['mime']) ?? '',
    size: jInt(j['size']),
    seconds: jIntOrNull(j['seconds']),
    url: jStr(j['url']),
  );

  final int id;
  final String name;
  final String kind;
  final String mime;
  final int size;
  final int? seconds;

  /// Подписанная ссылка «/api/jobs-files/…» (живёт 5 минут).
  final String? url;
}

class JobMessage {
  const JobMessage({
    required this.id,
    required this.threadId,
    required this.side,
    required this.kind,
    required this.createdAt,
    this.text,
    this.file,
    this.readAt,
  });

  factory JobMessage.fromJson(Map<String, dynamic> j) => JobMessage(
    id: jInt(j['id']),
    threadId: jInt(j['thread_id']),
    side: jStr(j['side']) ?? 'system',
    kind: jStr(j['kind']) ?? 'text',
    createdAt: jDate(j['created_at']) ?? DateTime.now(),
    text: jStr(j['text']),
    file: j['file'] is Map ? JobChatFile.fromJson(jMap(j['file'])) : null,
    readAt: jDate(j['read_at']),
  );

  final int id;
  final int threadId;

  /// member — соискатель, staff — магазин, system — служебное.
  final String side;
  final String kind;
  final DateTime createdAt;
  final String? text;
  final JobChatFile? file;
  final DateTime? readAt;

  bool get mine => side == 'staff';
}

class JobThread {
  const JobThread({
    required this.id,
    required this.vacancyId,
    required this.vacancyTitle,
    required this.memberId,
    required this.peerName,
    this.candidateId,
    this.peerPhone,
    this.lastText,
    this.lastAt,
    this.staffUnread = 0,
    this.blocked = false,
  });

  factory JobThread.fromJson(Map<String, dynamic> j) {
    final peer = jMap(j['peer']);
    return JobThread(
      id: jInt(j['id']),
      vacancyId: jInt(j['vacancy_id']),
      vacancyTitle: jStr(j['vacancy_title']) ?? '',
      memberId: jInt(j['member_id']),
      peerName: jStr(peer['name']) ?? '',
      candidateId: jIntOrNull(j['candidate_id']),
      peerPhone: jStr(peer['phone']),
      lastText: jStr(j['last_text']),
      lastAt: jDate(j['last_at']),
      staffUnread: jInt(j['staff_unread']),
      blocked: j['blocked'] == true,
    );
  }

  final int id;
  final int vacancyId;
  final String vacancyTitle;
  final int memberId;
  final String peerName;
  final int? candidateId;
  final String? peerPhone;
  final String? lastText;
  final DateTime? lastAt;
  final int staffUnread;
  final bool blocked;
}

class JobMessagesPage {
  const JobMessagesPage({
    required this.thread,
    required this.items,
    this.quick = const [],
  });

  factory JobMessagesPage.fromJson(Map<String, dynamic> j) => JobMessagesPage(
    thread: JobThread.fromJson(jMap(j['thread'])),
    items: [for (final m in jList(j['items'])) JobMessage.fromJson(m)],
    quick: jStrings(j['quick']),
  );

  final JobThread thread;
  final List<JobMessage> items;

  /// Быстрые ответы магазина.
  final List<String> quick;
}

/// Решение по бонусу за найм (`POST /hr/candidates/{id}/bonus`).
class BonusDecision {
  const BonusDecision({required this.state, this.reason, this.amount});

  factory BonusDecision.fromJson(Map<String, dynamic> j) => BonusDecision(
    state: jStr(j['state']) ?? '',
    reason: jStr(j['reason']),
    amount: jDoubleOrNull(j['amount']),
  );

  final String state;
  final String? reason;
  final double? amount;
}

// ------------------------------------------------------------ владелец сети

class JobsSettings {
  const JobsSettings({
    required this.jobsEnabled,
    this.enabledAt,
    this.promoPrices = '',
  });

  factory JobsSettings.fromJson(Map<String, dynamic> j) => JobsSettings(
    jobsEnabled: j['jobs_enabled'] == true,
    enabledAt: jDate(j['enabled_at']),
    promoPrices: jStr(j['promo_prices']) ?? '',
  );

  final bool jobsEnabled;
  final DateTime? enabledAt;
  final String promoPrices;
}

class OwnerPartner {
  const OwnerPartner({
    required this.partner,
    required this.storeName,
    this.published = 0,
    this.moderation = 0,
  });

  factory OwnerPartner.fromJson(Map<String, dynamic> j) => OwnerPartner(
    partner: JobPartner.fromJson(j),
    storeName: jStr(j['store_name']) ?? '',
    published: jInt(j['published']),
    moderation: jInt(j['moderation']),
  );

  final JobPartner partner;
  final String storeName;
  final int published;
  final int moderation;
}

class QueueItem {
  const QueueItem({
    required this.vacancy,
    required this.kind,
    required this.store,
    this.since,
    this.overdue = false,
    this.diff = const {},
  });

  factory QueueItem.fromJson(Map<String, dynamic> j) {
    final diff = <String, (Object?, Object?)>{};
    jMap(j['diff']).forEach((key, value) {
      if (value is List && value.length == 2) diff[key] = (value[0], value[1]);
    });
    return QueueItem(
      vacancy: Vacancy.fromJson(j),
      kind: jStr(j['kind']) ?? 'new',
      store: jStr(j['store']) ?? '',
      since: jDate(j['since']),
      overdue: j['overdue'] == true,
      diff: diff,
    );
  }

  final Vacancy vacancy;

  /// new — новая вакансия, edit — правка опубликованной.
  final String kind;
  final String store;
  final DateTime? since;
  final bool overdue;

  /// Поле → (было, стало).
  final Map<String, (Object?, Object?)> diff;
}

class PromoRequest {
  const PromoRequest({
    required this.id,
    required this.vacancyId,
    required this.kind,
    required this.days,
    required this.status,
    this.priceNote,
    this.createdAt,
    this.title,
    this.store,
  });

  factory PromoRequest.fromJson(Map<String, dynamic> j) => PromoRequest(
    id: jInt(j['id']),
    vacancyId: jInt(j['vacancy_id']),
    kind: jStr(j['kind']) ?? 'raise',
    days: jInt(j['days']),
    status: jStr(j['status']) ?? 'pending',
    priceNote: jStr(j['price_note']),
    createdAt: jDate(j['created_at']),
    title: jStr(j['title']),
    store: jStr(j['store']),
  );

  final int id;
  final int vacancyId;

  /// raise — поднять, pin — закрепить.
  final String kind;
  final int days;
  final String status;
  final String? priceNote;
  final DateTime? createdAt;
  final String? title;
  final String? store;
}

class JobComplaint {
  const JobComplaint({
    required this.id,
    required this.target,
    required this.targetId,
    required this.reason,
    required this.status,
    this.vacancyTitle,
    this.vacancyStatus,
    this.decisionNote,
    this.createdAt,
  });

  factory JobComplaint.fromJson(Map<String, dynamic> j) {
    final vacancy = j['vacancy'] is Map ? jMap(j['vacancy']) : null;
    return JobComplaint(
      id: jInt(j['id']),
      target: jStr(j['target']) ?? 'vacancy',
      targetId: jInt(j['target_id']),
      reason: jStr(j['reason']) ?? '',
      status: jStr(j['status']) ?? 'open',
      vacancyTitle: jStr(vacancy?['title']),
      vacancyStatus: jStr(vacancy?['status']),
      decisionNote: jStr(j['decision_note']),
      createdAt: jDate(j['created_at']),
    );
  }

  final int id;

  /// vacancy | member | store.
  final String target;
  final int targetId;
  final String reason;

  /// open | accepted | rejected.
  final String status;
  final String? vacancyTitle;
  final String? vacancyStatus;
  final String? decisionNote;
  final DateTime? createdAt;
}

class JobBan {
  const JobBan({
    required this.id,
    required this.reason,
    this.memberId,
    this.storeId,
    this.liftedAt,
    this.createdAt,
  });

  factory JobBan.fromJson(Map<String, dynamic> j) => JobBan(
    id: jInt(j['id']),
    reason: jStr(j['reason']) ?? '',
    memberId: jIntOrNull(j['member_id']),
    storeId: jIntOrNull(j['store_id']),
    liftedAt: jDate(j['lifted_at']),
    createdAt: jDate(j['created_at']),
  );

  final int id;
  final String reason;
  final int? memberId;
  final int? storeId;
  final DateTime? liftedAt;
  final DateTime? createdAt;

  bool get active => liftedAt == null;
}

class JobsMetrics {
  const JobsMetrics({
    required this.days,
    this.opensByDay = const [],
    this.appsAvg = 0,
    this.appsItems = const [],
    this.answered48hShare,
    this.hires = 0,
    this.timeToFirstVacancy = const [],
  });

  factory JobsMetrics.fromJson(Map<String, dynamic> j) {
    final apps = jMap(j['apps_per_vacancy']);
    return JobsMetrics(
      days: jInt(j['days'], 30),
      opensByDay: [
        for (final r in jList(j['opens_by_day']))
          (day: jStr(r['day']) ?? '', members: jInt(r['members'])),
      ],
      appsAvg: jDoubleOrNull(apps['avg']) ?? 0,
      appsItems: [
        for (final r in jList(apps['items']))
          (
            title: jStr(r['title']) ?? '',
            store: jStr(r['store']) ?? '',
            applications: jInt(r['applications']),
          ),
      ],
      answered48hShare: jDoubleOrNull(j['answered_48h_share']),
      hires: jInt(j['hires']),
      timeToFirstVacancy: [
        for (final r in jList(j['time_to_first_vacancy']))
          (store: jStr(r['store']) ?? '', hours: jDoubleOrNull(r['hours'])),
      ],
    );
  }

  final int days;
  final List<({String day, int members})> opensByDay;
  final double appsAvg;
  final List<({String title, String store, int applications})> appsItems;

  /// Доля откликов с ответом за 48 часов (0..1), null — откликов не было.
  final double? answered48hShare;
  final int hires;
  final List<({String store, double? hours})> timeToFirstVacancy;

  int get opensTotal => opensByDay.fold(0, (sum, r) => sum + r.members);
}
