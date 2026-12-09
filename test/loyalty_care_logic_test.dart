import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/error/app_failure.dart';
import 'package:payk_ai_cfo_platform/core/localization/catalogs/ru_catalog.dart';
import 'package:payk_ai_cfo_platform/core/localization/catalogs/tg_catalog.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/data/api_loyalty_care_repository.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/data/api_store_chat_repository.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/store_chat_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/presentation/loyalty_birthdays_calendar.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/presentation/loyalty_care_ui.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/presentation/loyalty_gifts.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.body, {this.status = 200, this.bytes});

  final Object? body;
  final int status;
  final List<int>? bytes;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (bytes != null) {
      return ResponseBody.fromBytes(bytes!, status);
    }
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
  group('calendar helpers', () {
    test('month grid starts on Monday with leading blanks', () {
      // 1 декабря 2026 — вторник: одна пустая клетка.
      final grid = monthGrid(2026, 12);
      expect(grid.first, isNull);
      expect(grid[1], 1);
      expect(grid.whereType<int>().length, 31);
      expect(monthGrid(2026, 2).whereType<int>().length, 28);
    });

    test('monthKey and isoDay pad values', () {
      expect(monthKey(DateTime(2026, 3)), '2026-03');
      expect(isoDay(DateTime(2026, 3, 7)), '2026-03-07');
    });

    test('careDate formats dates and tolerates junk', () {
      expect(careDate('2026-12-10'), '10.12.2026');
      expect(careDate(null), '—');
      expect(careDate('not a date'), 'not a date');
    });
  });

  group('models', () {
    test('thread read mark follows member_read_at', () {
      final thread = StoreThread.fromJson({
        'id': 1,
        'peer': {'name': 'A', 'phone': '+992'},
        'member_read_at': '2026-01-01T10:00:00Z',
      });
      final early = StoreMessage.fromJson({
        'id': 1,
        'side': 'staff',
        'created_at': '2026-01-01T09:00:00Z',
      });
      final late = StoreMessage.fromJson({
        'id': 2,
        'side': 'staff',
        'created_at': '2026-01-01T11:00:00Z',
      });
      expect(early.readBy(thread), isTrue);
      expect(late.readBy(thread), isFalse);
    });

    test('messages page append ignores duplicates', () {
      final page = StoreMessagesPage.fromJson({
        'thread': {'id': 1, 'peer': {}},
        'items': [
          {'id': 5, 'created_at': ''},
        ],
      });
      final msg = StoreMessage.fromJson({'id': 5, 'created_at': ''});
      expect(page.append(msg).items, hasLength(1));
      final next = StoreMessage.fromJson({'id': 6, 'created_at': ''});
      expect(page.append(next).items, hasLength(2));
    });

    test('card done button resolves the answer', () {
      final card = StoreCard.fromJson({
        'type': 'bday',
        'kind': 'gift',
        'buttons': [
          {'id': 'ok', 'tj': 'Ҳа', 'ru': 'Да'},
        ],
        'done': {'action': 'ok', 'at': '2026-01-01'},
      })!;
      expect(card.doneButton!.label('tg'), 'Ҳа');
    });

    test('raffle winner needs check only with id and status check', () {
      final w = RaffleWinner.fromJson({
        'id': 3,
        'place': 1,
        'status': 'check',
        'bills': [
          {
            'id': 1,
            'ext_id': 'A1',
            'amount': '10,5',
            'codes': ['X'],
          },
        ],
      });
      expect(w.needsCheck, isTrue);
      expect(w.bills.single.amount, 10.5);
      expect(RaffleWinner.fromJson({'place': 1}).needsCheck, isFalse);
    });

    test('config change values render compactly', () {
      expect(LoyaltyConfigChange.show(null), '—');
      expect(LoyaltyConfigChange.show(true), '✓');
      expect(LoyaltyConfigChange.show([1, 2]), '[1, 2]');
      expect(LoyaltyConfigChange.show({'a': 1}), '{a: 1}');
    });

    test('forecast drops zero counts', () {
      final f = LoyaltyForecast.fromJson({
        'counts': {'bday': 2, 'expiry': 0},
        'items': [
          {
            'member': {'id': 1, 'name': 'A', 'telegram': true},
            'kind': 'bday',
            'text': 'hi',
          },
        ],
      });
      expect(f.counts, {'bday': 2});
      expect(f.items.single.telegram, isTrue);
    });
  });

  group('repository behaviour', () {
    test(
      'personal gift pick 409 keeps server code for the POS block',
      () async {
        final a = _Adapter({
          'detail': {'code': 'picked', 'message': 'Уже выдан'},
        }, status: 409);
        try {
          await ApiLoyaltyCareRepository(dio: _dio(a)).pickPersonalGift(7);
          fail('should throw');
        } on AppFailure catch (e) {
          expect(e.translationKey, 'Уже выдан');
          expect(personalGiftClosedState(e), 'picked');
        }
      },
    );

    test('doc photo maps 410 and 503 to typed errors', () async {
      for (final entry in {
        410: DocPhotoError.purged,
        503: DocPhotoError.noKey,
      }.entries) {
        final a = _Adapter({'detail': 'x'}, status: entry.key);
        await expectLater(
          ApiLoyaltyCareRepository(dio: _dio(a)).docCheckPhoto(1),
          throwsA(
            isA<DocPhotoException>().having((e) => e.kind, 'kind', entry.value),
          ),
        );
      }
    });

    test('doc photo returns bytes', () async {
      final a = _Adapter(null, bytes: [1, 2, 3]);
      final bytes = await ApiLoyaltyCareRepository(
        dio: _dio(a),
      ).docCheckPhoto(1);
      expect(bytes, [1, 2, 3]);
      expect(a.requests.single.path, '/loyalty/doc-checks/1/photo');
    });

    test('decide sends only filled fields', () async {
      final a = _Adapter({'id': 4, 'status': 'verified', 'actions': []});
      final view = await ApiLoyaltyCareRepository(
        dio: _dio(a),
      ).decideDocCheck(4, action: 'confirm', birthDate: '2000-01-31');
      expect(a.requests.single.path, '/loyalty/doc-checks/4/decide');
      expect(a.requests.single.data, {
        'action': 'confirm',
        'birth_date': '2000-01-31',
      });
      expect(view.actions, isEmpty);
    });

    test('gift endpoints use web paths and bodies', () async {
      final a = _Adapter({
        'gift': {'id': 9, 'status': 'used'},
        'hint': 'Добавьте торт',
        'preview': {'id': 2},
      });
      final repo = ApiLoyaltyCareRepository(dio: _dio(a));
      final res = await repo.giveGiftItem(2, orderSum: 450, checkNo: ' 77 ');
      expect(a.requests.last.path, '/loyalty/pos/previews/2/gift-item');
      expect(a.requests.last.data, {'order_sum': 450.0, 'check_no': '77'});
      expect(res.giftId, 9);
      await repo.undoGiftItem(9);
      expect(a.requests.last.path, '/loyalty/gifts/9/undo-item');
      await repo.applyGift(2, apply: true);
      expect(a.requests.last.path, '/loyalty/pos/previews/2/gift');
      expect(a.requests.last.data, {'apply': true});
    });

    test('short searches do not hit the network', () async {
      final a = _Adapter(const []);
      final repo = ApiLoyaltyCareRepository(dio: _dio(a));
      expect(await repo.searchRaffleStaff('a'), isEmpty);
      expect(await repo.searchPersonalGiftProducts(' b '), isEmpty);
      expect(a.requests, isEmpty);
    });

    test('raffle issues and winner decisions', () async {
      final a = _Adapter({'items': [], 'more': false, 'id': 1, 'winners': []});
      final repo = ApiLoyaltyCareRepository(dio: _dio(a));
      await repo.raffleIssues(1, q: ' ', state: 'retry', beforeId: 10);
      expect(a.requests.last.queryParameters, {
        'limit': 50,
        'state': 'retry',
        'before_id': 10,
      });
      await repo.rejectRaffleWinner(1, 2, reason: ' staff ');
      expect(a.requests.last.path, '/loyalty/raffles/1/winners/2/reject');
      expect(a.requests.last.data, {'reason': 'staff'});
      await repo.confirmRaffleWinner(1, 2);
      expect(a.requests.last.path, '/loyalty/raffles/1/winners/2/confirm');
      await repo.backfillRaffle(1, apply: false);
      expect(a.requests.last.data, {'apply': false});
    });

    test('member phone, card, forecast and config diff', () async {
      final a = _Adapter({
        'phone': '+992900000001',
        'changes': [
          {'path': 'rates.SM', 'old': 1, 'new': 2},
        ],
        'totals': {'sum': 10, 'bills': 2},
      });
      final repo = ApiLoyaltyCareRepository(dio: _dio(a));
      expect(await repo.revealPhone(5, purpose: 'call'), '+992900000001');
      expect(a.requests.last.data, {'purpose': 'call'});
      final card = await repo.memberCard(5);
      expect(card.bills, 2);
      expect(card.favGroups, isNull);
      final diff = await repo.configDiff(3, against: 2);
      expect(a.requests.last.queryParameters, {'against': 2});
      expect(diff.single.path, 'rates.SM');
    });

    test('chat settings send null for default auto replies', () async {
      final a = _Adapter({'hours_from': '09:00', 'hours_to': '21:00'});
      await ApiStoreChatRepository(dio: _dio(a)).saveSettings(
        hoursFrom: '09:00',
        hoursTo: '21:00',
        autoReplyTj: '  ',
        autoReplyRu: 'Мы откроемся утром',
        signatureTj: 'Мағоза',
        signatureRu: 'Магазин',
      );
      final data = a.requests.single.data as Map;
      expect(data['auto_reply_tj'], isNull);
      expect(data['auto_reply_ru'], 'Мы откроемся утром');
      expect(a.requests.single.method, 'PUT');
    });
  });

  test('new loyalty keys exist in both catalogs', () {
    final ru = kRussianCatalog.keys.where(
      (k) =>
          k.startsWith('loyalty_chat_') ||
          k.startsWith('loyalty_doc_') ||
          k.startsWith('loyalty_pgift_') ||
          k.startsWith('loyalty_bd_') ||
          k.startsWith('loyalty_raffle_staff'),
    );
    expect(ru, isNotEmpty);
    for (final k in ru) {
      expect(kTajikCatalog.containsKey(k), isTrue, reason: k);
    }
  });
}
