import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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
import 'package:payk_ai_cfo_platform/features/tasks/domain/task_model.dart';
import 'package:payk_ai_cfo_platform/features/tasks/presentation/tasks_screen.dart';
import 'package:payk_ai_cfo_platform/presentation/widgets/ledger_segmented_control.dart';

class _MockAuthBloc extends MockBloc<AuthEvent, AuthState>
    implements AuthBloc {}

class _MockTasksBloc extends MockBloc<TasksEvent, TasksState>
    implements TasksBloc {}

class _MockAssistantRepository extends Mock implements AssistantRepository {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Redesigned Tasks («Задачи») & inner views UX', () {
    late _MockAuthBloc authBloc;
    late _MockTasksBloc tasksBloc;
    late _MockAssistantRepository assistantRepo;
    late LanguageCubit languageCubit;

    final now = DateTime.now();

    final projectA = const TaskProject(
      id: 'p1',
      name: 'Операции',
      description: 'Ежедневные процессы',
    );
    final projectB = const TaskProject(
      id: 'p2',
      name: 'Финансы',
      description: 'Отчётность',
    );

    final overdueTask = Task(
      id: 't-overdue',
      title: 'Проверить кассовую дисциплину',
      description: 'Сверка за прошлую смену',
      status: TaskStatus.inProgress,
      dueDate: now.subtract(const Duration(days: 2)),
      priority: TaskPriority.urgent,
      projectId: 'p1',
      projectName: 'Операции',
      assigneeId: '7',
      assigneeName: 'Шерзод Азимов',
    );
    final reviewTask = Task(
      id: 't-review',
      title: 'Сдать P&L отчёт',
      description: 'Проверить маржу филиала',
      status: TaskStatus.review,
      dueDate: now.add(const Duration(days: 1)),
      priority: TaskPriority.high,
      projectId: 'p2',
      projectName: 'Финансы',
      assigneeId: '8',
      assigneeName: 'Дильноза Саидова',
    );
    final todoTask = Task(
      id: 't-todo',
      title: 'Подписать акт сверки',
      description: 'Поставщик Алиф',
      status: TaskStatus.todo,
      dueDate: now.add(const Duration(days: 3)),
      priority: TaskPriority.medium,
      projectId: 'p2',
      projectName: 'Финансы',
    );
    final doneTask = Task(
      id: 't-done',
      title: 'Закрыть реестр оплат',
      description: 'Выполнено',
      status: TaskStatus.done,
      dueDate: now.subtract(const Duration(days: 1)),
      priority: TaskPriority.low,
      projectId: 'p1',
      projectName: 'Операции',
    );
    final personalTask = Task(
      id: 't-personal',
      title: 'Позвонить поставщику упаковки',
      description: 'Уточнить цену',
      status: TaskStatus.todo,
      dueDate: now.add(const Duration(days: 2)),
      priority: TaskPriority.medium,
      isPersonal: true,
    );

    late TasksLoaded loadedState;

    setUp(() {
      authBloc = _MockAuthBloc();
      tasksBloc = _MockTasksBloc();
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

      loadedState = TasksLoaded(
        tasks: [doneTask, todoTask, reviewTask, overdueTask],
        projects: [projectA, projectB],
        assignees: const [
          TaskAssignee(id: '7', fullName: 'Шерзод Азимов'),
          TaskAssignee(id: '8', fullName: 'Дильноза Саидова'),
        ],
        myTasks: [personalTask],
        assignedToMe: [overdueTask],
        myTasksLoaded: true,
        analyticsLoaded: true,
        overloaded: const [
          TaskOverload(
            assigneeId: '7',
            assigneeName: 'Очень длинное имя сотрудника для проверки переноса',
            activeCount: 6,
            overdueCount: 2,
          ),
        ],
        criticalPath: [
          TaskCriticalPath(
            id: 'cp-1',
            title: 'Утвердить бюджет закупок',
            status: 'in_progress',
            blocksCount: 3,
            dueDate: now.add(const Duration(days: 2)),
          ),
        ],
      );
      when(() => tasksBloc.state).thenReturn(loadedState);
      whenListen(tasksBloc, Stream<TasksState>.value(loadedState));
    });

    tearDown(() async {
      await languageCubit.close();
    });

    Widget wrap(Widget child) {
      return MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AssistantRepository>.value(value: assistantRepo),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<AuthBloc>.value(value: authBloc),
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
      'renders Задачи hub matching Панель/Касса and switches across all 4 segments cleanly on 360px phone',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(wrap(const TasksView()));
        await tester.pumpAndSettle();

        // Header + Store subtitle + 4 segments
        expect(find.text('Задачи'), findsOneWidget);
        expect(find.text('MSX Алмоси'), findsOneWidget);
        expect(find.text('Обзор'), findsOneWidget);
        expect(find.text('Мои'), findsWidgets);
        expect(find.text('Все'), findsWidgets);
        expect(find.text('Доска'), findsWidgets);

        // Hero & KPIs & Sections
        expect(find.text('Прогресс по задачам'), findsOneWidget);
        expect(find.text('1 / 4'), findsOneWidget);
        expect(find.text('Активные'), findsOneWidget);
        expect(find.text('Просрочено'), findsWidgets);
        expect(find.text('Быстрый доступ'), findsOneWidget);
        expect(find.text('Разделы задач'), findsOneWidget);
        expect(find.text('Просрочено: 1'), findsNothing);

        // Tap overdue KPI tile -> switches to «Все» with overdue filter active
        await tester.tap(find.text('Просрочено').first);
        await tester.pumpAndSettle();

        expect(find.text('Проверить кассовую дисциплину'), findsOneWidget);
        expect(find.text('Подписать акт сверки'), findsNothing);

        // Switch to «Мои» segment -> shows personal summary card and filters cleanly
        final segmentedControl = find.byType(
          LedgerSegmentedControl<dynamic>,
        );
        expect(segmentedControl, findsNothing); // strongly typed enum
        await tester.tap(find.text('Мои').first);
        await tester.pumpAndSettle();

        expect(find.text('Личные задачи'), findsOneWidget);
        expect(find.text('Назначенные мне'), findsOneWidget);
        expect(find.text('Личная задача'), findsOneWidget);

        // Switch to «Доска» segment -> Kanban board renders without scroll conflicts
        await tester.tap(find.text('Доска').first);
        await tester.pumpAndSettle();

        expect(find.text('Новая'), findsOneWidget);
        expect(find.text('В работе'), findsWidgets);
      },
    );

    testWidgets(
      'Calendar & Gantt and Analytics section screens render cleanly at 360px without overflow',
      (tester) async {
        tester.view.physicalSize = const Size(360, 780);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          wrap(const TaskSectionScreen(section: TaskSection.calendar)),
        );
        await tester.pumpAndSettle();

        expect(find.byType(LedgerSegmentedControl<bool>), findsOneWidget);
        expect(find.text('Календарь'), findsWidgets);
        expect(find.text('Гант'), findsOneWidget);

        await tester.tap(find.text('Гант'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          wrap(const TaskSectionScreen(section: TaskSection.analytics)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Утвердить бюджет закупок'), findsOneWidget);
      },
    );
  });
}
