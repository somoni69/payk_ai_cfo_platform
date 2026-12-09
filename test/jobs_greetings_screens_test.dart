import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payk_ai_cfo_platform/core/localization/catalogs/ru_catalog.dart';
import 'package:payk_ai_cfo_platform/core/localization/catalogs/tg_catalog.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_state.dart';
import 'package:payk_ai_cfo_platform/features/auth/domain/app_access.dart';
import 'package:payk_ai_cfo_platform/features/greetings/domain/greetings_models.dart';
import 'package:payk_ai_cfo_platform/features/greetings/domain/greetings_repository.dart';
import 'package:payk_ai_cfo_platform/features/greetings/presentation/greetings_owner_screen.dart';
import 'package:payk_ai_cfo_platform/features/jobs/domain/jobs_models.dart';
import 'package:payk_ai_cfo_platform/features/jobs/domain/jobs_repository.dart';
import 'package:payk_ai_cfo_platform/features/jobs/presentation/jobs_owner_screen.dart';
import 'package:payk_ai_cfo_platform/features/jobs/presentation/vacancy_form.dart';
import 'package:payk_ai_cfo_platform/features/meta/domain/meta_models.dart';
import 'package:payk_ai_cfo_platform/features/meta/presentation/meta_stage_goal_sheets.dart';

class _FakeGreetings implements GreetingsRepository {
  BdaySwitch state = const BdaySwitch(
    chatLive: true,
    bdayLive: false,
    testPhones: ['+992938305001'],
    docKeyReady: false,
  );
  final saved = <Map<String, Object?>>[];

  @override
  Future<BdaySwitch> birthday() async => state;

  @override
  Future<BdaySwitch> saveBirthday({
    required bool chatLive,
    required bool bdayLive,
    required List<String> testPhones,
  }) async {
    saved.add({
      'chat_live': chatLive,
      'bday_live': bdayLive,
      'test_phones': testPhones,
    });
    state = BdaySwitch(
      chatLive: chatLive,
      bdayLive: bdayLive,
      testPhones: testPhones,
    );
    return state;
  }

  @override
  Future<DocCheckList> docChecks(String status) async => const DocCheckList(
    items: [
      DocCheckRow(
        id: 4,
        storeName: 'MSX',
        status: 'duplicate',
        memberName: 'Нигора',
        disputed: true,
      ),
    ],
    counts: DocCheckCounts(disputed: 1),
  );

  @override
  Future<DocCheckView> docCheck(int id) async =>
      DocCheckView(id: id, status: 'duplicate', memberId: 1);

  @override
  Future<Uint8List> docCheckPhoto(int id) async =>
      throw const DocPhotoException(DocPhotoProblem.noKey);

  @override
  Future<DocCheckView> decideDocCheck(
    int id, {
    required String action,
    String? birthDate,
    String? reason,
  }) async => DocCheckView(id: id, status: 'verified', memberId: 1);
}

class _FakeNetworkJobs implements NetworkJobsRepository {
  final approved = <int>[];
  var settingsState = const JobsSettings(jobsEnabled: false);

  @override
  Future<JobsSettings> settings() async => settingsState;

  @override
  Future<JobsSettings> saveSettings({
    required bool jobsEnabled,
    required String promoPrices,
  }) async => settingsState = JobsSettings(
    jobsEnabled: jobsEnabled,
    promoPrices: promoPrices,
  );

  @override
  Future<List<QueueItem>> queue() async => [
    if (approved.isEmpty)
      QueueItem(
        vacancy: Vacancy.fromJson({
          'id': 5,
          'store_id': 2,
          'title': 'Кассир',
          'status': 'moderation',
        }),
        kind: 'new',
        store: 'MSX Алмоси',
        overdue: true,
      ),
  ];

  @override
  Future<void> approve(int vacancyId) async => approved.add(vacancyId);

  @override
  Future<List<OwnerPartner>> partners() async => const [];

  @override
  Future<void> patchPartner(
    int storeId, {
    bool? verified,
    bool? blocked,
    String? blockedReason,
  }) async {}

  @override
  Future<void> reject(int vacancyId, String reason) async {}

  @override
  Future<List<PromoRequest>> promo() async => const [];

  @override
  Future<void> decidePromo(int id, {required bool done, String? note}) async {}

  @override
  Future<List<JobComplaint>> complaints() async => const [];

  @override
  Future<void> decideComplaint(
    int id, {
    required bool accept,
    required bool restore,
    String? note,
  }) async {}

  @override
  Future<List<JobBan>> bans() async => const [];

  @override
  Future<void> addBan({
    int? memberId,
    int? storeId,
    required String reason,
  }) async {}

  @override
  Future<void> liftBan(int id) async {}

  @override
  Future<JobsMetrics> metrics({int days = 30}) async =>
      const JobsMetrics(days: 30);
}

void main() {
  late LanguageCubit language;

  setUp(() => language = LanguageCubit());
  tearDown(() => language.close());

  Widget wrap(Widget child, List<RepositoryProvider<dynamic>> repos) {
    return MultiRepositoryProvider(
      providers: repos,
      child: BlocProvider<LanguageCubit>.value(
        value: language,
        child: MaterialApp(
          theme: LedgerTheme.light,
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru'), Locale('tg')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: child,
        ),
      ),
    );
  }

  testWidgets('greetings: switches, key warning, phones and disputed checks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _FakeGreetings();
    await tester.pumpWidget(
      wrap(const GreetingsOwnerScreen(), [
        RepositoryProvider<GreetingsRepository>.value(value: repo),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text(kRussianCatalog['greetings_title']!), findsOneWidget);
    expect(
      find.text(kRussianCatalog['doccheck_owner_keyMissing']!),
      findsOneWidget,
    );
    expect(find.text('+992938305001'), findsOneWidget);

    expect(find.text('Нигора'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('greet-phone-input')),
      '93 111 22 33',
    );
    await tester.tap(find.byKey(const ValueKey('greet-phone-add')));
    await tester.pumpAndSettle();
    expect(repo.saved.single['test_phones'], ['+992938305001', '93 111 22 33']);
    expect(repo.saved.single['chat_live'], isTrue);
  });

  testWidgets('jobs owner: overdue queue item is approved', (tester) async {
    final repo = _FakeNetworkJobs();
    await tester.pumpWidget(
      wrap(const JobsOwnerScreen(), [
        RepositoryProvider<NetworkJobsRepository>.value(value: repo),
      ]),
    );
    await tester.pumpAndSettle();

    expect(find.text('Кассир'), findsOneWidget);
    expect(find.text(kRussianCatalog['jobs_owner_overdue']!), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('jobs-approve-5')));
    await tester.pumpAndSettle();
    expect(repo.approved, [5]);
    expect(
      find.text(kRussianCatalog['jobs_owner_queueEmpty']!),
      findsOneWidget,
    );
  });

  test('owner-only screens and store vacancies follow the web rules', () {
    for (final role in UserRole.values) {
      final owner = role == UserRole.owner;
      expect(AppAccess.canOpen(role, '/jobs-owner'), owner, reason: '$role');
      expect(AppAccess.canOpen(role, '/greetings'), owner, reason: '$role');
    }
    expect(AppAccess.canOpen(UserRole.hr, '/hr/jobs'), isTrue);
    expect(AppAccess.canOpen(UserRole.cashier, '/hr/jobs'), isFalse);
    expect(AppAccess.isOwnerNetworkPath('/jobs-owner?tab=promo'), isTrue);
    expect(AppAccess.isOwnerNetworkPath('/greetings'), isTrue);
  });

  test('vacancy form input normalises numbers, duties and empties', () {
    final input = buildVacancyInput(
      {...emptyVacancyInput(), 'salary_kind': 'fixed'},
      title: '  Повар ',
      salaryFrom: '4 500',
      salaryTo: '9000',
      hours: ' ',
      duties: 'Готовить\n\n Убирать ',
      requirements: '',
      city: 'Душанбе',
      address: 'Рудаки 1',
      phone: '',
      places: '0',
      publishDays: '120',
    );
    expect(input['title'], 'Повар');
    expect(input['salary_from'], 4500);
    expect(input['salary_to'], isNull, reason: 'fixed has no upper bound');
    expect(input['hours_text'], isNull);
    expect(input['duties'], ['Готовить', 'Убирать']);
    expect(input['phone'], isNull);
    expect(input['places'], 1);
    expect(input['publish_days'], 90);
  });

  test('meta stage reorder swaps neighbours only', () {
    const stages = [
      MetaStage(id: 1, name: 'A'),
      MetaStage(id: 2, name: 'B'),
      MetaStage(id: 3, name: 'C'),
    ];
    expect(moveStageIds(stages, 1, -1), [2, 1, 3]);
    expect(moveStageIds(stages, 2, 1), [1, 2, 3]);
  });

  test('new catalog keys exist in both languages', () {
    for (final key in kRussianCatalog.keys.where(
      (k) =>
          k.startsWith('jobs_') ||
          k.startsWith('greetings_') ||
          k.startsWith('doccheck_') ||
          k.startsWith('hrcard_') ||
          k.startsWith('meta_stage') ||
          k.startsWith('meta_goals') ||
          k.startsWith('warehouse_expiring'),
    )) {
      expect(kTajikCatalog.containsKey(key), isTrue, reason: key);
    }
  });
}
