import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/features/integrations/bloc/integrations_bloc.dart';
import 'package:payk_ai_cfo_platform/features/integrations/bloc/integrations_event.dart';
import 'package:payk_ai_cfo_platform/features/integrations/bloc/integrations_state.dart';
import 'package:payk_ai_cfo_platform/features/integrations/domain/integrations_models.dart';
import 'package:payk_ai_cfo_platform/features/integrations/domain/integrations_repository.dart';

class MockIntegrationsTestRepository implements IntegrationsRepository {
  bool shouldFail = false;
  Completer<void>? loadGate;
  int statusReads = 0;
  int logReads = 0;

  @override
  Future<List<IntegrationInfo>> getIntegrationsStatus({
    bool forceRefresh = false,
  }) async {
    statusReads++;
    if (shouldFail) throw Exception('Status failed');
    final gate = loadGate;
    if (gate != null) await gate.future;
    return [
      const IntegrationInfo(
        system: '1c',
        name: '1C Integration',
        available: true,
        canSync: true,
      ),
    ];
  }

  @override
  Future<List<SyncLog>> getSyncLogs({bool forceRefresh = false}) async {
    logReads++;
    if (shouldFail) throw Exception('Logs failed');
    final gate = loadGate;
    if (gate != null) await gate.future;
    return [
      SyncLog(
        id: '1',
        system: '1c',
        direction: 'inflow',
        success: true,
        records: 5,
        createdAt: DateTime.now(),
      ),
    ];
  }

  @override
  Future<SyncResult> triggerSync(String system) async {
    if (shouldFail) throw Exception('Sync trigger failed');
    return SyncResult(
      system: system,
      success: true,
      records: 5,
      message: 'Sync done',
    );
  }

  @override
  Future<SmsTestResult> testSms(String phone) async {
    if (shouldFail) throw Exception('Sms failed');
    return SmsTestResult(ok: true, phone: phone);
  }

  @override
  Future<SmsLogPage> getSmsLog({
    String? q,
    bool failedOnly = false,
    int? beforeId,
    int limit = 50,
  }) async {
    if (shouldFail) throw Exception('Sms log failed');
    return const SmsLogPage(
      items: [],
      more: false,
      summary: SmsLogSummary(total: 0, delivered: 0, failed: 0, pending: 0),
    );
  }

  @override
  Future<AiProbeResult> testAi() async {
    if (shouldFail) throw Exception('Ai failed');
    return const AiProbeResult(ok: true, model: 'claude-3-5-sonnet');
  }

  @override
  Future<TelegramLinkInfo> getTelegramLink() async {
    if (shouldFail) throw Exception('Telegram failed');
    return const TelegramLinkInfo(
      url: 'https://t.me/test_bot',
      appUrl: 'tg://resolve?domain=test_bot',
      token: '123',
      connected: false,
      available: true,
    );
  }
}

void main() {
  group('IntegrationsBloc Unit Tests', () {
    late MockIntegrationsTestRepository repository;
    late IntegrationsBloc bloc;

    setUp(() {
      repository = MockIntegrationsTestRepository();
      bloc = IntegrationsBloc(repository);
    });

    tearDown(() {
      bloc.close();
    });

    test('Initial state is empty IntegrationsState', () {
      expect(bloc.state.integrations, isEmpty);
      expect(bloc.state.logs, isEmpty);
      expect(bloc.state.isLoading, false);
    });

    test(
      'LoadIntegrationsData emits loading state and populated lists',
      () async {
        final expected = [
          isA<IntegrationsState>().having((s) => s.isLoading, 'loading', true),
          isA<IntegrationsState>()
              .having((s) => s.isLoading, 'loading', false)
              .having(
                (s) => s.integrations.first.name,
                'first integration name',
                '1C Integration',
              )
              .having(
                (s) => s.logs.first.records,
                'first log records count',
                5,
              ),
        ];

        expectLater(bloc.stream, emitsInOrder(expected));
        bloc.add(LoadIntegrationsData());
      },
    );

    test('TriggerSyncRequested fires sync and reloads logs', () async {
      final expected = [
        isA<IntegrationsState>().having((s) => s.isSyncing, 'isSyncing', true),
        isA<IntegrationsState>()
            .having((s) => s.isSyncing, 'isSyncing', false)
            .having((s) => s.syncMessage, 'sync message', 'Sync done'),
      ];

      expectLater(bloc.stream, emitsInOrder(expected));
      bloc.add(const TriggerSyncRequested('1c'));
    });
    test('reload during initial load shares the pending request', () async {
      final gate = Completer<void>();
      repository.loadGate = gate;
      bloc.add(const LoadIntegrationsData());

      await Future<void>.delayed(const Duration(milliseconds: 20));
      var completed = false;
      final first = bloc.reload();
      final second = bloc.reload();
      expect(identical(first, second), true);
      first.then((_) => completed = true);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(repository.statusReads, 1);
      expect(repository.logReads, 1);
      expect(completed, false);

      gate.complete();
      await Future.wait<void>([first, second]);

      expect(completed, true);
      expect(bloc.state.integrations, isNotEmpty);
      expect(bloc.state.logs, isNotEmpty);
    });

    test('TestSmsRequested tests SMS delivery', () async {
      final expected = [
        isA<IntegrationsState>().having(
          (s) => s.isTestingSms,
          'isTestingSms',
          true,
        ),
        isA<IntegrationsState>()
            .having((s) => s.isTestingSms, 'isTestingSms', false)
            .having((s) => s.smsResult?.ok, 'sms ok', true),
      ];

      expectLater(bloc.stream, emitsInOrder(expected));
      bloc.add(const TestSmsRequested('992900000000'));
    });

    test('TestAiRequested tests AI model diagnostics', () async {
      final expected = [
        isA<IntegrationsState>().having(
          (s) => s.isTestingAi,
          'isTestingAi',
          true,
        ),
        isA<IntegrationsState>()
            .having((s) => s.isTestingAi, 'isTestingAi', false)
            .having((s) => s.aiResult?.model, 'model', 'claude-3-5-sonnet'),
      ];

      expectLater(bloc.stream, emitsInOrder(expected));
      bloc.add(const TestAiRequested());
    });

    test('LoadTelegramLinkRequested fetches telegram bot link', () async {
      final expected = [
        isA<IntegrationsState>().having(
          (s) => s.isLoadingTelegramLink,
          'isLoadingTelegramLink',
          true,
        ),
        isA<IntegrationsState>()
            .having(
              (s) => s.isLoadingTelegramLink,
              'isLoadingTelegramLink',
              false,
            )
            .having((s) => s.telegramLink?.token, 'token', '123'),
      ];

      expectLater(bloc.stream, emitsInOrder(expected));
      bloc.add(const LoadTelegramLinkRequested());
    });
  });

  group('SMS log models and helpers', () {
    test('normalizeSmsTestPhone accepts 9-digit and 992 12-digit numbers', () {
      expect(normalizeSmsTestPhone('90 111 22 33'), '+992901112233');
      expect(normalizeSmsTestPhone('+992 (90) 111-22-33'), '+992901112233');
      expect(normalizeSmsTestPhone('992901112233'), '+992901112233');
      expect(normalizeSmsTestPhone('12345'), isNull);
      expect(normalizeSmsTestPhone('+79991112233'), isNull);
    });

    test('formatSmsPhone formats Tajik numbers and preserves others', () {
      expect(formatSmsPhone('+992901112233'), '+992 90 111 22 33');
      expect(formatSmsPhone('+79991112233'), '+79991112233');
    });

    test('parseSmsServerTime treats bare timestamps as UTC', () {
      final bare = parseSmsServerTime('2026-11-28T05:10:00');
      final zoned = parseSmsServerTime('2026-11-28T05:10:00Z');
      expect(bare, isNotNull);
      expect(bare!.isUtc, isTrue);
      expect(bare, zoned);
    });

    test('SmsLogPage.fromJson parses summary, items, delivered and stale', () {
      final now = DateTime.utc(2026, 11, 28, 10, 40, 0);
      final page = SmsLogPage.fromJson({
        'more': true,
        'keep_days': 90,
        'summary': {'total': 10, 'delivered': 7, 'failed': 2, 'pending': 1},
        'items': [
          {
            'id': 42,
            'at': '2026-11-28T10:00:00',
            'kind': 'loyalty_code',
            'kind_label': 'Код входа «ПАЙК»',
            'phone': '+992901112233',
            'status': 'SENT',
            'status_label': 'Отправлено оператору',
            'failed': false,
            'final': false,
            'operator': 'Tcell',
            'parts': 1,
            'error': null,
            'status_at': null,
          },
          {
            'id': 41,
            'at': '2026-11-28T10:25:00Z',
            'kind': 'test',
            'kind_label': 'Пробная SMS',
            'phone': '+992935001122',
            'status': 'DELIVERED',
            'status_label': 'Доставлено',
            'failed': false,
            'final': true,
            'operator': 'Megafon',
            'parts': 1,
            'error': null,
            'status_at': '2026-11-28T10:25:08Z',
          },
        ],
      });

      expect(page.more, isTrue);
      expect(page.keepDays, 90);
      expect(page.summary.total, 10);
      expect(page.summary.delivered, 7);
      expect(page.summary.failed, 2);
      expect(page.summary.pending, 1);
      expect(page.items, hasLength(2));

      final pending = page.items[0];
      expect(pending.isDelivered, isFalse);
      expect(pending.isStale(now: now), isTrue);
      expect(
        pending.isStale(now: DateTime.utc(2026, 11, 28, 10, 20, 0)),
        isFalse,
      );

      final delivered = page.items[1];
      expect(delivered.isDelivered, isTrue);
      expect(delivered.isStale(now: now), isFalse);
      expect(delivered.statusAt, DateTime.utc(2026, 11, 28, 10, 25, 8));
    });

    test('SmsTestResult.fromJson captures id, status, reason, and detail', () {
      final ok = SmsTestResult.fromJson({
        'ok': true,
        'id': 'pm-1',
        'status': 'SERVICE_ACCEPTED',
      }, '+992901112233');
      expect(ok.ok, isTrue);
      expect(ok.id, 'pm-1');
      expect(ok.status, 'SERVICE_ACCEPTED');

      final rejected = SmsTestResult.fromJson({
        'ok': false,
        'reason': 'not_configured',
        'detail': 'missing key',
      }, '+992901112233');
      expect(rejected.ok, isFalse);
      expect(rejected.reason, 'not_configured');
      expect(rejected.detail, 'missing key');
    });
  });
}
