import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/ledger_layout.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../features/auth/bloc/auth_bloc.dart';
import '../../../features/auth/bloc/auth_state.dart';
import '../../../features/auth/domain/app_access.dart';
import '../../../features/tasks/bloc/tasks_bloc.dart';
import '../../../features/tasks/bloc/tasks_event.dart';
import '../../../features/tasks/bloc/tasks_state.dart';
import '../../../features/tasks/domain/tasks_repository.dart';
import '../../../features/tasks/domain/task_model.dart';
import '../../../presentation/widgets/ledger_card.dart';
import '../../../presentation/widgets/ledger_segmented_control.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';
import '../../../presentation/widgets/ledger_spotlight.dart';
import '../../../presentation/widgets/expansible_widget.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../../presentation/widgets/ledger_fab.dart';
import '../../assistant/presentation/ledger_ai_assistant.dart';

part 'tasks_list.dart';
part 'tasks_forms.dart';
part 'tasks_calendar.dart';
part 'tasks_analysis.dart';
part 'tasks_widgets.dart';
part 'tasks_my.dart';
part 'unified_task_card.dart';

/// Входная точка планировщика задач с внедрением TasksBloc.
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageCubit>();
    try {
      context.read<TasksBloc>();
      return const TasksView();
    } catch (_) {
      return BlocProvider<TasksBloc>(
        create: (context) =>
            TasksBloc(context.read<TasksRepository>())..add(const LoadTasks()),
        child: const TasksView(),
      );
    }
  }
}

enum TaskSection { myTasks, allTasks, calendar, analytics, board }

enum _TasksHomeTab { overview, my, all, board }

String _taskSectionTitle(LanguageCubit language, TaskSection section) {
  return language.translate(switch (section) {
    TaskSection.myTasks => 'tasks_tab_my_tasks',
    TaskSection.allTasks => 'tasks_tab_all_tasks',
    TaskSection.calendar => 'tasks_tab_calendar',
    TaskSection.analytics => 'tasks_tab_analytics',
    TaskSection.board => 'tasks_tab_board',
  });
}

void _openTaskSection(
  BuildContext context,
  TaskSection section, {
  bool onlyOverdue = false,
}) {
  final bloc = context.read<TasksBloc>();
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: TaskSectionScreen(
          section: section,
          initialOnlyOverdue: onlyOverdue,
        ),
      ),
    ),
  );
}

int _priorityUrgencyRank(TaskPriority priority) => switch (priority) {
  TaskPriority.urgent => 0,
  TaskPriority.high => 1,
  TaskPriority.medium => 2,
  TaskPriority.low => 3,
};

mixin _TasksViewMixin<T extends StatefulWidget> on State<T> {
  // Filters state
  String _searchQuery = '';
  String? _selectedProjectId;
  TaskStatus? _selectedStatusFilter;
  bool _onlyOverdue = false;

  // Calendar state
  bool _isGanttMode = false;
  DateTime _calendarMonth = DateTime.now();
  DateTime? _selectedCalendarDay = DateTime.now();

  bool get _hasActiveFilters =>
      _searchQuery.isNotEmpty ||
      _selectedProjectId != null ||
      _onlyOverdue ||
      _selectedStatusFilter != null;

  void _clearTaskFilters() {
    _rebuild(() {
      _searchQuery = '';
      _selectedProjectId = null;
      _selectedStatusFilter = null;
      _onlyOverdue = false;
    });
  }

  Future<void> _refreshTasks(BuildContext context) async {
    final bloc = context.read<TasksBloc>();
    final loadDone = bloc.stream
        .firstWhere(
          (state) =>
              state is TasksError ||
              (state is TasksLoaded && !state.isRefreshing),
        )
        .timeout(const Duration(seconds: 15), onTimeout: () => bloc.state);
    bloc.add(const LoadTasks(forceRefresh: true));
    final afterLoad = await loadDone;
    if (afterLoad is TasksLoaded) {
      final myDone = bloc.stream
          .firstWhere(
            (state) =>
                state is TasksError ||
                (state is TasksLoaded && !state.isMyTasksLoading),
          )
          .timeout(const Duration(seconds: 15), onTimeout: () => bloc.state);
      bloc.add(const LoadMyTasks(forceRefresh: true));
      await myDone;
    }
  }

  void _rebuild([VoidCallback? fn]) {
    if (mounted) setState(fn ?? () {});
  }

  bool _canManageTasks(BuildContext context) {
    final authState = context.read<AuthBloc>().state;
    return authState is AuthAuthenticated &&
        authState.role.canManage(AppCapability.tasks);
  }

  List<Task> _getWorkloadTasks(TasksLoaded state) {
    return _getFilteredTasks(
      state.workloadTasks,
      applyProjectFilter: false,
    ).where((task) {
      if (_selectedProjectId == null || _selectedProjectId!.isEmpty) {
        return true;
      }
      if (task.isPersonal) return true;
      return task.projectId == _selectedProjectId;
    }).toList();
  }

  List<Task> _getFilteredTasks(
    List<Task> tasks, {
    bool applyProjectFilter = true,
  }) {
    final now = DateTime.now();
    return tasks.where((task) {
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchesTitle = task.title.toLowerCase().contains(query);
        final matchesDesc = task.description.toLowerCase().contains(query);
        final matchesAssignee =
            task.assigneeName?.toLowerCase().contains(query) ?? false;
        if (!matchesTitle && !matchesDesc && !matchesAssignee) return false;
      }
      if (applyProjectFilter &&
          _selectedProjectId != null &&
          _selectedProjectId!.isNotEmpty) {
        if (task.projectId != _selectedProjectId) return false;
      }
      if (_onlyOverdue) {
        final isDone = task.status == TaskStatus.done;
        final isOverdue = task.dueDate.isBefore(now) && !isDone;
        if (!isOverdue) return false;
      }
      return true;
    }).toList();
  }

  Widget _buildProjectFilterBar(
    BuildContext context,
    List<TaskProject> projects,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();

    return Container(
      height: 36,
      margin: const EdgeInsets.only(bottom: 8),
      child: ListView.separated(
        primary: false,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: projects.length + 1,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final isAll = index == 0;
          final project = isAll ? null : projects[index - 1];
          final isSelected = isAll
              ? (_selectedProjectId == null)
              : (_selectedProjectId == project!.id);

          return Material(
            color: isSelected ? colors.brand : colors.surface,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                _rebuild(() {
                  _selectedProjectId = isAll ? null : project!.id;
                });
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSelected ? colors.brand : colors.border,
                  ),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!isAll) ...[
                      Icon(
                        TablerIcons.folder,
                        size: LedgerIconSize.xs,
                        color: isSelected
                            ? colors.onBrand
                            : colors.textSecondary,
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      isAll
                          ? language.translate('tasks_filter_all_projects')
                          : project!.name,
                      style: textStyles.captionSans.copyWith(
                        color: isSelected ? colors.onBrand : colors.textPrimary,
                        fontWeight: isSelected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class TasksView extends StatefulWidget {
  const TasksView({super.key});

  @override
  State<TasksView> createState() => _TasksViewState();
}

class _TasksViewState extends State<TasksView> with _TasksViewMixin {
  var _visibleLoadScheduled = false;
  var _initialMyTasksRequested = false;
  _TasksHomeTab _activeTab = _TasksHomeTab.overview;
  final Set<_TasksHomeTab> _visitedTabs = {_TasksHomeTab.overview};

  void _selectTab(
    _TasksHomeTab tab, {
    bool? onlyOverdue,
    TaskStatus? statusFilter,
    bool resetStatusFilter = false,
  }) {
    HapticFeedback.selectionClick();
    setState(() {
      _activeTab = tab;
      _visitedTabs.add(tab);
      if (onlyOverdue != null) {
        _onlyOverdue = onlyOverdue;
      }
      if (resetStatusFilter) {
        _selectedStatusFilter = null;
      } else if (statusFilter != null) {
        _selectedStatusFilter = statusFilter;
      }
    });
    if (tab == _TasksHomeTab.my) {
      final bloc = context.read<TasksBloc>();
      final state = bloc.state;
      if (state is TasksLoaded &&
          !state.myTasksLoaded &&
          !state.isMyTasksLoading) {
        bloc.add(const LoadMyTasks());
      }
    }
  }

  String? _currentStoreName(BuildContext context) {
    try {
      return context.select<AuthBloc, String?>((bloc) {
        final auth = bloc.state;
        if (auth is AuthAuthenticated) {
          final name = auth.storeName?.trim();
          return (name != null && name.isNotEmpty) ? name : null;
        }
        return null;
      });
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_visibleLoadScheduled || !TickerMode.valuesOf(context).enabled) return;
    _visibleLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<TasksBloc>();
      final state = bloc.state;
      if (state is! TasksLoaded) {
        bloc.add(const LoadTasks());
      } else if (!state.myTasksLoaded && !state.isMyTasksLoading) {
        bloc.add(const LoadMyTasks());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final storeName = _currentStoreName(context);
    final canManage = _canManageTasks(context);

    return BlocConsumer<TasksBloc, TasksState>(
      listenWhen: (previous, current) {
        if (current is! TasksLoaded) return false;
        final becameLoadedWithoutMyTasks =
            !_initialMyTasksRequested &&
            previous is! TasksLoaded &&
            !current.myTasksLoaded &&
            !current.isMyTasksLoading;
        final hasNewMessage =
            current.actionMessage != null &&
            (previous is! TasksLoaded ||
                previous.actionMessage != current.actionMessage);
        return becameLoadedWithoutMyTasks || hasNewMessage;
      },
      listener: (context, state) {
        if (state is! TasksLoaded) return;
        if (!_initialMyTasksRequested &&
            !state.myTasksLoaded &&
            !state.isMyTasksLoading) {
          _initialMyTasksRequested = true;
          context.read<TasksBloc>().add(const LoadMyTasks());
        }
        final msg = state.actionMessage;
        if (msg == null) return;
        final text = msg.startsWith('tasks_') || msg.startsWith('error_')
            ? language.translate(msg)
            : language.translateMessage(msg);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(text)));
      },
      builder: (context, state) {
        if (state is TasksError) {
          return Scaffold(
            backgroundColor: colors.background,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      TablerIcons.alert_triangle,
                      color: colors.accentRed,
                      size: LedgerIconSize.empty,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      language.translateMessage(state.message),
                      style: textStyles.bodySans,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        context.read<TasksBloc>().add(const LoadTasks());
                      },
                      child: Text(language.translate('tasks_retry')),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final loadedState = state is TasksLoaded ? state : null;

        return Scaffold(
          backgroundColor: colors.background,
          floatingActionButtonLocation: kLedgerShellFabLocation,
          floatingActionButton: const LedgerAiFloatingButton(),
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  language.translate('nav_tasks'),
                  style: textStyles.h1Sans.copyWith(
                    fontSize: context.fontSize(19),
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
                if (storeName != null)
                  Text(
                    storeName,
                    style: textStyles.smallSans.copyWith(
                      color: colors.textSecondary,
                      height: 1.15,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
              ],
            ),
            actions: [
              if (canManage)
                IconButton(
                  tooltip: language.translate('tasks_projects_title'),
                  onPressed: loadedState == null
                      ? null
                      : () => _showManageProjectsBottomSheet(
                          context,
                          loadedState.projects,
                        ),
                  icon: Badge(
                    isLabelVisible: _selectedProjectId != null,
                    smallSize: 8,
                    backgroundColor: colors.brand,
                    child: Icon(
                      TablerIcons.folder,
                      size: LedgerIconSize.lg,
                      color: colors.brand,
                    ),
                  ),
                ),
              IconButton(
                tooltip: language.translate(
                  _activeTab == _TasksHomeTab.my || !canManage
                      ? 'tasks_my_new'
                      : 'tasks_add_title',
                ),
                onPressed: loadedState == null
                    ? null
                    : () {
                        if (_activeTab == _TasksHomeTab.my || !canManage) {
                          _showPersonalTaskSheet(context);
                        } else {
                          _showAddTaskBottomSheet(
                            context,
                            loadedState.projects,
                            loadedState.assignees,
                          );
                        }
                      },
                icon: Icon(
                  TablerIcons.plus,
                  size: LedgerIconSize.lg,
                  color: colors.brand,
                ),
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(loadedState == null ? 1 : 49),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loadedState != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: LedgerSegmentedControl<_TasksHomeTab>(
                        height: 38,
                        selectedValue: _activeTab,
                        onValueChanged: (tab) => _selectTab(tab),
                        segments: [
                          LedgerSegmentItem(
                            value: _TasksHomeTab.overview,
                            label: language.translate('tasks_seg_overview'),
                          ),
                          LedgerSegmentItem(
                            value: _TasksHomeTab.my,
                            label: language.translate('tasks_tab_my'),
                          ),
                          LedgerSegmentItem(
                            value: _TasksHomeTab.all,
                            label: language.translate('tasks_filter_all'),
                          ),
                          LedgerSegmentItem(
                            value: _TasksHomeTab.board,
                            label: language.translate('tasks_tab_board'),
                          ),
                        ],
                      ),
                    ),
                  Container(height: 1, color: colors.border),
                ],
              ),
            ),
          ),
          body: loadedState == null
              ? const TasksOverviewShimmer()
              : IndexedStack(
                  index: _activeTab.index,
                  children: [
                    _buildTasksOverviewHub(context, loadedState, canManage),
                    _visitedTabs.contains(_TasksHomeTab.my)
                        ? _buildEmbeddedMyTab(context, loadedState)
                        : const SizedBox.shrink(),
                    _visitedTabs.contains(_TasksHomeTab.all)
                        ? _buildEmbeddedAllTab(context, loadedState)
                        : const SizedBox.shrink(),
                    _visitedTabs.contains(_TasksHomeTab.board)
                        ? _buildEmbeddedBoardTab(context, loadedState)
                        : const SizedBox.shrink(),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildEmbeddedMyTab(BuildContext context, TasksLoaded state) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TasksSearchFilterBar(
          searchQuery: _searchQuery,
          onSearchChanged: (value) {
            if (!mounted || _searchQuery == value) return;
            setState(() => _searchQuery = value);
          },
          onlyOverdue: _onlyOverdue,
          onOverdueChanged: (value) {
            if (!mounted || _onlyOverdue == value) return;
            setState(() => _onlyOverdue = value);
          },
        ),
        Expanded(child: _buildMyTasksTab(context, state, embedded: true)),
      ],
    );
  }

  Widget _buildEmbeddedAllTab(BuildContext context, TasksLoaded state) {
    final filteredTasks = _getFilteredTasks(state.tasks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TasksSearchFilterBar(
          searchQuery: _searchQuery,
          onSearchChanged: (value) {
            if (!mounted || _searchQuery == value) return;
            setState(() => _searchQuery = value);
          },
          onlyOverdue: _onlyOverdue,
          onOverdueChanged: (value) {
            if (!mounted || _onlyOverdue == value) return;
            setState(() => _onlyOverdue = value);
          },
        ),
        if (state.projects.isNotEmpty)
          _buildProjectFilterBar(context, state.projects),
        Expanded(
          child: _buildAllTasksTab(
            context,
            filteredTasks,
            state.projects,
            state.assignees,
            state.pendingStatusTaskIds,
          ),
        ),
      ],
    );
  }

  Widget _buildEmbeddedBoardTab(BuildContext context, TasksLoaded state) {
    final filteredTasks = _getFilteredTasks(state.tasks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.projects.isNotEmpty) ...[
          const SizedBox(height: 10),
          _buildProjectFilterBar(context, state.projects),
        ],
        Expanded(
          child: _buildBoardTab(
            context,
            filteredTasks,
            state.pendingStatusTaskIds,
            state.projects,
            state.assignees,
          ),
        ),
      ],
    );
  }

  Widget _buildTasksOverviewHub(
    BuildContext context,
    TasksLoaded state,
    bool canManage,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final now = DateTime.now();

    final totalTasks = state.tasks.length;
    final completedTasks = state.tasks
        .where((t) => t.status == TaskStatus.done)
        .length;
    final activeTasksCount = totalTasks - completedTasks;
    final reviewCount = state.tasks
        .where((t) => t.status == TaskStatus.review)
        .length;
    final overdueTasks = state.tasks
        .where((t) => t.dueDate.isBefore(now) && t.status != TaskStatus.done)
        .toList();
    final progress = totalTasks > 0 ? (completedTasks / totalTasks) : 0.0;
    final progressPct = (progress * 100).round();

    final myIds = <String>{
      for (final t in state.myTasks) t.id,
      for (final t in state.assignedToMe) t.id,
    };
    final myTasksCount = myIds.length;
    final myOverdueCount =
        [
              ...state.myTasks,
              ...state.assignedToMe.where(
                (t) => state.myTasks.every((m) => m.id != t.id),
              ),
            ]
            .where(
              (t) => t.dueDate.isBefore(now) && t.status != TaskStatus.done,
            )
            .length;

    // Sort so unfinished overdue / urgent tasks appear first in "Urgent & recent"
    final prioritizedTasks = List<Task>.from(state.tasks)
      ..sort((a, b) {
        final aDone = a.status == TaskStatus.done ? 1 : 0;
        final bDone = b.status == TaskStatus.done ? 1 : 0;
        if (aDone != bDone) return aDone.compareTo(bDone);
        final aOverdue = a.dueDate.isBefore(now) && aDone == 0 ? 0 : 1;
        final bOverdue = b.dueDate.isBefore(now) && bDone == 0 ? 0 : 1;
        if (aOverdue != bOverdue) return aOverdue.compareTo(bOverdue);
        final pCmp = _priorityUrgencyRank(
          a.priority,
        ).compareTo(_priorityUrgencyRank(b.priority));
        if (pCmp != 0) return pCmp;
        return a.dueDate.compareTo(b.dueDate);
      });
    final recentTasks = prioritizedTasks.take(5).toList();

    final hasOverdue = overdueTasks.isNotEmpty;
    final heroCaption = hasOverdue
        ? language.translate(
            'tasks_hero_overdue_caption',
            params: {
              'percent': '$progressPct',
              'count': '${overdueTasks.length}',
            },
          )
        : totalTasks > 0
        ? language.translate(
            'tasks_hero_done_caption',
            params: {'percent': '$progressPct'},
          )
        : language.translate('tasks_no_tasks');

    final quickActions = <(IconData, String, VoidCallback)>[
      (
        TablerIcons.user_check,
        language.translate('tasks_tab_my'),
        () => _selectTab(_TasksHomeTab.my),
      ),
      (
        TablerIcons.list_details,
        language.translate('tasks_tab_all_tasks'),
        () => _selectTab(
          _TasksHomeTab.all,
          onlyOverdue: false,
          resetStatusFilter: true,
        ),
      ),
      (
        TablerIcons.layout_kanban,
        language.translate('tasks_tab_board'),
        () => _selectTab(_TasksHomeTab.board),
      ),
      (
        TablerIcons.calendar_time,
        language.translate('tasks_tab_calendar'),
        () => _openTaskSection(context, TaskSection.calendar),
      ),
      (
        TablerIcons.chart_dots_3,
        language.translate('tasks_tab_analytics'),
        () => _openTaskSection(context, TaskSection.analytics),
      ),
      if (hasOverdue)
        (
          TablerIcons.alert_triangle,
          language.translate('tasks_overdue'),
          () => _selectTab(
            _TasksHomeTab.all,
            onlyOverdue: true,
            resetStatusFilter: true,
          ),
        ),
      if (canManage)
        (
          TablerIcons.folder,
          language.translate('tasks_projects_short'),
          () => _showManageProjectsBottomSheet(context, state.projects),
        ),
    ];

    final sections = <(IconData, String, String, VoidCallback)>[
      (
        TablerIcons.calendar_time,
        language.translate('tasks_tab_calendar'),
        language.translate('tasks_calendar_gantt'),
        () => _openTaskSection(context, TaskSection.calendar),
      ),
      (
        TablerIcons.chart_dots_3,
        language.translate('tasks_tab_analytics'),
        language.translate('tasks_ai_insights'),
        () => _openTaskSection(context, TaskSection.analytics),
      ),
      (
        TablerIcons.layout_kanban,
        language.translate('tasks_tab_board'),
        language.translate('tasks_tab_board_hint'),
        () => _selectTab(_TasksHomeTab.board),
      ),
      if (canManage)
        (
          TablerIcons.folder,
          language.translate('tasks_projects_short'),
          language.translate(
            'tasks_projects_count',
            params: {'count': '${state.projects.length}'},
          ),
          () => _showManageProjectsBottomSheet(context, state.projects),
        )
      else
        (
          TablerIcons.user_check,
          language.translate('tasks_tab_my_tasks'),
          language.translate(
            'tasks_count_items',
            params: {'count': '$myTasksCount'},
          ),
          () => _selectTab(_TasksHomeTab.my),
        ),
    ];

    return RefreshIndicator(
      onRefresh: () => _refreshTasks(context),
      child: SingleChildScrollView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + kLiquidNavClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Unified Progress Hero (exact same card as Панель & Касса)
            LedgerHero(
              onTap: () => _selectTab(
                _TasksHomeTab.all,
                onlyOverdue: false,
                resetStatusFilter: true,
              ),
              label: language.translate('tasks_progress_title'),
              value: '$completedTasks / $totalTasks',
              caption: heroCaption,
              captionColor: hasOverdue
                  ? colors.accentRed
                  : totalTasks > 0
                  ? colors.accentGreen
                  : colors.textSecondary,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LedgerIconBadge(
                    icon: TablerIcons.checkbox,
                    color: colors.brand,
                    size: 40,
                    iconSize: LedgerIconSize.nav,
                  ),
                  Icon(
                    TablerIcons.chevron_right,
                    size: LedgerIconSize.sm,
                    color: colors.textTooltip,
                  ),
                ],
              ),
              footer: Column(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: colors.border.withValues(alpha: 0.4),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        hasOverdue ? colors.accentAmber : colors.brand,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Divider(height: 1, thickness: 1, color: colors.border),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _selectTab(_TasksHomeTab.my),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  language.translate('tasks_tab_my_tasks'),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$myTasksCount',
                                  style: textStyles.bodyMono.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 28,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: colors.border,
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () =>
                              _openTaskSection(context, TaskSection.analytics),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  language.translate('tasks_hero_completion'),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$progressPct%',
                                  style: textStyles.bodyMono.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: progressPct >= 70
                                        ? colors.accentGreen
                                        : colors.brand,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. Primary Actions Row
            if (canManage)
              LedgerPairRow(
                gap: 10,
                left: ElevatedButton.icon(
                  onPressed: () => _showPersonalTaskSheet(context),
                  icon: const Icon(TablerIcons.plus, size: LedgerIconSize.md),
                  label: Text(
                    language.translate('tasks_fab_personal'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                right: OutlinedButton.icon(
                  onPressed: () => _showAddTaskBottomSheet(
                    context,
                    state.projects,
                    state.assignees,
                  ),
                  icon: Icon(
                    TablerIcons.users_group,
                    size: LedgerIconSize.md,
                    color: colors.brand,
                  ),
                  label: Text(
                    language.translate('tasks_fab_team'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              )
            else
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _showPersonalTaskSheet(context),
                  icon: const Icon(TablerIcons.plus, size: LedgerIconSize.md),
                  label: Text(
                    language.translate('tasks_my_new'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            const SizedBox(height: 12),

            // 4. Symmetric KPI Pair (identical rhythm to Панель & Касса)
            LedgerPairRow(
              gap: 12,
              left: LedgerMetricTile(
                icon: TablerIcons.clock_hour_4,
                iconColor: colors.brand,
                label: language.translate('tasks_kpi_active'),
                value: '$activeTasksCount',
                delta: reviewCount > 0
                    ? language.translate(
                        'tasks_kpi_review_delta',
                        params: {'count': '$reviewCount'},
                      )
                    : null,
                deltaColor: colors.accentAmber,
                onTap: () => _selectTab(
                  _TasksHomeTab.all,
                  onlyOverdue: false,
                  resetStatusFilter: true,
                ),
              ),
              right: LedgerMetricTile(
                icon: hasOverdue
                    ? TablerIcons.alert_triangle
                    : TablerIcons.circle_check,
                iconColor: hasOverdue ? colors.accentRed : colors.accentGreen,
                label: language.translate('tasks_overdue'),
                value: '${overdueTasks.length}',
                delta: myOverdueCount > 0
                    ? language.translate(
                        'tasks_kpi_my_overdue_delta',
                        params: {'count': '$myOverdueCount'},
                      )
                    : language.translate('tasks_kpi_on_track_short'),
                deltaColor: myOverdueCount > 0
                    ? colors.accentRed
                    : colors.accentGreen,
                onTap: () => _selectTab(
                  _TasksHomeTab.all,
                  onlyOverdue: hasOverdue,
                  resetStatusFilter: true,
                ),
              ),
            ),
            const SizedBox(height: 16),

            // 5. Quick Access Strip (identical style to Панель & Касса)
            Text(
              language.translate('tasks_quick_actions'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                primary: false,
                scrollDirection: Axis.horizontal,
                itemCount: quickActions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final action = quickActions[index];
                  return Material(
                    color: colors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: BorderSide(color: colors.border),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        action.$3();
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              action.$1,
                              size: LedgerIconSize.sm,
                              color: colors.brand,
                            ),
                            const SizedBox(width: 7),
                            Text(
                              action.$2,
                              style: textStyles.captionSans.copyWith(
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 20),

            // 6. Tasks Sections Grid (symmetric 2x2 LedgerReportTile, zero orphan tiles)
            Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: colors.brand.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    TablerIcons.layout_grid,
                    size: LedgerIconSize.md,
                    color: colors.brand,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.translate('tasks_sections_title'),
                        style: textStyles.h2Sans.copyWith(
                          fontSize: context.fontSize(16),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        language.translate('tasks_sections_subtitle'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                          fontSize: context.fontSize(11),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < sections.length; i += 2)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i + 2 < sections.length ? 10 : 0,
                ),
                child: LedgerPairRow(
                  gap: 10,
                  left: LedgerReportTile(
                    icon: sections[i].$1,
                    title: sections[i].$2,
                    subtitle: sections[i].$3,
                    onTap: sections[i].$4,
                  ),
                  right: i + 1 < sections.length
                      ? LedgerReportTile(
                          icon: sections[i + 1].$1,
                          title: sections[i + 1].$2,
                          subtitle: sections[i + 1].$3,
                          onTap: sections[i + 1].$4,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            const SizedBox(height: 20),

            // 7. Recent & Urgent Tasks Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    language.translate('tasks_recent_urgent'),
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _selectTab(
                    _TasksHomeTab.all,
                    onlyOverdue: false,
                    resetStatusFilter: true,
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    children: [
                      Text(
                        language.translate('common_view_all'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.brand,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        TablerIcons.arrow_right,
                        size: LedgerIconSize.xs,
                        color: colors.brand,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 8. Urgent & Recent Tasks List
            if (recentTasks.isEmpty)
              LedgerCard(
                borderRadius: 12,
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    Icon(
                      TablerIcons.clipboard_list,
                      size: LedgerIconSize.empty,
                      color: colors.textTooltip,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      language.translate('tasks_no_tasks'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              )
            else
              ...recentTasks.map(
                (task) => UnifiedTaskCard(
                  key: ValueKey('hub-${task.id}'),
                  task: task,
                  isPersonal: task.isPersonal,
                  isPending: state.pendingStatusTaskIds.contains(task.id),
                  canManage: canManage || task.isPersonal,
                  onTap: task.isPersonal
                      ? () => _showPersonalTaskSheet(context, editing: task)
                      : canManage
                      ? () => _showEditTaskBottomSheet(
                          context,
                          task,
                          state.projects,
                          state.assignees,
                        )
                      : null,
                  onStatusChanged: (isDone) {
                    if (state.pendingStatusTaskIds.contains(task.id)) return;
                    final nextStatus = isDone
                        ? TaskStatus.done
                        : TaskStatus.todo;
                    if (task.isPersonal) {
                      context.read<TasksBloc>().add(
                        UpdatePersonalTaskRequested(
                          taskId: task.id,
                          input: PersonalTaskInput(
                            title: task.title,
                            description: task.description.isEmpty
                                ? null
                                : task.description,
                            dueDate: task.dueDate,
                            priority: task.priority,
                            status: nextStatus,
                          ),
                        ),
                      );
                    } else {
                      context.read<TasksBloc>().add(
                        UpdateTaskStatusRequested(
                          taskId: task.id,
                          status: nextStatus,
                        ),
                      );
                    }
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class TaskSectionScreen extends StatefulWidget {
  final TaskSection section;
  final bool initialOnlyOverdue;
  const TaskSectionScreen({
    super.key,
    required this.section,
    this.initialOnlyOverdue = false,
  });

  @override
  State<TaskSectionScreen> createState() => _TaskSectionScreenState();
}

class _TaskSectionScreenState extends State<TaskSectionScreen>
    with _TasksViewMixin {
  @override
  void initState() {
    super.initState();
    _onlyOverdue = widget.initialOnlyOverdue;
    if (widget.section == TaskSection.analytics) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<TasksBloc>().add(const LoadTaskAnalytics());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final canManage = _canManageTasks(context);

    return BlocBuilder<TasksBloc, TasksState>(
      builder: (context, state) {
        if (state is! TasksLoaded) {
          return Scaffold(
            backgroundColor: colors.background,
            appBar: AppBar(
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0,
              leading: const BackButton(),
              title: Text(
                _taskSectionTitle(language, widget.section),
                style: textStyles.h2Sans.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(height: 1, color: colors.border),
              ),
            ),
            body: switch (widget.section) {
              TaskSection.calendar => const TasksCalendarShimmer(),
              TaskSection.analytics => const TasksAnalyticsShimmer(),
              TaskSection.myTasks => const TasksMyShimmer(),
              TaskSection.board => const CrmFunnelShimmer(),
              TaskSection.allTasks => const LedgerListShimmer(itemCount: 6),
            },
          );
        }

        final filteredTasks = _getFilteredTasks(state.tasks);
        final workloadTasks = _getWorkloadTasks(state);

        Widget? fab;
        if (widget.section == TaskSection.myTasks) {
          fab = LedgerFab(
            heroTag: 'task_my_fab',
            onPressed: () => _showPersonalTaskSheet(context),
            icon: TablerIcons.plus,
            label: language.translate('tasks_fab_personal'),
          );
        } else if (widget.section == TaskSection.allTasks && canManage) {
          fab = LedgerFab(
            heroTag: 'task_team_fab',
            onPressed: () => _showAddTaskBottomSheet(
              context,
              state.projects,
              state.assignees,
            ),
            icon: TablerIcons.plus,
            label: language.translate('tasks_fab_team'),
          );
        }

        return Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            leading: const BackButton(),
            title: Text(
              _taskSectionTitle(language, widget.section),
              style: textStyles.h2Sans.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: colors.border),
            ),
          ),
          floatingActionButton: fab,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.section == TaskSection.myTasks ||
                  widget.section == TaskSection.allTasks)
                _TasksSearchFilterBar(
                  searchQuery: _searchQuery,
                  onSearchChanged: (value) {
                    if (!mounted || _searchQuery == value) return;
                    setState(() => _searchQuery = value);
                  },
                  onlyOverdue: _onlyOverdue,
                  onOverdueChanged: (value) {
                    if (!mounted || _onlyOverdue == value) return;
                    setState(() => _onlyOverdue = value);
                  },
                ),
              if (widget.section == TaskSection.allTasks &&
                  state.projects.isNotEmpty)
                _buildProjectFilterBar(context, state.projects),
              Expanded(
                child: switch (widget.section) {
                  TaskSection.myTasks => _buildMyTasksTab(context, state),
                  TaskSection.allTasks => _buildAllTasksTab(
                    context,
                    filteredTasks,
                    state.projects,
                    state.assignees,
                    state.pendingStatusTaskIds,
                  ),
                  TaskSection.calendar => _buildCalendarTab(
                    context,
                    workloadTasks,
                    state.projects,
                    state.assignees,
                  ),
                  TaskSection.analytics => _buildAnalysisTab(
                    context,
                    state.overloaded,
                    state.criticalPath,
                    isLoading: state.isAnalyticsLoading,
                    isLoaded: state.analyticsLoaded,
                    error: state.analyticsError,
                  ),
                  TaskSection.board => _buildBoardTab(
                    context,
                    filteredTasks,
                    state.pendingStatusTaskIds,
                    state.projects,
                    state.assignees,
                  ),
                },
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TasksSearchFilterBar extends StatefulWidget {
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final bool onlyOverdue;
  final ValueChanged<bool> onOverdueChanged;

  const _TasksSearchFilterBar({
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onlyOverdue,
    required this.onOverdueChanged,
  });

  @override
  State<_TasksSearchFilterBar> createState() => _TasksSearchFilterBarState();
}

class _TasksSearchFilterBarState extends State<_TasksSearchFilterBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.searchQuery);
  }

  @override
  void didUpdateWidget(covariant _TasksSearchFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != _controller.text.trim()) {
      _controller.value = TextEditingValue(
        text: widget.searchQuery,
        selection: TextSelection.collapsed(offset: widget.searchQuery.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _clear() {
    _controller.clear();
    widget.onSearchChanged('');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final hasQuery = _controller.text.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 44,
              child: TextField(
                controller: _controller,
                style: textStyles.bodySans.copyWith(fontSize: 14),
                textInputAction: TextInputAction.search,
                onChanged: (val) => widget.onSearchChanged(val.trim()),
                decoration: InputDecoration(
                  hintText: language.translate('tasks_search_hint'),
                  hintStyle: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                  filled: true,
                  fillColor: colors.surface,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  prefixIcon: Icon(
                    TablerIcons.search,
                    size: LedgerIconSize.md,
                    color: hasQuery ? colors.brand : colors.textSecondary,
                  ),
                  suffixIcon: hasQuery
                      ? IconButton(
                          onPressed: _clear,
                          icon: Icon(
                            TablerIcons.x,
                            size: LedgerIconSize.sm,
                            color: colors.textSecondary,
                          ),
                          visualDensity: VisualDensity.compact,
                        )
                      : null,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: colors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(
                      color: hasQuery ? colors.brand : colors.border,
                    ),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: BorderSide(color: colors.brand, width: 1.5),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Material(
            color: widget.onlyOverdue
                ? colors.accentRed.withValues(alpha: 0.08)
                : colors.surface,
            borderRadius: BorderRadius.circular(10),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                widget.onOverdueChanged(!widget.onlyOverdue);
              },
              borderRadius: BorderRadius.circular(10),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: widget.onlyOverdue
                        ? colors.accentRed
                        : colors.border,
                  ),
                ),
                alignment: Alignment.center,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      TablerIcons.alert_triangle,
                      size: LedgerIconSize.sm,
                      color: widget.onlyOverdue
                          ? colors.accentRed
                          : colors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      language.translate('tasks_overdue'),
                      style: textStyles.captionSans.copyWith(
                        color: widget.onlyOverdue
                            ? colors.accentRed
                            : colors.textPrimary,
                        fontWeight: widget.onlyOverdue
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
