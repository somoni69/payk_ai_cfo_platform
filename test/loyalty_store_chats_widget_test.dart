import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/error/app_failure.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/store_chat_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/store_chat_repository.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/presentation/loyalty_store_chats.dart';

class _FakeChats implements StoreChatRepository {
  _FakeChats({this.closeOnSend = false});

  final bool closeOnSend;
  final sent = <String>[];
  final filters = <String>[];
  var reads = 0;

  StoreThread get _thread => StoreThread.fromJson({
    'id': 1,
    'member_id': 9,
    'peer': {'name': 'Мадина', 'phone': '+992 90 *** 11'},
    'last_text': 'Здравствуйте',
    'last_at': '2026-12-01T10:00:00Z',
    'staff_unread': 2,
    'label': 'bday',
  });

  @override
  Future<List<StoreThread>> threads(String filter) async {
    filters.add(filter);
    return filter == 'dispute' ? const [] : [_thread];
  }

  @override
  Future<int> unread() async => 1;

  @override
  Future<List<ChatAssignee>> assignees() async => const [
    ChatAssignee(id: 3, name: 'Фарход'),
  ];

  @override
  Future<StoreThread> open(int memberId) async => _thread;

  @override
  Future<StoreMessagesPage> messages(int threadId) async =>
      StoreMessagesPage.fromJson({
        'thread': {
          'id': 1,
          'member_id': 9,
          'peer': {'name': 'Мадина', 'phone': '+992 90 *** 11'},
          'staff_unread': 1,
        },
        'items': [
          {
            'id': 1,
            'side': 'member',
            'kind': 'text',
            'text': 'Здравствуйте',
            'created_at': '2026-12-01T10:00:00Z',
          },
        ],
      });

  @override
  Future<StoreMessage> send(int threadId, String text) async {
    if (closeOnSend) {
      throw const StoreChatClosedException('chat_off', 'Чат выключен');
    }
    sent.add(text);
    return StoreMessage.fromJson({
      'id': 100 + sent.length,
      'side': 'staff',
      'kind': 'text',
      'text': text,
      'created_at': '2026-12-01T10:05:00Z',
    });
  }

  @override
  Future<void> markRead(int threadId) async => reads++;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Лента с текстом коллеги, который можно исправить, и всем, что нельзя.
class _EditChats extends _FakeChats {
  _EditChats({this.chatOn = true});

  final bool chatOn;
  final edits = <(int, String)>[];
  var text = 'Зказ готов';
  Completer<StoreMessage>? pending;
  Completer<StoreMessagesPage>? pendingPage;

  static Map<String, dynamic> message(
    int id,
    String text, {
    String side = 'staff',
    String kind = 'text',
    bool auto = false,
    Duration? left,
    String? editedAt,
  }) => {
    'id': id,
    'side': side,
    'kind': kind,
    'text': text,
    'is_auto': auto,
    'staff_name': side == 'staff' && !auto ? 'Коллега' : null,
    'created_at': '2026-12-25T09:10:00Z',
    'editable_until': left == null
        ? null
        : DateTime.now().toUtc().add(left).toIso8601String(),
    'edited_at': editedAt,
    'edited_by_name': editedAt == null ? null : 'Мадина',
  };

  StoreMessagesPage get page => StoreMessagesPage.fromJson({
    'thread': {
      'id': 1,
      'member_id': 9,
      'peer': {'name': 'Мадина', 'phone': '+992 90 *** 11'},
      'chat_on': chatOn,
    },
    'items': [
      message(1, 'Вопрос', side: 'member'),
      message(2, 'Старый ответ', left: const Duration(hours: -1)),
      message(3, 'Автоответ', auto: true),
      message(4, 'Поздравление', kind: 'card'),
      message(5, text, left: const Duration(hours: 1)),
    ],
  });

  @override
  Future<StoreMessagesPage> messages(int threadId) {
    final waiting = pendingPage;
    pendingPage = null;
    return waiting?.future ?? Future.value(page);
  }

  @override
  Future<StoreMessage> editMessage(int threadId, int messageId, String text) {
    edits.add((messageId, text));
    return (pending = Completer<StoreMessage>()).future;
  }

  void succeed(String value) {
    text = value;
    pending!.complete(
      StoreMessage.fromJson(
        message(
          5,
          value,
          left: const Duration(hours: 1),
          editedAt: '2026-12-25T09:12:30Z',
        ),
      ),
    );
  }
}

Widget _app(StoreChatRepository repo, Widget child) => BlocProvider(
  create: (_) => LanguageCubit(initialLanguageCode: 'ru'),
  child: RepositoryProvider<StoreChatRepository>.value(
    value: repo,
    child: MaterialApp(
      theme: LedgerTheme.light,
      home: Scaffold(body: child),
    ),
  ),
);

void main() {
  testWidgets('chats tab lists threads and switches filters', (tester) async {
    final repo = _FakeChats();
    var unread = -1;
    await tester.pumpWidget(
      _app(
        repo,
        LoyaltyStoreChatsTab(canAct: true, onUnreadChanged: (n) => unread = n),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Мадина'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(unread, 1);

    await tester.tap(find.text('Спорные'));
    await tester.pump();
    await tester.pump();
    expect(repo.filters, ['all', 'dispute']);
    expect(find.text('Нет диалогов с таким отбором'), findsOneWidget);
  });

  testWidgets('chat screen marks read and sends a reply', (tester) async {
    final repo = _FakeChats();
    await tester.pumpWidget(
      _app(
        repo,
        StoreChatScreen(
          repo: repo,
          threadId: 1,
          canAct: true,
          pollInterval: null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Здравствуйте'), findsOneWidget);
    expect(repo.reads, 1);

    await tester.enterText(find.byType(TextField), '  Спасибо!  ');
    await tester.tap(find.byTooltip('Отправить'));
    await tester.pump();
    await tester.pump();

    expect(repo.sent, ['Спасибо!']);
    expect(find.text('Спасибо!'), findsOneWidget);
  });

  testWidgets('closed chat replaces the composer with a banner', (
    tester,
  ) async {
    final repo = _FakeChats(closeOnSend: true);
    await tester.pumpWidget(
      _app(
        repo,
        StoreChatScreen(
          repo: repo,
          threadId: 1,
          canAct: true,
          pollInterval: null,
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    await tester.enterText(find.byType(TextField), 'Привет');
    await tester.tap(find.byTooltip('Отправить'));
    await tester.pump();
    await tester.pump();

    expect(find.textContaining('Чат с этим клиентом выключен'), findsOneWidget);
    expect(find.byTooltip('Отправить'), findsNothing);
  });

  Future<void> openChat(
    WidgetTester tester,
    _EditChats repo, {
    bool canAct = true,
  }) async {
    await tester.pumpWidget(
      _app(
        repo,
        StoreChatScreen(
          repo: repo,
          threadId: 1,
          canAct: canAct,
          pollInterval: null,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final pencil = find.byTooltip('Исправить сообщение');
  final input = find.byKey(const ValueKey('store-chat-input'));
  String inputText(WidgetTester t) =>
      t.widget<TextField>(input).controller!.text;
  IconButton button(WidgetTester t, String tooltip) => t.widget<IconButton>(
    find.ancestor(
      of: find.byTooltip(tooltip),
      matching: find.byType(IconButton),
    ),
  );

  testWidgets('edit is offered only for fresh staff text', (tester) async {
    await openChat(tester, _EditChats());
    expect(pencil, findsOneWidget);
    await openChat(tester, _EditChats(), canAct: false);
    expect(pencil, findsNothing);
  });

  testWidgets('edit is hidden when the chat is off', (tester) async {
    await openChat(tester, _EditChats(chatOn: false));
    expect(find.text('Зказ готов'), findsOneWidget);
    expect(pencil, findsNothing);
  });

  testWidgets('edit replaces the message and restores the draft', (
    tester,
  ) async {
    final repo = _EditChats();
    await openChat(tester, repo);
    await tester.enterText(input, 'Недописанный');
    await tester.tap(pencil);
    await tester.pumpAndSettle();
    expect(find.text('Исправление сообщения'), findsOneWidget);
    expect(inputText(tester), 'Зказ готов');

    await tester.enterText(input, ' Заказ готов ');
    await tester.tap(find.byTooltip('Сохранить исправление'));
    await tester.pump();

    // Пока запрос идёт: ни отмены, ни другого исправления, ни правки текста.
    expect(repo.edits, [(5, 'Заказ готов')]);
    expect(tester.widget<TextField>(input).readOnly, isTrue);
    expect(button(tester, 'Отмена').onPressed, isNull);
    expect(button(tester, 'Исправить сообщение').onPressed, isNull);

    repo.succeed('Заказ готов');
    await tester.pumpAndSettle();
    expect(find.text('Заказ готов'), findsOneWidget);
    expect(find.text('Зказ готов'), findsNothing);
    expect(find.text('Исправление сообщения'), findsNothing);
    expect(inputText(tester), 'Недописанный');

    await tester.tap(find.text('изменено'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('— Мадина'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('cancel and unchanged text restore the draft without a request', (
    tester,
  ) async {
    final repo = _EditChats();
    await openChat(tester, repo);
    await tester.enterText(input, 'Черновик');
    for (final leave in ['Отмена', 'Сохранить исправление']) {
      await tester.tap(pencil);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(leave));
      await tester.pumpAndSettle();
      expect(inputText(tester), 'Черновик');
    }
    expect(repo.edits, isEmpty);
  });

  testWidgets('expired edit keeps the typed text', (tester) async {
    final repo = _EditChats();
    await openChat(tester, repo);
    await tester.tap(pencil);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Новый текст');
    await tester.tap(find.byTooltip('Сохранить исправление'));
    await tester.pump();
    repo.pending!.completeError(
      const RepositoryFailure('Прошло больше 48 часов'),
    );
    await tester.pumpAndSettle();
    expect(find.text('Прошло больше 48 часов'), findsOneWidget);
    expect(inputText(tester), 'Новый текст');
    expect(find.text('Исправление сообщения'), findsOneWidget);
    expect(button(tester, 'Отмена').onPressed, isNotNull);
  });

  testWidgets('feed requested before the edit does not bring old text back', (
    tester,
  ) async {
    final repo = _EditChats();
    await openChat(tester, repo);
    final stale = repo.page;
    final slow = repo.pendingPage = Completer<StoreMessagesPage>();
    await tester.tap(find.byIcon(TablerIcons.refresh));
    await tester.tap(pencil);
    await tester.pump();
    await tester.enterText(input, 'Заказ готов');
    await tester.tap(find.byTooltip('Сохранить исправление'));
    await tester.pump();
    repo.succeed('Заказ готов');
    await tester.pumpAndSettle();
    slow.complete(stale);
    await tester.pumpAndSettle();
    expect(find.text('Заказ готов'), findsOneWidget);
    expect(find.text('Зказ готов'), findsNothing);
  });
}
