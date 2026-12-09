import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
