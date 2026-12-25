import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/data/api_loyalty_care_repository.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/data/api_store_chat_repository.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/store_chat_models.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, {this.status = 200});

  final Object body;
  final int status;
  RequestOptions? last;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_Adapter a) =>
    Dio(BaseOptions(baseUrl: 'https://example.test/api'))
      ..httpClientAdapter = a;

void main() {
  test('store chats: filter query and newest thread first', () async {
    final a = _Adapter([
      {
        'id': 1,
        'peer': {'name': 'A', 'phone': '+992***'},
        'last_at': '2026-01-01T10:00:00Z',
      },
      {
        'id': 2,
        'peer': {'name': 'B', 'phone': null},
        'last_at': '2026-01-02T10:00:00Z',
        'label': 'bday',
      },
    ]);
    final threads = await ApiStoreChatRepository(dio: _dio(a)).threads('mine');
    expect(a.last!.path, '/store-chats');
    expect(a.last!.queryParameters['filter'], 'mine');
    expect(threads.map((t) => t.id), [2, 1]);
    expect(threads.first.gone, isTrue);
    expect(threads.first.label, 'bday');
  });

  test(
    'store chat send maps 409 chat_off to StoreChatClosedException',
    () async {
      final a = _Adapter({
        'detail': {'code': 'chat_off', 'message': 'Чат выключен'},
      }, status: 409);
      await expectLater(
        ApiStoreChatRepository(dio: _dio(a)).send(5, ' hi '),
        throwsA(isA<StoreChatClosedException>()),
      );
    },
  );

  test('store chat edit PATCHes the message and parses new fields', () async {
    final a = _Adapter({
      'id': 120,
      'thread_id': 5,
      'side': 'staff',
      'kind': 'text',
      'text': 'Заказ готов',
      'created_at': '2026-12-25T09:10:00+00:00',
      'editable_until': '2026-12-27T09:10:00+00:00',
      'edited_at': '2026-12-25T09:12:30+00:00',
      'edited_by_name': 'Мадина',
    });
    final m = await ApiStoreChatRepository(
      dio: _dio(a),
    ).editMessage(5, 120, ' Заказ готов ');
    expect(a.last!.method, 'PATCH');
    expect(a.last!.path, '/store-chats/5/messages/120');
    expect(a.last!.data, {'text': 'Заказ готов'});
    expect(m.editedByName, 'Мадина');
    expect(m.canEditAt(DateTime.utc(2026, 12, 27, 9, 9)), isTrue);
    expect(m.canEditAt(DateTime.utc(2026, 12, 27, 9, 10)), isFalse);
  });

  test('store chat edit errors keep the server message', () async {
    Future<StoreMessage> edit(String code, String message) =>
        ApiStoreChatRepository(
          dio: _dio(
            _Adapter({
              'detail': {'code': code, 'message': message},
            }, status: 409),
          ),
        ).editMessage(5, 120, 'x');
    await expectLater(
      edit('edit_expired', 'Прошло больше 48 часов'),
      throwsA(
        predicate((e) => e.toString().contains('Прошло больше 48 часов')),
      ),
    );
    await expectLater(
      edit('member_deleted', 'Клиент удалил аккаунт'),
      throwsA(isA<StoreChatClosedException>()),
    );
  });

  test('preview parses gift and personal gift blocks', () {
    final p = LoyaltyPreview.fromJson({
      'id': 9,
      'gift': {'coupon_id': 3, 'here': true, 'type': 'item', 'name_ru': 'Торт'},
      'personal_gift': {
        'id': 4,
        'name': 'Футболка',
        'state': 'ready',
        'text': 'Выдать?',
      },
    });
    expect(p.gift!.isItem, isTrue);
    expect(p.gift!.name('ru'), 'Торт');
    expect(p.personalGift!.ready, isTrue);
  });

  test('birthday calendar posts month and parses day counts', () async {
    final a = _Adapter({
      'month': '2026-12',
      'total': 3,
      'max': 2,
      'days': {'10': 2, '11': 1, 'x': 5},
    });
    final cal = await ApiLoyaltyCareRepository(
      dio: _dio(a),
    ).birthdayCalendar(month: '2026-12', fmt: 'SM');
    expect(a.last!.path, '/loyalty/birthdays/calendar');
    expect(a.last!.queryParameters, {'month': '2026-12', 'fmt': 'SM'});
    expect(cal.countOn(10), 2);
    expect(cal.days.length, 2);
  });

  test('doc checkers PUT dedupes user ids', () async {
    final a = _Adapter({
      'items': [
        {'user_id': 7, 'name': 'X', 'role': 'manager', 'checked': true},
      ],
    });
    final items = await ApiLoyaltyCareRepository(
      dio: _dio(a),
    ).saveDocCheckers([7, 7]);
    expect(a.last!.method, 'PUT');
    expect(a.last!.data, {
      'user_ids': [7],
    });
    expect(items.single.checked, isTrue);
  });

  test('helpers: file url and chat hours', () {
    expect(
      resolveJobFileUrl('/api/jobs-files/1', 'https://h.test/api'),
      'https://h.test/api/jobs-files/1',
    );
    expect(validChatHours('09:00', '21:00'), isTrue);
    expect(validChatHours('21:00', '09:00'), isFalse);
  });
}
