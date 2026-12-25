import 'loyalty_models.dart';

/// «Лояльность → Чаты»: переписка клиентов «ПАЙК» со своим магазином.

const kStoreChatLabels = <String>['bday', 'wait', 'dispute'];
const kStoreChatFilters = <String>[
  'all',
  'bday',
  'wait',
  'dispute',
  'mine',
  'unassigned',
];

/// Длина ответа сотрудника (как в вебе).
const kStoreChatTextMax = 2000;

/// Не больше 50 шаблонов ответов на магазин.
const kStoreChatTemplatesMax = 50;

String? _str(dynamic value) {
  if (value == null) return null;
  final s = '$value'.trim();
  return s.isEmpty ? null : s;
}

List<Map<String, dynamic>> _maps(dynamic raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

/// Подписанная ссылка «/api/jobs-files/…» → полный адрес на сервере API.
String resolveJobFileUrl(String url, String apiBase) {
  final trimmed = url.trim();
  if (trimmed.isEmpty) return '';
  if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
    return trimmed;
  }
  final origin = apiBase
      .replaceFirst(RegExp(r'/+$'), '')
      .replaceFirst(RegExp(r'/api$'), '');
  return trimmed.startsWith('/') ? '$origin$trimmed' : '$origin/$trimmed';
}

class StoreThread {
  const StoreThread({
    required this.id,
    required this.memberId,
    required this.peerName,
    required this.staffUnread,
    required this.chatOn,
    this.peerPhone,
    this.lastText,
    this.lastAt,
    this.memberReadAt,
    this.assigneeId,
    this.assigneeName,
    this.label,
  });

  final int id;
  final int memberId;
  final String peerName;

  /// null — клиент удалил аккаунт.
  final String? peerPhone;
  final String? lastText;
  final String? lastAt;
  final int staffUnread;
  final String? memberReadAt;
  final int? assigneeId;
  final String? assigneeName;
  final String? label;
  final bool chatOn;

  bool get gone => peerPhone == null;

  StoreThread copyWith({int? staffUnread}) => StoreThread(
    id: id,
    memberId: memberId,
    peerName: peerName,
    peerPhone: peerPhone,
    lastText: lastText,
    lastAt: lastAt,
    staffUnread: staffUnread ?? this.staffUnread,
    memberReadAt: memberReadAt,
    assigneeId: assigneeId,
    assigneeName: assigneeName,
    label: label,
    chatOn: chatOn,
  );

  factory StoreThread.fromJson(Map<String, dynamic> json) {
    final peer = jsonMap(json['peer']);
    final label = _str(json['label']);
    return StoreThread(
      id: jsonInt(json['id']),
      memberId: jsonInt(json['member_id']),
      peerName: '${peer['name'] ?? ''}',
      peerPhone: _str(peer['phone']),
      lastText: _str(json['last_text']),
      lastAt: _str(json['last_at']),
      staffUnread: jsonInt(json['staff_unread']),
      memberReadAt: _str(json['member_read_at']),
      assigneeId: json['assignee_id'] == null
          ? null
          : jsonInt(json['assignee_id']),
      assigneeName: _str(json['assignee_name']),
      label: kStoreChatLabels.contains(label) ? label : null,
      chatOn: json['chat_on'] != false,
    );
  }
}

/// Свежий тред — сверху (как на сервере).
List<StoreThread> sortStoreThreads(Iterable<StoreThread> list) {
  int at(StoreThread t) => t.lastAt == null
      ? 0
      : DateTime.tryParse(t.lastAt!)?.millisecondsSinceEpoch ?? 0;
  final sorted = [...list];
  sorted.sort((a, b) {
    final byTime = at(b).compareTo(at(a));
    return byTime != 0 ? byTime : b.id.compareTo(a.id);
  });
  return sorted;
}

class StoreChatFile {
  const StoreChatFile({
    required this.id,
    required this.name,
    required this.kind,
    required this.mime,
    required this.size,
    this.url,
  });

  final int id;
  final String name;
  final String kind;
  final String mime;
  final int size;

  /// Подписанная ссылка (живёт 5 минут); null — файл удалён.
  final String? url;

  static StoreChatFile? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    return StoreChatFile(
      id: jsonInt(json['id']),
      name: '${json['name'] ?? ''}',
      kind: '${json['kind'] ?? 'file'}',
      mime: '${json['mime'] ?? ''}',
      size: jsonInt(json['size']),
      url: _str(json['url']),
    );
  }
}

class StoreCardButton {
  const StoreCardButton({
    required this.id,
    required this.tj,
    required this.ru,
    this.route,
  });

  final String id;
  final String tj;
  final String ru;
  final String? route;

  String label(String languageCode) => languageCode == 'tg' ? tj : ru;
}

/// Карточка поздравления в чате (kind = card).
class StoreCard {
  const StoreCard({
    required this.type,
    required this.kind,
    required this.buttons,
    this.doneAction,
    this.doneAt,
  });

  final String type;
  final String kind;
  final List<StoreCardButton> buttons;
  final String? doneAction;
  final String? doneAt;

  StoreCardButton? get doneButton {
    for (final b in buttons) {
      if (b.id == doneAction) return b;
    }
    return null;
  }

  static StoreCard? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final json = jsonMap(raw);
    final done = json['done'] is Map ? jsonMap(json['done']) : null;
    return StoreCard(
      type: '${json['type'] ?? ''}',
      kind: '${json['kind'] ?? ''}',
      buttons: [
        for (final b in _maps(json['buttons']))
          StoreCardButton(
            id: '${b['id'] ?? ''}',
            tj: '${b['tj'] ?? ''}',
            ru: '${b['ru'] ?? ''}',
            route: _str(b['route']),
          ),
      ],
      doneAction: done == null ? null : _str(done['action']),
      doneAt: done == null ? null : _str(done['at']),
    );
  }
}

class StoreMessage {
  const StoreMessage({
    required this.id,
    required this.threadId,
    required this.side,
    required this.kind,
    required this.createdAt,
    this.text,
    this.file,
    this.staffUserId,
    this.staffName,
    this.isAuto = false,
    this.card,
    this.deliveredAt,
    this.readAt,
    this.editableUntil,
    this.editedAt,
    this.editedByName,
  });

  final int id;
  final int threadId;

  /// member | staff | system.
  final String side;

  /// text | photo | file | card.
  final String kind;
  final String? text;
  final StoreChatFile? file;
  final int? staffUserId;
  final String? staffName;
  final bool isAuto;
  final StoreCard? card;
  final String createdAt;
  final String? deliveredAt;
  final String? readAt;

  /// До какого времени текст можно исправить; null — не исправляется.
  final String? editableUntil;

  /// Когда и кто исправил последний раз; null — не исправляли.
  final String? editedAt;
  final String? editedByName;

  /// Можно ли исправить сейчас: срок присылает сервер, решает тоже он.
  bool canEditAt(DateTime now) {
    final until = DateTime.tryParse(editableUntil ?? '');
    return until != null && until.isAfter(now);
  }

  bool get mine => side == 'staff';

  /// Своё сообщение прочитано: отметка на сообщении или клиент открывал
  /// чат позже, чем оно ушло.
  bool readBy(StoreThread thread) {
    if (readAt != null) return true;
    final seen = DateTime.tryParse(thread.memberReadAt ?? '');
    final sent = DateTime.tryParse(createdAt);
    if (seen == null || sent == null) return false;
    return !seen.isBefore(sent);
  }

  factory StoreMessage.fromJson(Map<String, dynamic> json) => StoreMessage(
    id: jsonInt(json['id']),
    threadId: jsonInt(json['thread_id']),
    side: '${json['side'] ?? 'member'}',
    kind: '${json['kind'] ?? 'text'}',
    text: _str(json['text']),
    file: StoreChatFile.fromJson(json['file']),
    staffUserId: json['staff_user_id'] == null
        ? null
        : jsonInt(json['staff_user_id']),
    staffName: _str(json['staff_name']),
    isAuto: json['is_auto'] == true,
    card: StoreCard.fromJson(json['card']),
    createdAt: '${json['created_at'] ?? ''}',
    deliveredAt: _str(json['delivered_at']),
    readAt: _str(json['read_at']),
    editableUntil: _str(json['editable_until']),
    editedAt: _str(json['edited_at']),
    editedByName: _str(json['edited_by_name']),
  );
}

class StoreMessagesPage {
  const StoreMessagesPage({required this.thread, required this.items});

  final StoreThread thread;
  final List<StoreMessage> items;

  StoreMessagesPage append(StoreMessage message) =>
      items.any((m) => m.id == message.id)
      ? this
      : StoreMessagesPage(thread: thread, items: [...items, message]);

  /// Исправленное сообщение — на том же месте ленты.
  StoreMessagesPage replace(StoreMessage message) => StoreMessagesPage(
    thread: thread,
    items: [for (final m in items) m.id == message.id ? message : m],
  );

  factory StoreMessagesPage.fromJson(Map<String, dynamic> json) =>
      StoreMessagesPage(
        thread: StoreThread.fromJson(jsonMap(json['thread'])),
        items: [for (final m in _maps(json['items'])) StoreMessage.fromJson(m)],
      );
}

class ChatTemplate {
  const ChatTemplate({
    required this.id,
    required this.title,
    required this.text,
    required this.sort,
  });

  final int id;
  final String title;
  final String text;
  final int sort;

  factory ChatTemplate.fromJson(Map<String, dynamic> json) => ChatTemplate(
    id: jsonInt(json['id']),
    title: '${json['title'] ?? ''}',
    text: '${json['text'] ?? ''}',
    sort: jsonInt(json['sort']),
  );
}

class ChatSettings {
  const ChatSettings({
    required this.hoursFrom,
    required this.hoursTo,
    required this.autoReplyTj,
    required this.autoReplyRu,
    required this.autoReplyTjDefault,
    required this.autoReplyRuDefault,
    required this.signatureTj,
    required this.signatureRu,
  });

  final String hoursFrom;
  final String hoursTo;
  final String autoReplyTj;
  final String autoReplyRu;
  final bool autoReplyTjDefault;
  final bool autoReplyRuDefault;
  final String signatureTj;
  final String signatureRu;

  factory ChatSettings.fromJson(Map<String, dynamic> json) => ChatSettings(
    hoursFrom: '${json['hours_from'] ?? '09:00'}',
    hoursTo: '${json['hours_to'] ?? '21:00'}',
    autoReplyTj: '${json['auto_reply_tj'] ?? ''}',
    autoReplyRu: '${json['auto_reply_ru'] ?? ''}',
    autoReplyTjDefault: json['auto_reply_tj_default'] == true,
    autoReplyRuDefault: json['auto_reply_ru_default'] == true,
    signatureTj: '${json['signature_tj'] ?? ''}',
    signatureRu: '${json['signature_ru'] ?? ''}',
  );
}

/// Рабочие часы «ЧЧ:ММ»: начало должно быть раньше конца.
bool validChatHours(String from, String to) {
  int? minutes(String v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(v.trim());
    if (m == null) return null;
    final h = int.parse(m.group(1)!);
    final mm = int.parse(m.group(2)!);
    if (h > 23 || mm > 59) return null;
    return h * 60 + mm;
  }

  final a = minutes(from);
  final b = minutes(to);
  return a != null && b != null && a < b;
}

class ChatAssignee {
  const ChatAssignee({required this.id, required this.name});

  final int id;
  final String name;
}

/// Ответ нельзя отправить: чат выключен или клиент удалил аккаунт (409).
class StoreChatClosedException implements Exception {
  const StoreChatClosedException(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => message;
}
