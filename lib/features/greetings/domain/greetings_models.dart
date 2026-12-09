import '../../jobs/domain/jobs_models.dart'
    show jBoolOrNull, jDate, jDoubleOrNull, jInt, jList, jMap, jStr, jStrings;

/// Не больше 50 тестовых номеров (как на сервере).
const kGreetingsPhonesMax = 50;

/// Выключатели сети «Поздравления» (`GET/PUT /network/birthday`).
class BdaySwitch {
  const BdaySwitch({
    required this.chatLive,
    required this.bdayLive,
    this.liveAt,
    this.testPhones = const [],
    this.docKeyReady,
  });

  factory BdaySwitch.fromJson(Map<String, dynamic> j) => BdaySwitch(
    chatLive: j['chat_live'] == true,
    bdayLive: j['bday_live'] == true,
    liveAt: jDate(j['live_at']),
    testPhones: jStrings(j['test_phones']),
    docKeyReady: jBoolOrNull(j['doc_key_ready']),
  );

  /// «Чат с компаниями» — у всех клиентов «ПАЙК».
  final bool chatLive;

  /// «Поздравления с ДР» — только вместе с чатом.
  final bool bdayLive;
  final DateTime? liveAt;

  /// Номера, у которых всё работает и при выключенных выключателях.
  final List<String> testPhones;

  /// Задан ли ключ шифрования фото паспорта; null — сервер не сообщил.
  final bool? docKeyReady;

  Map<String, dynamic> toInput({
    bool? chatLive,
    bool? bdayLive,
    List<String>? testPhones,
  }) => {
    'chat_live': chatLive ?? this.chatLive,
    'bday_live': bdayLive ?? this.bdayLive,
    'test_phones': testPhones ?? this.testPhones,
  };
}

/// Фильтры сетевого списка: спорные или все.
const kNetworkDocCheckFilters = <String>['disputed', 'all'];

class DocCheckCounts {
  const DocCheckCounts({
    this.waiting = 0,
    this.disputed = 0,
    this.spot = 0,
    this.open = 0,
  });

  factory DocCheckCounts.fromJson(Map<String, dynamic> j) => DocCheckCounts(
    waiting: jInt(j['waiting']),
    disputed: jInt(j['disputed']),
    spot: jInt(j['spot']),
    open: jInt(j['open']),
  );

  final int waiting;
  final int disputed;
  final int spot;
  final int open;
}

class DocCheckRow {
  const DocCheckRow({
    required this.id,
    required this.storeName,
    required this.status,
    required this.memberName,
    this.disputed = false,
    this.decided = false,
    this.attempt = 1,
    this.createdAt,
    this.slaDueAt,
    this.reason,
  });

  factory DocCheckRow.fromJson(Map<String, dynamic> j) => DocCheckRow(
    id: jInt(j['id']),
    storeName: jStr(j['store_name']) ?? '',
    status: jStr(j['status']) ?? 'queued',
    memberName: jStr(jMap(j['member'])['name']) ?? '',
    disputed: j['disputed'] == true,
    decided: j['decided'] == true,
    attempt: jInt(j['attempt'], 1),
    createdAt: jDate(j['created_at']),
    slaDueAt: jDate(j['sla_due_at']),
    reason: jStr(j['reason']),
  );

  final int id;
  final String storeName;
  final String status;
  final String memberName;
  final bool disputed;
  final bool decided;
  final int attempt;
  final DateTime? createdAt;
  final DateTime? slaDueAt;
  final String? reason;
}

class DocCheckList {
  const DocCheckList({required this.items, required this.counts});

  factory DocCheckList.fromJson(Map<String, dynamic> j) => DocCheckList(
    items: [for (final r in jList(j['items'])) DocCheckRow.fromJson(r)],
    counts: DocCheckCounts.fromJson(jMap(j['counts'])),
  );

  final List<DocCheckRow> items;
  final DocCheckCounts counts;
}

/// Что прочитал ИИ — без номера документа и строк MRZ.
class DocCheckAi {
  const DocCheckAi({
    this.docType,
    this.birthDate,
    this.surname,
    this.givenNames,
    this.mrzOk,
    this.confidence,
    this.qualityIssues = const [],
    this.tampering = false,
    this.screenPhoto = false,
  });

  factory DocCheckAi.fromJson(Map<String, dynamic> j) => DocCheckAi(
    docType: jStr(j['doc_type']),
    birthDate: jStr(j['birth_date']),
    surname: jStr(j['surname']),
    givenNames: jStr(j['given_names']),
    mrzOk: jBoolOrNull(j['mrz_ok']),
    confidence: jDoubleOrNull(j['confidence']),
    qualityIssues: jStrings(j['quality_issues']),
    tampering: j['tampering'] == true,
    screenPhoto: j['screen_photo'] == true,
  );

  final String? docType;
  final String? birthDate;
  final String? surname;
  final String? givenNames;
  final bool? mrzOk;
  final double? confidence;
  final List<String> qualityIssues;
  final bool tampering;
  final bool screenPhoto;
}

class DocCheckView {
  const DocCheckView({
    required this.id,
    required this.status,
    required this.memberId,
    this.disputed = false,
    this.reason,
    this.attempt = 1,
    this.createdAt,
    this.decidedAt,
    this.decidedBy,
    this.ai,
    this.profileName = '',
    this.profileBirthDate,
    this.dobVerified = false,
    this.nameMatch,
    this.dobFromDoc,
    this.attempts = const [],
    this.photo = false,
    this.actions = const [],
  });

  factory DocCheckView.fromJson(Map<String, dynamic> j) {
    final profile = jMap(j['profile']);
    final name = [
      jStr(profile['first_name']),
      jStr(profile['last_name']),
    ].whereType<String>().join(' ');
    return DocCheckView(
      id: jInt(j['id']),
      status: jStr(j['status']) ?? 'queued',
      memberId: jInt(j['member_id']),
      disputed: j['disputed'] == true,
      reason: jStr(j['reason']),
      attempt: jInt(j['attempt'], 1),
      createdAt: jDate(j['created_at']),
      decidedAt: jDate(j['decided_at']),
      decidedBy: jStr(j['decided_by']),
      ai: j['ai'] is Map ? DocCheckAi.fromJson(jMap(j['ai'])) : null,
      profileName: name,
      profileBirthDate: jStr(profile['birth_date']),
      dobVerified: profile['dob_verified'] == true,
      nameMatch: jStr(j['name_match']),
      dobFromDoc: jStr(j['dob_from_doc']),
      attempts: [
        for (final a in jList(j['attempts']))
          (
            id: jInt(a['id']),
            status: jStr(a['status']) ?? '',
            attempt: jInt(a['attempt'], 1),
            createdAt: jDate(a['created_at']),
          ),
      ],
      photo: j['photo'] == true,
      actions: jStrings(j['actions']),
    );
  }

  final int id;
  final String status;
  final int memberId;
  final bool disputed;
  final String? reason;
  final int attempt;
  final DateTime? createdAt;
  final DateTime? decidedAt;
  final String? decidedBy;
  final DocCheckAi? ai;
  final String profileName;
  final String? profileBirthDate;
  final bool dobVerified;

  /// full | partial | none.
  final String? nameMatch;
  final String? dobFromDoc;
  final List<({int id, String status, int attempt, DateTime? createdAt})>
  attempts;

  /// Фото ещё хранится (не удалено через 30 дней).
  final bool photo;

  /// confirm | reject | reshoot | spot_ok | revoke — по статусу.
  final List<String> actions;
}

/// Почему фото не показать: purged — удалено (410), noKey — нет ключа (503).
enum DocPhotoProblem { purged, noKey, failed }
