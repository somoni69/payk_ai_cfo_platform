import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/error/app_failure.dart';
import 'package:payk_ai_cfo_platform/features/greetings/data/api_greetings_repository.dart';
import 'package:payk_ai_cfo_platform/features/greetings/domain/greetings_models.dart';
import 'package:payk_ai_cfo_platform/features/greetings/domain/greetings_repository.dart';
import 'package:payk_ai_cfo_platform/features/jobs/data/api_jobs_repository.dart';
import 'package:payk_ai_cfo_platform/features/jobs/domain/jobs_models.dart';

/// Записывает запросы и отвечает тем, что вернул [handler]:
/// `(status, body)`; body — JSON-объект или байты.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);

  final (int, Object?) Function(RequestOptions options) handler;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = handler(options);
    if (body is List<int>) {
      return ResponseBody.fromBytes(body, status);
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

Dio _dio(_Adapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.example.test/api'));
  dio.httpClientAdapter = adapter;
  return dio;
}

Map<String, dynamic> _vacancy({
  int id = 5,
  String status = 'published',
  Map<String, dynamic>? pending,
}) => {
  'id': id,
  'store_id': 2,
  'title': 'Кассир',
  'status': status,
  'category': 'cashier',
  'salary_kind': 'range',
  'salary_from': 3000,
  'salary_to': 4000,
  'salary_text': '3 000 – 4 000 смн',
  'perks': ['food'],
  'duties': ['Касса'],
  'places': 2,
  'publish_days': 30,
  'show_phone': false,
  'pending': pending,
  'pending_at': pending == null ? null : '2026-12-01T10:00:00Z',
  'company': {'store_id': 2, 'name': 'MSX', 'verified': true},
  'stats': {'views': 10, 'applications': 3, 'hires': 1},
};

void main() {
  group('ApiJobsRepository', () {
    test('parses vacancies and posts the action to /{id}/{action}', () async {
      final adapter = _Adapter((o) {
        if (o.method == 'GET') return (200, [_vacancy()]);
        return (200, _vacancy(status: 'paused'));
      });
      final repo = ApiJobsRepository(dio: _dio(adapter));

      final list = await repo.vacancies();
      expect(list.single.title, 'Кассир');
      expect(list.single.stats.applications, 3);
      expect(list.single.companyName, 'MSX');

      final paused = await repo.vacancyAction(5, VacancyAction.pause);
      expect(adapter.requests.last.path, '/hr/vacancies/5/pause');
      expect(adapter.requests.last.method, 'POST');
      expect(paused.status, 'paused');
    });

    test('promo, block/unblock and unread use the web contract', () async {
      final adapter = _Adapter((o) {
        if (o.path.endsWith('/unread')) return (200, {'unread': 4});
        return (200, <String, dynamic>{});
      });
      final repo = ApiJobsRepository(dio: _dio(adapter));

      await repo.requestPromo(5, kind: 'pin', days: 7);
      expect(adapter.requests.last.path, '/hr/vacancies/5/promo');
      expect(adapter.requests.last.data, {'kind': 'pin', 'days': 7});

      await repo.blockMember(9, blocked: true);
      expect(adapter.requests.last.method, 'PUT');
      expect(adapter.requests.last.path, '/hr/job-blocks/9');
      await repo.blockMember(9, blocked: false);
      expect(adapter.requests.last.method, 'DELETE');

      expect(await repo.chatsUnread(), 4);
    });

    test('messages page, file summary and server error message', () async {
      final adapter = _Adapter((o) {
        if (o.path.endsWith('/messages')) {
          return (
            200,
            {
              'thread': {
                'id': 3,
                'vacancy_id': 5,
                'vacancy_title': 'Кассир',
                'member_id': 11,
                'peer': {'name': 'Али', 'phone': null},
                'staff_unread': 2,
                'blocked': false,
              },
              'items': [
                {
                  'id': 1,
                  'thread_id': 3,
                  'side': 'member',
                  'kind': 'file',
                  'text': null,
                  'file': {
                    'id': 77,
                    'name': 'cv.pdf',
                    'kind': 'file',
                    'url': '/api/jobs-files/77?sig=x',
                  },
                  'created_at': '2026-12-01T10:00:00Z',
                },
              ],
              'quick': ['come_interview'],
            },
          );
        }
        if (o.path.endsWith('/summary')) {
          return (200, {'summary': null, 'reason': 'image'});
        }
        return (
          409,
          {
            'detail': {
              'code': 'not_verified',
              'message': 'Компания не подтверждена',
            },
          },
        );
      });
      final repo = ApiJobsRepository(dio: _dio(adapter));

      final page = await repo.messages(3);
      expect(page.thread.peerName, 'Али');
      expect(page.thread.staffUnread, 2);
      expect(page.items.single.file?.id, 77);
      expect(page.quick, ['come_interview']);

      final summary = await repo.fileSummary(77);
      expect(summary.summary, isNull);
      expect(summary.reason, 'image');

      await expectLater(
        repo.vacancyAction(5, VacancyAction.submit),
        throwsA(
          isA<RepositoryFailure>().having(
            (f) => f.translationKey,
            'message',
            'Компания не подтверждена',
          ),
        ),
      );
    });

    test('rejects non-positive ids before the request', () async {
      final adapter = _Adapter((_) => (200, <String, dynamic>{}));
      final repo = ApiJobsRepository(dio: _dio(adapter));
      await expectLater(repo.readChat(0), throwsA(isA<RepositoryFailure>()));
      expect(adapter.requests, isEmpty);
    });

    test('job file url resolves against the API origin', () {
      expect(
        resolveJobFileUrl('https://api.example.test/api', '/api/jobs-files/1'),
        'https://api.example.test/api/jobs-files/1',
      );
      expect(
        resolveJobFileUrl('https://a.test/api', 'https://cdn.test/f'),
        'https://cdn.test/f',
      );
    });
  });

  group('ApiNetworkJobsRepository', () {
    test('queue diff, reject reason and metrics days', () async {
      final adapter = _Adapter((o) {
        if (o.path == '/network/jobs/queue') {
          return (
            200,
            [
              {
                ..._vacancy(),
                'kind': 'edit',
                'store': 'MSX Алмоси',
                'overdue': true,
                'since': '2026-12-01T10:00:00Z',
                'diff': {
                  'salary_from': [3000, 3500],
                  'perks': [
                    <String>[],
                    ['food'],
                  ],
                },
              },
            ],
          );
        }
        if (o.path == '/network/jobs/metrics') {
          return (
            200,
            {
              'days': 30,
              'opens_by_day': [
                {'day': '2026-12-01', 'members': 4},
                {'day': '2026-12-02', 'members': 6},
              ],
              'apps_per_vacancy': {'avg': 2.5, 'items': []},
              'answered_48h_share': 0.75,
              'hires': 3,
              'time_to_first_vacancy': [],
            },
          );
        }
        return (200, <String, dynamic>{});
      });
      final repo = ApiNetworkJobsRepository(dio: _dio(adapter));

      final queue = await repo.queue();
      expect(queue.single.kind, 'edit');
      expect(queue.single.overdue, isTrue);
      expect(queue.single.diff['salary_from'], (3000, 3500));

      await repo.reject(5, 'Чужой номер');
      expect(adapter.requests.last.path, '/network/jobs/vacancies/5/reject');
      expect(adapter.requests.last.data, {'reason': 'Чужой номер'});

      final metrics = await repo.metrics(days: 30);
      expect(adapter.requests.last.queryParameters, {'days': 30});
      expect(metrics.opensTotal, 10);
      expect(metrics.answered48hShare, 0.75);

      await repo.patchPartner(2, blocked: true, blockedReason: 'Спам');
      expect(adapter.requests.last.data, {
        'blocked': true,
        'blocked_reason': 'Спам',
      });
    });
  });

  group('jobs models', () {
    test('actions follow the web status matrix', () {
      expect(vacancyActionsFor('draft'), [
        VacancyAction.submit,
        VacancyAction.close,
      ]);
      expect(vacancyActionsFor('published'), [
        VacancyAction.extend,
        VacancyAction.pause,
        VacancyAction.close,
      ]);
      expect(vacancyActionsFor('paused'), [
        VacancyAction.extend,
        VacancyAction.resume,
        VacancyAction.close,
      ]);
      expect(vacancyActionsFor('closed'), isEmpty);
      expect(vacancyEditable('hidden'), isFalse);
      expect(vacancyPromotable('published'), isTrue);
    });

    test('form input prefers the pending edit and keeps every field', () {
      final v = Vacancy.fromJson(
        _vacancy(pending: {'title': 'Старший кассир', 'salary_from': 5000}),
      );
      final input = v.toInput();
      expect(input['title'], 'Старший кассир');
      expect(input['salary_from'], 5000);
      expect(input['salary_to'], 4000);
      expect(input['show_phone'], isFalse);
      expect(input.keys, containsAll(emptyVacancyInput().keys));
      expect(input.containsKey('stats'), isFalse);
    });
  });

  group('ApiGreetingsRepository', () {
    test('saves switches and maps bad_phone to a catalog key', () async {
      final adapter = _Adapter((o) {
        if (o.method == 'PUT' &&
            (o.data as Map)['test_phones'].toString().contains('123')) {
          return (
            422,
            {
              'detail': {'code': 'bad_phone', 'message': 'bad'},
            },
          );
        }
        return (
          200,
          {
            'chat_live': true,
            'bday_live': false,
            'live_at': null,
            'test_phones': ['+992938305001'],
            'doc_key_ready': false,
          },
        );
      });
      final repo = ApiGreetingsRepository(dio: _dio(adapter));

      final res = await repo.saveBirthday(
        chatLive: true,
        bdayLive: false,
        testPhones: ['93 830 50 01'],
      );
      expect(adapter.requests.last.data, {
        'chat_live': true,
        'bday_live': false,
        'test_phones': ['93 830 50 01'],
      });
      expect(res.testPhones, ['+992938305001']);
      expect(res.docKeyReady, isFalse);

      await expectLater(
        repo.saveBirthday(chatLive: true, bdayLive: false, testPhones: ['123']),
        throwsA(
          isA<RepositoryFailure>().having(
            (f) => f.translationKey,
            'key',
            'greetings_phones_bad_short',
          ),
        ),
      );
    });

    test('doc check list, decide body and photo problems', () async {
      final adapter = _Adapter((o) {
        if (o.path == '/network/doc-checks') {
          return (
            200,
            {
              'items': [
                {
                  'id': 8,
                  'store_name': 'MSX',
                  'status': 'foreign',
                  'disputed': true,
                  'member': {'id': 1, 'name': 'Нигора'},
                  'attempt': 2,
                },
              ],
              'counts': {'disputed': 1},
            },
          );
        }
        if (o.path.endsWith('/photo')) return (410, <String, dynamic>{});
        return (
          200,
          {
            'id': 8,
            'status': 'verified',
            'member_id': 1,
            'profile': {
              'first_name': 'Нигора',
              'last_name': 'Р.',
              'birth_date': '1990-01-02',
              'dob_verified': true,
            },
            'actions': <String>[],
            'photo': true,
            'attempts': [],
          },
        );
      });
      final repo = ApiGreetingsRepository(dio: _dio(adapter));

      final list = await repo.docChecks('disputed');
      expect(adapter.requests.last.queryParameters, {'status': 'disputed'});
      expect(list.items.single.memberName, 'Нигора');
      expect(list.counts.disputed, 1);

      final view = await repo.decideDocCheck(
        8,
        action: 'confirm',
        birthDate: '1990-01-02',
      );
      expect(adapter.requests.last.path, '/network/doc-checks/8/decide');
      expect(adapter.requests.last.data, {
        'action': 'confirm',
        'birth_date': '1990-01-02',
      });
      expect(view.profileName, 'Нигора Р.');
      expect(view.dobVerified, isTrue);

      await expectLater(
        repo.docCheckPhoto(8),
        throwsA(
          isA<DocPhotoException>().having(
            (e) => e.problem,
            'problem',
            DocPhotoProblem.purged,
          ),
        ),
      );
    });

    test('bday input keeps the other switches', () {
      const s = BdaySwitch(chatLive: true, bdayLive: true, testPhones: ['1']);
      expect(s.toInput(chatLive: false, bdayLive: false), {
        'chat_live': false,
        'bday_live': false,
        'test_phones': ['1'],
      });
    });
  });
}
