class IntegrationInfo {
  final String system;
  final String name;
  final bool available;
  final bool canSync;

  const IntegrationInfo({
    required this.system,
    required this.name,
    required this.available,
    required this.canSync,
  });
}

class SyncLog {
  final String id;
  final String system;
  final String direction;
  final bool success;
  final int records;
  final String? message;
  final DateTime? finishedAt;
  final DateTime createdAt;

  const SyncLog({
    required this.id,
    required this.system,
    required this.direction,
    required this.success,
    required this.records,
    this.message,
    this.finishedAt,
    required this.createdAt,
  });
}

class SyncResult {
  final String system;
  final bool success;
  final int records;
  final String message;

  const SyncResult({
    required this.system,
    required this.success,
    required this.records,
    required this.message,
  });
}

class SmsTestResult {
  final bool ok;
  final String? id;
  final String? status;
  final String? reason;
  final String? detail;
  final String phone;

  const SmsTestResult({
    required this.ok,
    this.id,
    this.status,
    this.reason,
    this.detail,
    required this.phone,
  });

  factory SmsTestResult.fromJson(Map<String, dynamic> json, String phone) {
    return SmsTestResult(
      ok: json['ok'] == true,
      id: json['id']?.toString(),
      status: json['status']?.toString(),
      reason: json['reason']?.toString() ?? json['error']?.toString(),
      detail: json['detail']?.toString(),
      phone: phone,
    );
  }
}

/// Нормализация телефона для пробной SMS: 9 цифр → `+992...`, 12 цифр с `992` → `+992...`.
String? normalizeSmsTestPhone(String raw) {
  final digits = raw.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 9) return '+992$digits';
  if (digits.length == 12 && digits.startsWith('992')) return '+$digits';
  return null;
}

/// «+992901112233» → «+992 90 111 22 33».
String formatSmsPhone(String phone) {
  final match = RegExp(
    r'^\+992(\d{2})(\d{3})(\d{2})(\d{2})$',
  ).firstMatch(phone);
  if (match == null) return phone;
  return '+992 ${match.group(1)} ${match.group(2)} ${match.group(3)} ${match.group(4)}';
}

/// Время сервера (строка без пояса считается UTC, как в SmsLogBlock.tsx).
DateTime? parseSmsServerTime(dynamic value) {
  if (value == null) return null;
  final raw = '$value'.trim();
  if (raw.isEmpty) return null;
  final hasZone = RegExp(r'([zZ]|[+-]\d\d:?\d\d)$').hasMatch(raw);
  return DateTime.tryParse(hasZone ? raw : '${raw}Z');
}

class SmsLogSummary {
  const SmsLogSummary({
    required this.total,
    required this.delivered,
    required this.failed,
    required this.pending,
  });

  final int total;
  final int delivered;
  final int failed;
  final int pending;

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0);

  factory SmsLogSummary.fromJson(Map<String, dynamic> json) {
    return SmsLogSummary(
      total: _int(json['total']),
      delivered: _int(json['delivered']),
      failed: _int(json['failed']),
      pending: _int(json['pending']),
    );
  }
}

class SmsLogEntry {
  const SmsLogEntry({
    required this.id,
    required this.atRaw,
    required this.kind,
    required this.kindLabel,
    required this.phone,
    required this.status,
    required this.statusLabel,
    required this.failed,
    required this.isFinal,
    this.at,
    this.operatorName,
    this.parts,
    this.error,
    this.statusAtRaw,
    this.statusAt,
  });

  static const int staleMinutes = 30;
  static const Set<String> deliveredStatuses = {'DELIVERED', 'ACCEPTED'};

  final int id;
  final String atRaw;
  final DateTime? at;
  final String kind;
  final String kindLabel;
  final String phone;
  final String status;
  final String statusLabel;
  final bool failed;
  final bool isFinal;
  final String? operatorName;
  final int? parts;
  final String? error;
  final String? statusAtRaw;
  final DateTime? statusAt;

  bool get isDelivered => deliveredStatuses.contains(status);

  bool isStale({DateTime? now}) {
    if (isFinal) return false;
    final sentAt = at;
    if (sentAt == null) return false;
    final ref = (now ?? DateTime.now()).toUtc();
    return ref.difference(sentAt.toUtc()).inMinutes >= staleMinutes;
  }

  static int _int(dynamic v) =>
      v is int ? v : (v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0);

  static int? _optInt(dynamic v) {
    if (v == null) return null;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v');
  }

  static String? _optStr(dynamic v) {
    if (v == null) return null;
    final s = '$v'.trim();
    return s.isEmpty ? null : s;
  }

  factory SmsLogEntry.fromJson(Map<String, dynamic> json) {
    final atRaw = '${json['at'] ?? ''}';
    final statusAtRaw = _optStr(json['status_at']);
    return SmsLogEntry(
      id: _int(json['id']),
      atRaw: atRaw,
      at: parseSmsServerTime(atRaw),
      kind: '${json['kind'] ?? 'other'}',
      kindLabel: '${json['kind_label'] ?? ''}',
      phone: '${json['phone'] ?? ''}',
      status: '${json['status'] ?? ''}',
      statusLabel: '${json['status_label'] ?? ''}',
      failed: json['failed'] == true,
      isFinal: json['final'] == true,
      operatorName: _optStr(json['operator']),
      parts: _optInt(json['parts']),
      error: _optStr(json['error']),
      statusAtRaw: statusAtRaw,
      statusAt: parseSmsServerTime(statusAtRaw),
    );
  }
}

class SmsLogPage {
  const SmsLogPage({
    required this.items,
    required this.more,
    required this.summary,
    this.keepDays = 90,
  });

  final List<SmsLogEntry> items;
  final bool more;
  final SmsLogSummary summary;
  final int keepDays;

  factory SmsLogPage.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final rawSummary = json['summary'];
    final rawKeep = json['keep_days'];
    final keep = rawKeep is int
        ? rawKeep
        : (rawKeep is num ? rawKeep.toInt() : int.tryParse('$rawKeep') ?? 90);
    return SmsLogPage(
      items: rawItems is List
          ? [
              for (final item in rawItems)
                if (item is Map)
                  SmsLogEntry.fromJson(Map<String, dynamic>.from(item)),
            ]
          : const [],
      more: json['more'] == true,
      summary: rawSummary is Map
          ? SmsLogSummary.fromJson(Map<String, dynamic>.from(rawSummary))
          : const SmsLogSummary(total: 0, delivered: 0, failed: 0, pending: 0),
      keepDays: keep > 0 ? keep : 90,
    );
  }
}

class AiProbeResult {
  final bool ok;
  final String? code;
  final String? model;
  final String? error;

  const AiProbeResult({required this.ok, this.code, this.model, this.error});

  factory AiProbeResult.fromJson(Map<String, dynamic> json) {
    return AiProbeResult(
      ok: json['ok'] == true,
      code: json['code']?.toString(),
      model: json['model']?.toString(),
      error: json['error']?.toString() ?? json['reason']?.toString(),
    );
  }
}

class TelegramLinkInfo {
  final String url;
  final String appUrl;
  final String? bot;
  final String token;
  final bool connected;
  final bool available;

  const TelegramLinkInfo({
    required this.url,
    required this.appUrl,
    this.bot,
    required this.token,
    required this.connected,
    required this.available,
  });

  factory TelegramLinkInfo.fromJson(Map<String, dynamic> json) {
    return TelegramLinkInfo(
      url: (json['url'] ?? '').toString(),
      appUrl: (json['app_url'] ?? '').toString(),
      bot: json['bot']?.toString(),
      token: (json['token'] ?? '').toString(),
      connected: json['connected'] == true,
      available: json['available'] == true,
    );
  }
}
