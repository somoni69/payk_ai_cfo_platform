import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/routing/payk_back.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/features/assistant/domain/assistant_models.dart';
import 'package:payk_ai_cfo_platform/features/assistant/domain/assistant_repository.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_bloc.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_event.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_state.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/cash_repository.dart';
import 'package:payk_ai_cfo_platform/features/cash/domain/transaction_model.dart';
import 'package:payk_ai_cfo_platform/features/dashboard/bloc/dashboard_bloc.dart';
import 'package:payk_ai_cfo_platform/features/dashboard/bloc/dashboard_event.dart';
import 'package:payk_ai_cfo_platform/features/dashboard/domain/finance_model.dart';
import 'package:payk_ai_cfo_platform/features/dashboard/domain/finance_repository.dart';
import 'package:payk_ai_cfo_platform/features/dashboard/presentation/dashboard_screen.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_models.dart';
import 'package:payk_ai_cfo_platform/features/loyalty/domain/loyalty_repository.dart';
import 'package:payk_ai_cfo_platform/features/notifications/domain/notifications_repository.dart';
import 'package:payk_ai_cfo_platform/features/permissions/cubit/permissions_cubit.dart';
import 'package:payk_ai_cfo_platform/features/permissions/domain/permissions_repository.dart';
import 'package:payk_ai_cfo_platform/features/shell/presentation/shell_screen.dart';
import 'package:payk_ai_cfo_platform/features/tasks/domain/tasks_repository.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/domain/warehouse_repository.dart';
import 'package:payk_ai_cfo_platform/presentation/widgets/liquid_glass_split_bottom_bar.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class _MockFinanceRepository extends Mock implements FinanceRepository {}

class _MockCashRepository extends Mock implements CashRepository {}

class _MockTasksRepository extends Mock implements TasksRepository {}

class _MockWarehouseRepository extends Mock implements WarehouseRepository {}

class _MockPermissionsRepository extends Mock implements PermissionsRepository {}

class _MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class _MockAssistantRepository extends Mock implements AssistantRepository {}

class _MockLoyaltyRepository extends Mock implements LoyaltyRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockAuthBloc authBloc;
  late _MockFinanceRepository financeRepo;
  late _MockCashRepository cashRepo;
  late _MockTasksRepository tasksRepo;
  late _MockWarehouseRepository warehouseRepo;
  late _MockPermissionsRepository permissionsRepo;
  late _MockNotificationsRepository notificationsRepo;
  late _MockAssistantRepository assistantRepo;
  late _MockLoyaltyRepository loyaltyRepo;
  late PermissionsCubit permissionsCubit;
  late LanguageCubit languageCubit;

  setUpAll(() {
    registerFallbackValue(LogoutRequested());
  });

  setUp(() {
    authBloc = _MockAuthBloc();
    financeRepo = _MockFinanceRepository();
    cashRepo = _MockCashRepository();
    tasksRepo = _MockTasksRepository();
    warehouseRepo = _MockWarehouseRepository();
    permissionsRepo = _MockPermissionsRepository();
    notificationsRepo = _MockNotificationsRepository();
    assistantRepo = _MockAssistantRepository();
    loyaltyRepo = _MockLoyaltyRepository();
    permissionsCubit = PermissionsCubit(permissionsRepo);
    languageCubit = LanguageCubit();

    when(
      () => financeRepo.getOverview(forceRefresh: any(named: 'forceRefresh')),
    ).thenAnswer(
      (_) async => FinanceOverview(
        metrics: const FinanceMetrics(
          cashBalance: 125000,
          revenue: 80000,
          expenses: 30000,
          netProfit: 50000,
          breakEvenPoint: 20000,
          cashForecast: 140000,
          cashBalanceDelta: 12.5,
          revenueDelta: 8.2,
          expensesDelta: -3.1,
          netProfitDelta: 15.4,
          cashForecastDelta: 4.0,
          operationsCount: 42,
          avgCheck: 1904.76,
          period: '2026-11',
        ),
        history: [
          CashFlowPoint(
            date: DateTime(2026, 11, 1),
            amount: 100000,
            income: 45000,
            expense: 15000,
          ),
          CashFlowPoint(
            date: DateTime(2026, 11, 15),
            amount: 125000,
            income: 35000,
            expense: 15000,
          ),
        ],
      ),
    );
    when(() => financeRepo.getCurrencyBoard()).thenAnswer(
      (_) async => CurrencyBoard(
        official: [
          RateRow(code: 'USD', rate: 10.65, rateDate: DateTime(2026, 11, 25)),
          RateRow(code: 'EUR', rate: 11.45, rateDate: DateTime(2026, 11, 25)),
          RateRow(code: 'RUB', rate: 0.1125, rateDate: DateTime(2026, 11, 25)),
        ],
        banks: const [],
      ),
    );
    when(
      () => cashRepo.getSalesProfit(
        dateFrom: any(named: 'dateFrom'),
        dateTo: any(named: 'dateTo'),
      ),
    ).thenAnswer(
      (_) async => const SalesProfit(
        revenue: 15000,
        cost: 9000,
        profit: 6000,
        revenueCosted: 15000,
        markupPercent: 66.7,
        itemsSold: 5,
        itemsCosted: 5,
        missingCost: [],
      ),
    );
    when(() => notificationsRepo.getUnreadCount()).thenAnswer((_) async => 2);
    when(
      () => assistantRepo.getAdvice(
        any(),
        lang: any(named: 'lang'),
      ),
    ).thenAnswer(
      (_) async => const AdviceResponse(
        status: 'ready',
        content: AdviceContent(analysis: 'Контролируйте оборотный капитал.'),
      ),
    );
    when(() => loyaltyRepo.financeSummary()).thenAnswer(
      (_) async => const LoyaltyFinanceSummary(
        month: '2026-11',
        cost: 1200,
        threshold: 0.05,
        burned: 150,
        balance: 4500,
        onHold: 0,
        debt: 0,
        debtors: 0,
        pct: 0.015,
      ),
    );
  });

  tearDown(() async {
    await permissionsCubit.close();
    await languageCubit.close();
  });

  group('Shell back navigation: Панель first, then exit app (no logout)', () {
    Widget buildShellHarness({
      required GoRouter router,
      required AuthAuthenticated authState,
    }) {
      when(() => authBloc.state).thenReturn(authState);
      whenListen(authBloc, Stream<AuthState>.fromIterable([authState]));

      return MultiRepositoryProvider(
        providers: [
          RepositoryProvider<FinanceRepository>.value(value: financeRepo),
          RepositoryProvider<CashRepository>.value(value: cashRepo),
          RepositoryProvider<TasksRepository>.value(value: tasksRepo),
          RepositoryProvider<WarehouseRepository>.value(value: warehouseRepo),
          RepositoryProvider<NotificationsRepository>.value(
            value: notificationsRepo,
          ),
          RepositoryProvider<AssistantRepository>.value(value: assistantRepo),
          RepositoryProvider<LoyaltyRepository>.value(value: loyaltyRepo),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<PermissionsCubit>.value(value: permissionsCubit),
            BlocProvider<LanguageCubit>.value(value: languageCubit),
          ],
          child: MaterialApp.router(
            theme: LedgerTheme.light,
            locale: const Locale('ru'),
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: const [Locale('ru'), Locale('tg')],
            routerConfig: router,
          ),
        ),
      );
    }

    GoRouter createTestRouter({String initialLocation = '/cash'}) {
      final rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');
      return GoRouter(
        navigatorKey: rootKey,
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/loyalty',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const PaykHomeBackScope(
              child: Scaffold(body: Center(child: Text('LOYALTY_PAGE'))),
            ),
          ),
          GoRoute(
            path: '/fin-ops',
            parentNavigatorKey: rootKey,
            builder: (context, state) => const PaykHomeBackScope(
              child: Scaffold(body: Center(child: Text('FIN_OPS_PAGE'))),
            ),
          ),
          StatefulShellRoute.indexedStack(
            builder: (context, state, navigationShell) {
              return ShellScreen(navigationShell: navigationShell);
            },
            branches: [
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/dashboard',
                    builder: (context, state) => const Scaffold(
                      body: Center(child: Text('DASHBOARD_TAB')),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/cash',
                    builder: (context, state) =>
                        const Scaffold(body: Center(child: Text('CASH_TAB'))),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/tasks',
                    builder: (context, state) =>
                        const Scaffold(body: Center(child: Text('TASKS_TAB'))),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/warehouse',
                    builder: (context, state) => const Scaffold(
                      body: Center(child: Text('WAREHOUSE_TAB')),
                    ),
                  ),
                ],
              ),
              StatefulShellBranch(
                routes: [
                  GoRoute(
                    path: '/more',
                    builder: (context, state) =>
                        const Scaffold(body: Center(child: Text('MORE_TAB'))),
                  ),
                ],
              ),
            ],
          ),
        ],
      );
    }

    testWidgets(
      'Back from non-dashboard tab switches to Панель first, then exits app without logout',
      (tester) async {
        var popExitCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') {
                popExitCalls++;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final router = createTestRouter(initialLocation: '/cash');
        addTearDown(router.dispose);

        await tester.pumpWidget(
          buildShellHarness(
            router: router,
            authState: const AuthAuthenticated(
              username: 'director',
              role: UserRole.director,
              storeId: 1,
              storeName: 'Магазин Центр',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/cash');

        // 1st Back: goes to «Панель» (/dashboard), does NOT exit app,
        // AND bottom bar indicator moves to index 0 («Панель»).
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/dashboard');
        expect(popExitCalls, 0);
        final barAfterCashBack = tester.widget<LiquidGlassSplitBottomBar>(
          find.byType(LiquidGlassSplitBottomBar),
        );
        expect(barAfterCashBack.selectedIndex, 0);
        final barRect = tester.getRect(find.byType(LiquidGlassSplitBottomBar));
        final lensClip = tester
            .widgetList<ClipRRect>(
              find.descendant(
                of: find.byType(LiquidGlassSplitBottomBar),
                matching: find.byType(ClipRRect),
              ),
            )
            .firstWhere((w) => w.clipper != null);
        final expectedTab0X =
            LiquidGlassMetrics.inset +
            0.5 * LiquidGlassMetrics.tabWidth(barRect.width, 5);
        expect(
          lensClip.clipper!.getClip(barRect.size).center.dx,
          closeTo(expectedTab0X, 2.0),
        );

        // Switch to /more and press Back -> returns to «Панель» (/dashboard)
        // and bottom bar moves back to 0.
        router.go('/more');
        await tester.pump(const Duration(milliseconds: 80));
        expect(router.state.uri.path, '/more');

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/dashboard');
        expect(popExitCalls, 0);
        expect(
          tester
              .widget<LiquidGlassSplitBottomBar>(
                find.byType(LiquidGlassSplitBottomBar),
              )
              .selectedIndex,
          0,
        );
        final lensClipAfterMore = tester
            .widgetList<ClipRRect>(
              find.descendant(
                of: find.byType(LiquidGlassSplitBottomBar),
                matching: find.byType(ClipRRect),
              ),
            )
            .firstWhere((w) => w.clipper != null);
        expect(
          lensClipAfterMore.clipper!.getClip(barRect.size).center.dx,
          closeTo(expectedTab0X, 2.0),
        );

        // 2nd Back while already on «Панель» -> exits app cleanly (no logout).
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(popExitCalls, 1);
        verifyNever(() => authBloc.add(any(that: isA<LogoutRequested>())));
      },
    );

    testWidgets(
      'Back pops pushed root screen, then returns to Панель, then exits app',
      (tester) async {
        var popExitCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') {
                popExitCalls++;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final router = createTestRouter(initialLocation: '/more');
        addTearDown(router.dispose);

        await tester.pumpWidget(
          buildShellHarness(
            router: router,
            authState: const AuthAuthenticated(
              username: 'manager',
              role: UserRole.manager,
              storeId: 1,
            ),
          ),
        );
        await tester.pumpAndSettle();

        router.push('/loyalty');
        await tester.pumpAndSettle();
        expect(find.text('LOYALTY_PAGE'), findsOneWidget);

        // 1st Back: closes pushed screen back to /more.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/more');
        expect(popExitCalls, 0);

        // 2nd Back: switches from /more to «Панель» (/dashboard).
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/dashboard');
        expect(popExitCalls, 0);

        // 3rd Back: exits app without logging out.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(popExitCalls, 1);
        verifyNever(() => authBloc.add(any(that: isA<LogoutRequested>())));
      },
    );

    testWidgets(
      'Back from deep-linked standalone root route returns to Панель first',
      (tester) async {
        var popExitCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') {
                popExitCalls++;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final router = createTestRouter(initialLocation: '/fin-ops');
        addTearDown(router.dispose);

        await tester.pumpWidget(
          buildShellHarness(
            router: router,
            authState: const AuthAuthenticated(
              username: 'director',
              role: UserRole.director,
              storeId: 1,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('FIN_OPS_PAGE'), findsOneWidget);

        // 1st Back: redirects to /dashboard instead of exiting app.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/dashboard');
        expect(popExitCalls, 0);

        // 2nd Back: exits app.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(popExitCalls, 1);
      },
    );

    testWidgets(
      'Role without dashboard access returns to its primary tab before exiting',
      (tester) async {
        var popExitCalls = 0;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'SystemNavigator.pop') {
                popExitCalls++;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final router = createTestRouter(initialLocation: '/more');
        addTearDown(router.dispose);

        await tester.pumpWidget(
          buildShellHarness(
            router: router,
            authState: const AuthAuthenticated(
              username: 'cashier',
              role: UserRole.cashier,
              storeId: 1,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/more');

        // Cashier has no /dashboard tab -> goes to /cash first.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/cash');
        expect(popExitCalls, 0);

        // Second Back on /cash -> exits app cleanly.
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(popExitCalls, 1);
      },
    );
  });

  group('Dashboard («Панель») ergonomic segmented layout', () {
    testWidgets(
      'shows KPIs above the fold, quick actions, and switches cleanly to Отчёты and Курсы',
      (tester) async {
        const authState = AuthAuthenticated(
          username: 'director',
          role: UserRole.director,
          storeId: 1,
          storeName: 'Филиал Душанбе',
        );
        when(() => authBloc.state).thenReturn(authState);
        whenListen(authBloc, Stream<AuthState>.fromIterable([authState]));

        final dashboardBloc = DashboardBloc(financeRepo)
          ..add(const LoadDashboardData());
        addTearDown(dashboardBloc.close);

        await tester.pumpWidget(
          MultiRepositoryProvider(
            providers: [
              RepositoryProvider<FinanceRepository>.value(value: financeRepo),
              RepositoryProvider<CashRepository>.value(value: cashRepo),
              RepositoryProvider<NotificationsRepository>.value(
                value: notificationsRepo,
              ),
              RepositoryProvider<AssistantRepository>.value(
                value: assistantRepo,
              ),
              RepositoryProvider<LoyaltyRepository>.value(value: loyaltyRepo),
            ],
            child: MultiBlocProvider(
              providers: [
                BlocProvider<AuthBloc>.value(value: authBloc),
                BlocProvider<PermissionsCubit>.value(value: permissionsCubit),
                BlocProvider<LanguageCubit>.value(value: languageCubit),
                BlocProvider<DashboardBloc>.value(value: dashboardBloc),
              ],
              child: MaterialApp(
                theme: LedgerTheme.light,
                locale: const Locale('ru'),
                localizationsDelegates: const [
                  GlobalMaterialLocalizations.delegate,
                  GlobalWidgetsLocalizations.delegate,
                  GlobalCupertinoLocalizations.delegate,
                ],
                supportedLocales: const [Locale('ru'), Locale('tg')],
                home: const DashboardView(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Store subtitle + app icon + 3 top-level segments.
        final headerImage = tester.widget<Image>(find.byType(Image).first);
        final headerProvider = headerImage.image;
        final headerAsset = headerProvider is ResizeImage
            ? (headerProvider.imageProvider as AssetImage).assetName
            : (headerProvider as AssetImage).assetName;
        expect(headerAsset, 'assets/images/app_icon_master.png');
        expect(find.text('Филиал Душанбе'), findsOneWidget);
        expect(find.text('Обзор'), findsOneWidget);
        expect(find.text('Отчёты'), findsOneWidget);
        expect(find.text('Курсы'), findsOneWidget);

        // Core KPIs + profitability margin + quick actions visible on Обзор.
        expect(find.text('Остаток в кассах'), findsOneWidget);
        expect(find.text('Рентабельность'), findsOneWidget);
        expect(find.text('Выручка'), findsWidgets);
        expect(find.text('Расходы'), findsOneWidget);
        expect(find.text('Чистая прибыль'), findsOneWidget);
        expect(find.text('Средний чек'), findsOneWidget);
        expect(find.text('Быстрый доступ'), findsOneWidget);

        // Switch to Отчёты: all 8 analytical reports with hints immediately visible.
        await tester.tap(find.text('Отчёты'));
        await tester.pumpAndSettle();
        expect(find.text('Доходы, расходы и прибыль'), findsOneWidget);
        expect(find.text('Исполнение бюджета по плану'), findsOneWidget);
        expect(find.text('Сверка остатков с 1С'), findsOneWidget);

        // Switch to Курсы: currency board & accounts converter shortcut mounted.
        await tester.tap(find.text('Курсы'));
        await tester.pumpAndSettle();
        expect(find.text('Курсы валют'), findsOneWidget);
        expect(find.text('Открыть счета и конвертер'), findsOneWidget);
      },
    );
  });
}
