import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'payk_back.dart';
import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/bloc/auth_state.dart';
import '../../features/auth/domain/app_access.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/permissions/cubit/permissions_cubit.dart';
import '../../features/audit/presentation/audit_screen.dart';
import '../../features/branches/presentation/branches_screen.dart';
import '../../features/cash/presentation/cash_screen.dart';
import '../../features/checklists/presentation/checklists_screen.dart';
import '../../features/crm/presentation/crm_screen.dart';
import '../../features/dashboard/presentation/dashboard_screen.dart';
import '../../features/fin_ops/presentation/fin_ops_screen.dart';
import '../../features/greetings/presentation/greetings_owner_screen.dart';
import '../../features/hr/presentation/hr_screen.dart';
import '../../features/jobs/presentation/jobs_owner_screen.dart';
import '../../features/jobs/presentation/jobs_screen.dart';
import '../../features/integrations/presentation/integrations_screen.dart';
import '../../features/leads/presentation/leads_screen.dart';
import '../../features/loyalty/presentation/loyalty_screen.dart';
import '../../features/network/presentation/modules_screen.dart';
import '../../features/legal/presentation/legal_screen.dart';
import '../../features/marketing/presentation/marketing_screen.dart';
import '../../features/meta/presentation/meta_screen.dart';
import '../../features/network/presentation/network_screen.dart';
import '../../features/notifications/presentation/inbox_screen.dart';
import '../../features/playroom/presentation/playroom_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/reports/presentation/reports_screen.dart';
import '../../features/shell/presentation/more_screen.dart';
import '../../features/shell/presentation/owner_root_shell.dart';
import '../../features/shell/presentation/shell_screen.dart';
import '../../features/showcase/presentation/showcase_screen.dart';
import '../../features/strategy/presentation/strategy_screen.dart';
import '../../features/system/presentation/backups_screen.dart';
import '../../features/tasks/presentation/tasks_screen.dart';
import '../../features/users/presentation/users_screen.dart';
import '../../features/warehouse/presentation/warehouse_screen.dart';
import '../../presentation/widgets/payk_launch_splash.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<NavigatorState> _dashboardNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'dashboard');
final GlobalKey<NavigatorState> _cashNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'cash',
);
final GlobalKey<NavigatorState> _tasksNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'tasks',
);
final GlobalKey<NavigatorState> _warehouseNavigatorKey =
    GlobalKey<NavigatorState>(debugLabel: 'warehouse');
final GlobalKey<NavigatorState> _moreNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'more',
);

/// Фабрика роутера с внедрением состояния [AuthBloc].
///
/// Настраивает авто-редиректы при смене состояния авторизации.
/// Optional [permissions] enables `GET /permissions/me` for route guards.
GoRouter createRouter(
  AuthBloc authBloc, {
  required Listenable refreshListenable,
  PermissionsCubit? permissions,
}) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: refreshListenable,
    redirect: (context, state) {
      final authState = authBloc.state;
      final location = state.matchedLocation;
      final isLoggingIn = location == '/login';
      final isBootstrapping = location == '/splash';

      if (authState is AuthInitial) {
        return isBootstrapping ? null : '/splash';
      }

      // Keep the current page while login/logout is actively being processed.
      if (authState is AuthLoading) {
        return null;
      }

      // Password ok, waiting for SMS code — stay on the login route.
      if (authState is AuthTwoFactorRequired) {
        return isLoggingIn ? null : '/login';
      }

      if (authState is AuthUnauthenticated || authState is AuthError) {
        return isLoggingIn ? null : '/login';
      }

      if (authState is AuthAuthenticated) {
        final landingLocation = authState.role.landingLocation;
        if (isLoggingIn || isBootstrapping) {
          return landingLocation;
        }

        final rootRedirect = AppAccess.ownerRootRedirect(
          authState.role,
          authState.storeId,
          location,
        );
        if (rootRedirect != null) return rootRedirect;

        final effective = permissions?.state.data;
        final permissionsUnavailable =
            permissions != null &&
            effective == null &&
            permissions.state.error != null;
        if (!AppAccess.canOpenEffective(
          authState.role,
          location,
          effective: effective,
          permissionsUnavailable: permissionsUnavailable,
        )) {
          return AppAccess.deniedTarget(
            authState.role,
            effective,
            permissionsUnavailable: permissionsUnavailable,
          );
        }
      }

      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (context, state) => const PaykBootstrapView(),
      ),

      // Вход в систему (MOB-05)
      GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),

      StatefulShellRoute.indexedStack(
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state, navigationShell) {
          return OwnerRootShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/network',
                builder: (context, state) => const NetworkScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/leads',
                builder: (context, state) => const LeadsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/showcase',
                builder: (context, state) => const ShowcaseScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/modules',
                builder: (context, state) => const ModulesScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/settings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const MoreScreen(settingsOnly: true),
      ),

      // Предупреждения / Инфо (MOB-04)
      GoRoute(
        path: '/notifications',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: NotificationsScreen()),
      ),

      GoRoute(
        path: '/inbox',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: InboxScreen()),
      ),

      // Кадры и KPI (Спринт 9.2)
      GoRoute(
        path: '/hr',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const PaykHomeBackScope(child: HrScreen()),
      ),

      // Вакансии магазина: вакансии, чаты с соискателями, профиль компании.
      GoRoute(
        path: '/hr/jobs',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => JobsScreen(
          initialTab: state.uri.queryParameters['tab'] == 'chats' ? 1 : 0,
        ),
      ),

      // Владелец сети: модерация вакансий (web /jobs-owner).
      GoRoute(
        path: '/jobs-owner',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            JobsOwnerScreen(initialTab: state.uri.queryParameters['tab']),
      ),

      // Владелец сети: поздравления и спорные проверки паспорта (web /greetings).
      GoRoute(
        path: '/greetings',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const GreetingsOwnerScreen(),
      ),

      // Сделки и Лиды (Спринт 9.3)
      GoRoute(
        path: '/crm',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: CrmScreen()),
      ),

      // Чаты Meta (Facebook / Instagram / WhatsApp) — под правом CRM
      GoRoute(
        path: '/meta',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) => const MetaScreen(),
      ),

      // Программа лояльности «ПАЙК» для сотрудников магазина
      GoRoute(
        path: '/loyalty',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: LoyaltyScreen()),
      ),

      // Стратегия What-if и ИИ-Маркетинг (Спринт 9.4)
      GoRoute(
        path: '/strategy',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: StrategyScreen()),
      ),

      // База законов РТ и ИИ-Юрист (Спринт 9.5)
      GoRoute(
        path: '/legal',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: LegalScreen()),
      ),

      // AI-Маркетинг и Соцсети (MKT-01 / MKT-06)
      GoRoute(
        path: '/marketing',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: MarketingScreen()),
      ),

      // Внешние интеграции (INT-01 / INT-03)
      GoRoute(
        path: '/integrations',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: IntegrationsScreen()),
      ),

      GoRoute(
        path: '/backups',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: BackupsScreen()),
      ),

      // Управление доступом (SYS-02...07)
      GoRoute(
        path: '/users',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: UsersScreen()),
      ),

      // Филиалы и точки
      GoRoute(
        path: '/branches',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: BranchesScreen()),
      ),

      // Операционные чек-листы
      GoRoute(
        path: '/checklists',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: ChecklistsScreen()),
      ),

      GoRoute(
        path: '/playroom',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: PlayroomScreen()),
      ),

      // Финансовые операции
      GoRoute(
        path: '/fin-ops',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: FinOpsScreen()),
      ),

      // Финансовые отчеты
      GoRoute(
        path: '/reports',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: ReportsScreen()),
      ),

      // Аудит решений и безопасность
      GoRoute(
        path: '/audit',
        parentNavigatorKey: _rootNavigatorKey,
        builder: (context, state) =>
            const PaykHomeBackScope(child: AuditScreen()),
      ),

      // Основная оболочка приложения с BottomNavigationBar (Stateful Navigation)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return ShellScreen(navigationShell: navigationShell);
        },
        branches: [
          // Таб 1: Панель аналитики (MOB-01)
          StatefulShellBranch(
            navigatorKey: _dashboardNavigatorKey,
            routes: [
              GoRoute(
                path: '/dashboard',
                builder: (context, state) => const DashboardScreen(),
              ),
            ],
          ),
          // Таб 2: Кассовые операции (MOB-02)
          StatefulShellBranch(
            navigatorKey: _cashNavigatorKey,
            routes: [
              GoRoute(
                path: '/cash',
                builder: (context, state) => const CashScreen(),
              ),
            ],
          ),
          // Таб 3: Задачи (MOB-03)
          StatefulShellBranch(
            navigatorKey: _tasksNavigatorKey,
            routes: [
              GoRoute(
                path: '/tasks',
                builder: (context, state) => const TasksScreen(),
              ),
            ],
          ),
          // Таб 4: Складской учет (Спринт 9.1)
          StatefulShellBranch(
            navigatorKey: _warehouseNavigatorKey,
            routes: [
              GoRoute(
                path: '/warehouse',
                builder: (context, state) => const WarehouseScreen(),
              ),
            ],
          ),
          // Таб 5: Настройки / Разное
          StatefulShellBranch(
            navigatorKey: _moreNavigatorKey,
            routes: [
              GoRoute(
                path: '/more',
                builder: (context, state) => const MoreScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
