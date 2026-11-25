import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:payk_ai_cfo_platform/core/localization/language_cubit.dart';
import 'package:payk_ai_cfo_platform/core/theme/app_theme.dart';
import 'package:payk_ai_cfo_platform/features/assistant/domain/assistant_repository.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_bloc.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_event.dart';
import 'package:payk_ai_cfo_platform/features/auth/bloc/auth_state.dart';
import 'package:payk_ai_cfo_platform/features/tasks/bloc/tasks_bloc.dart';
import 'package:payk_ai_cfo_platform/features/tasks/bloc/tasks_event.dart';
import 'package:payk_ai_cfo_platform/features/tasks/bloc/tasks_state.dart';
import 'package:payk_ai_cfo_platform/features/tasks/presentation/tasks_screen.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/bloc/warehouse_bloc.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/bloc/warehouse_event.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/bloc/warehouse_state.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/domain/warehouse_models.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/domain/warehouse_repository.dart';
import 'package:payk_ai_cfo_platform/features/warehouse/presentation/warehouse_screen.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockWarehouseBloc extends MockBloc<WarehouseEvent, WarehouseState>
    implements WarehouseBloc {}

class _MockTasksBloc extends MockBloc<TasksEvent, TasksState>
    implements TasksBloc {}

class _MockWarehouseRepository extends Mock implements WarehouseRepository {}

class _MockAssistantRepository extends Mock implements AssistantRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Redesigned Warehouse («Складской учет») & header icon hygiene', () {
    late _MockAuthBloc authBloc;
    late _MockWarehouseBloc warehouseBloc;
    late _MockTasksBloc tasksBloc;
    late _MockWarehouseRepository warehouseRepo;
    late _MockAssistantRepository assistantRepo;
    late LanguageCubit languageCubit;

    final now = DateTime.now();

    const productHealthy = WarehouseProduct(
      id: 'p1',
      name: 'Кофе зерновой 1кг',
      sku: 'COF-1001',
      barcode: '4601234567890',
      categoryId: 'cat-1',
      categoryName: 'Напитки',
      unit: 'шт',
      price: 180,
      stockQty: 24,
      minStock: 5,
    );
    const productLow = WarehouseProduct(
      id: 'p2',
      name: 'Молоко 3.2%',
      sku: 'MLK-204',
      categoryId: 'cat-2',
      categoryName: 'Молочное',
      unit: 'шт',
      price: 18,
      stockQty: 2,
      minStock: 10,
    );
    const productZero = WarehouseProduct(
      id: 'p3',
      name: 'Сахар рафинад 500г',
      sku: 'SGR-309',
      unit: 'шт',
      price: 14,
      stockQty: 0,
      minStock: 5,
    );

    final movementIn = WarehouseMovement(
      id: 'm1',
      productId: 'p1',
      productName: 'Кофе зерновой 1кг',
      direction: 'income',
      qty: 10,
      amount: 1800,
      note: 'Поставка со склада',
      occurredAt: now.subtract(const Duration(hours: 2)),
    );
    final movementOut = WarehouseMovement(
      id: 'm2',
      productId: 'p2',
      productName: 'Молоко 3.2%',
      direction: 'expense',
      qty: 4,
      amount: 72,
      occurredAt: now.subtract(const Duration(hours: 1)),
    );

    final urgentBatch = WarehouseBatch(
      id: 'b1',
      productId: 'p2',
      productName: 'Молоко 3.2%',
      unit: 'шт',
      code: 'LOT-42',
      qty: 2,
      expiryDate: now.add(const Duration(days: 3)),
      daysLeft: 3,
    );

    late WarehouseLoaded loadedState;

    setUp(() {
      authBloc = _MockAuthBloc();
      warehouseBloc = _MockWarehouseBloc();
      tasksBloc = _MockTasksBloc();
      warehouseRepo = _MockWarehouseRepository();
      assistantRepo = _MockAssistantRepository();
      languageCubit = LanguageCubit();

      const authState = AuthAuthenticated(
        id: 7,
        username: 'director',
        role: UserRole.director,
        storeId: 1,
        storeName: 'MSX Алмоси',
      );
      when(() => authBloc.state).thenReturn(authState);
      whenListen(authBloc, Stream<AuthState>.value(authState));

      when(() => warehouseRepo.getCategories()).thenAnswer(
        (_) async => const [
          ProductCategory(id: 'cat-1', name: 'Напитки'),
          ProductCategory(id: 'cat-2', name: 'Молочное'),
        ],
      );

      loadedState = WarehouseLoaded(
        products: const [productHealthy, productLow, productZero],
        movements: [movementIn, movementOut],
        batches: [urgentBatch],
        summary: const WarehouseSummaryData(
          productsCount: 3,
          totalStockValue: 4356,
        ),
        stockAnalysis: WarehouseStockAnalysis(
          totalItems: 3,
          zeroItems: 1,
          stockValue: 4356,
          expiringCount: 1,
          expiredCount: 0,
          atRiskAmount: 36,
          lowStock: const [
            WarehouseLowStockRow(name: 'Молоко 3.2%', qty: 2, unit: 'шт'),
          ],
          expiring: [
            WarehouseExpiringRow(
              batchId: 'b1',
              productId: 'p2',
              productName: 'Молоко 3.2%',
              unit: 'шт',
              qty: 2,
              expiryDate: now.add(const Duration(days: 3)),
              daysLeft: 3,
              expired: false,
              price: 18,
              suggestedDiscount: 20,
              atRiskAmount: 36,
            ),
          ],
          summary: 'Рекомендуется пополнить молоко и сахар.',
        ),
      );
      when(() => warehouseBloc.state).thenReturn(loadedState);
      whenListen(warehouseBloc, Stream<WarehouseState>.value(loadedState));

      const tasksLoaded = TasksLoaded(
        tasks: [],
        projects: [],
        assignees: [],
        myTasksLoaded: true,
      );
      when(() => tasksBloc.state).thenReturn(tasksLoaded);
      whenListen(tasksBloc, Stream<TasksState>.value(tasksLoaded));
    });

    tearDown(() async {
      await languageCubit.close();
    });

    Widget wrap(Widget child) {
      return MultiRepositoryProvider(
        providers: [
          RepositoryProvider<WarehouseRepository>.value(value: warehouseRepo),
          RepositoryProvider<AssistantRepository>.value(value: assistantRepo),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
            BlocProvider<WarehouseBloc>.value(value: warehouseBloc),
            BlocProvider<TasksBloc>.value(value: tasksBloc),
            BlocProvider<LanguageCubit>.value(value: languageCubit),
          ],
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

    testWidgets(
      'Warehouse renders clean header without leading icon and switches across all 4 segments cleanly on 360px phone',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const WarehouseView()));
        await tester.pumpAndSettle();

        // Clean AppBar title without leading icon/logo
        expect(find.text('Складской учет'), findsOneWidget);
        expect(find.text('MSX Алмоси'), findsOneWidget);
        final appBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(appBar.title, isA<Column>());

        // 4 top-level segments
        expect(find.text('Обзор'), findsOneWidget);
        expect(find.text('Товары'), findsWidgets);
        expect(find.text('Движения'), findsWidgets);
        expect(find.text('Партии'), findsWidgets);

        // Hub sections
        expect(find.text('Остаток на складе'), findsOneWidget);
        expect(find.text('Быстрый доступ'), findsOneWidget);
        expect(find.text('Разделы склада'), findsOneWidget);
        expect(find.text('Мало остатков: 2'), findsNothing);

        // Tap low-stock KPI tile -> switches to Товары with low-stock filter active
        await tester.tap(find.text('Мало / нет'));
        await tester.pumpAndSettle();

        expect(find.text('Молоко 3.2%'), findsOneWidget);
        expect(find.text('Сахар рафинад 500г'), findsOneWidget);
        expect(find.text('Кофе зерновой 1кг'), findsNothing);

        // Switch to Движения -> filter by Приход / Расход
        await tester.tap(find.text('Движения').first);
        await tester.pumpAndSettle();
        expect(find.text('Поставка со склада'), findsOneWidget);

        // Switch to Партии -> shows batches cleanly
        await tester.tap(find.text('Партии').first);
        await tester.pumpAndSettle();
        expect(find.text('Молоко 3.2%'), findsOneWidget);
      },
    );

    testWidgets(
      'Tasks header has no leading icon and Warehouse Analysis renders cleanly on 360px phone',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const TasksView()));
        await tester.pumpAndSettle();

        final tasksAppBar = tester.widget<AppBar>(find.byType(AppBar));
        expect(tasksAppBar.title, isA<Column>());
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.byIcon(TablerIcons.checkbox),
          ),
          findsNothing,
        );

        await tester.pumpWidget(
          wrap(
            const WarehouseSectionScreen(section: WarehouseSection.analysis),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text('Рекомендуется пополнить молоко и сахар.'),
          findsOneWidget,
        );
      },
    );
  });
}
