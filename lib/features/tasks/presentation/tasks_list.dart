part of 'tasks_screen.dart';

extension _TasksListBuilders on _TasksViewMixin {
  Widget _buildAllTasksTab(
    BuildContext context,
    List<Task> allTasks,
    List<TaskProject> projects,
    List<TaskAssignee> assignees,
    Set<String> pendingTaskIds,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final canManage = _canManageTasks(context);

    final todoCount = allTasks.where((t) => t.status == TaskStatus.todo).length;
    final inProgressCount = allTasks
        .where((t) => t.status == TaskStatus.inProgress)
        .length;
    final reviewCount = allTasks
        .where((t) => t.status == TaskStatus.review)
        .length;
    final doneCount = allTasks.where((t) => t.status == TaskStatus.done).length;

    // Filter tasks by active status filter chip
    final tasks = allTasks.where((t) {
      if (_selectedStatusFilter != null && t.status != _selectedStatusFilter) {
        return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: () => _refreshTasks(context),
      child: ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          6,
          16,
          16 + kLiquidNavClearance,
        ),
        children: [
          // 1. Status Filter Chips Row
          SingleChildScrollView(
            primary: false,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildStatusFilterChip(
                  context,
                  label: language.translate('tasks_filter_all_status'),
                  count: allTasks.length,
                  isSelected: _selectedStatusFilter == null,
                  onTap: () => _rebuild(() => _selectedStatusFilter = null),
                ),
                const SizedBox(width: 8),
                _buildStatusFilterChip(
                  context,
                  label: language.translate('tasks_tab_new'),
                  count: todoCount,
                  isSelected: _selectedStatusFilter == TaskStatus.todo,
                  onTap: () =>
                      _rebuild(() => _selectedStatusFilter = TaskStatus.todo),
                ),
                const SizedBox(width: 8),
                _buildStatusFilterChip(
                  context,
                  label: language.translate('tasks_tab_in_progress'),
                  count: inProgressCount,
                  isSelected: _selectedStatusFilter == TaskStatus.inProgress,
                  onTap: () => _rebuild(
                    () => _selectedStatusFilter = TaskStatus.inProgress,
                  ),
                ),
                const SizedBox(width: 8),
                _buildStatusFilterChip(
                  context,
                  label: language.translate('tasks_tab_review'),
                  count: reviewCount,
                  isSelected: _selectedStatusFilter == TaskStatus.review,
                  onTap: () =>
                      _rebuild(() => _selectedStatusFilter = TaskStatus.review),
                ),
                const SizedBox(width: 8),
                _buildStatusFilterChip(
                  context,
                  label: language.translate('tasks_tab_done'),
                  count: doneCount,
                  isSelected: _selectedStatusFilter == TaskStatus.done,
                  onTap: () =>
                      _rebuild(() => _selectedStatusFilter = TaskStatus.done),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // 2. Task Cards List or Empty State
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: LedgerCard(
                borderRadius: 12,
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      TablerIcons.clipboard_list,
                      size: LedgerIconSize.empty,
                      color: colors.textTooltip,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      language.translate('tasks_empty'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_hasActiveFilters) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _clearTaskFilters,
                        icon: const Icon(
                          TablerIcons.x,
                          size: LedgerIconSize.sm,
                        ),
                        label: Text(language.translate('tasks_filters_reset')),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            ...tasks.map((task) {
              final isPending = pendingTaskIds.contains(task.id);
              return UnifiedTaskCard(
                key: ValueKey('all-${task.id}'),
                task: task,
                isPersonal: false,
                canManage: canManage,
                isPending: isPending,
                onTap: canManage
                    ? () => _showEditTaskBottomSheet(
                        context,
                        task,
                        projects,
                        assignees,
                      )
                    : null,
                onStatusChanged: canManage
                    ? (val) {
                        if (isPending) return;
                        final nextStatus = val
                            ? TaskStatus.done
                            : TaskStatus.todo;
                        context.read<TasksBloc>().add(
                          UpdateTaskStatusRequested(
                            taskId: task.id,
                            status: nextStatus,
                          ),
                        );
                      }
                    : null,
              );
            }),
        ],
      ),
    );
  }

  Widget _buildStatusFilterChip(
    BuildContext context, {
    required String label,
    required int count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    return Material(
      color: isSelected ? colors.brand : colors.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? colors.brand : colors.border,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: textStyles.captionSans.copyWith(
                  color: isSelected ? colors.onBrand : colors.textPrimary,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: isSelected
                      ? colors.onBrand.withValues(alpha: 0.25)
                      : colors.surfaceNested,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: textStyles.captionSans.copyWith(
                    color: isSelected ? colors.onBrand : colors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPriorityChips(
    BuildContext context, {
    required TaskPriority selectedPriority,
    required ValueChanged<TaskPriority> onSelected,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: TaskPriority.values.map((priority) {
        final isSelected = selectedPriority == priority;

        final priorityColor = switch (priority) {
          TaskPriority.urgent => colors.accentRed,
          TaskPriority.high => colors.accentAmber,
          TaskPriority.low => colors.accentGreen,
          TaskPriority.medium => colors.brand,
        };

        return ChoiceChip(
          label: Text(language.translate(priority.localizationKey)),
          selected: isSelected,
          onSelected: (val) {
            if (val) onSelected(priority);
          },
          selectedColor: priorityColor,
          backgroundColor: colors.surface,
          checkmarkColor: colors.onBrand,
          labelStyle: textStyles.captionSans.copyWith(
            color: isSelected ? colors.onBrand : colors.textPrimary,
            fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
            fontSize: 12,
          ),
          side: BorderSide(color: isSelected ? priorityColor : colors.border),
        );
      }).toList(),
    );
  }

  Widget _buildBoardTab(
    BuildContext context,
    List<Task> allTasks,
    Set<String> pendingTaskIds,
    List<TaskProject> projects,
    List<TaskAssignee> assignees,
  ) {
    final canManage = _canManageTasks(context);
    final boardTasks = allTasks.where((t) => !t.isPersonal).toList();
    const statuses = TaskStatus.values;

    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = context.layout;
        final colWidth = layout.funnelColumnWidth(constraints.maxWidth);
        final bottomClearance = math.max(
          layout.funnelBottomPadding,
          16.0 + kLiquidNavClearance,
        );
        return RefreshIndicator(
          onRefresh: () => _refreshTasks(context),
          child: ListView(
            primary: false,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            children: [
              SizedBox(
                height: constraints.maxHeight,
                child: ListView.separated(
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    12,
                    16,
                    bottomClearance,
                  ),
                  itemCount: statuses.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final status = statuses[index];
                    final column = boardTasks
                        .where((t) => t.status == status)
                        .toList();
                    return SizedBox(
                      width: colWidth,
                      child: _BoardColumn(
                        status: status,
                        statusIndex: index,
                        tasks: column,
                        pendingTaskIds: pendingTaskIds,
                        canManage: canManage,
                        onOpenTask: canManage
                            ? (task) => _showEditTaskBottomSheet(
                                context,
                                task,
                                projects,
                                assignees,
                              )
                            : null,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

({Color bg, Color fg}) _boardStatusColors(BuildContext context, TaskStatus s) {
  final colors = context.colors;
  return switch (s) {
    TaskStatus.done => (
      bg: colors.accentGreen.withValues(alpha: 0.1),
      fg: colors.accentGreen,
    ),
    TaskStatus.review => (
      bg: colors.accentAmber.withValues(alpha: 0.1),
      fg: colors.accentAmber,
    ),
    TaskStatus.inProgress => (
      bg: colors.brand.withValues(alpha: 0.08),
      fg: colors.brand,
    ),
    TaskStatus.todo => (bg: colors.border, fg: colors.textPrimary),
  };
}

class _BoardColumn extends StatelessWidget {
  const _BoardColumn({
    required this.status,
    required this.statusIndex,
    required this.tasks,
    required this.pendingTaskIds,
    required this.canManage,
    this.onOpenTask,
  });

  final TaskStatus status;
  final int statusIndex;
  final List<Task> tasks;
  final Set<String> pendingTaskIds;
  final bool canManage;
  final ValueChanged<Task>? onOpenTask;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final sc = _boardStatusColors(context, status);

    return DragTarget<Task>(
      onWillAcceptWithDetails: (details) =>
          canManage && details.data.status != status,
      onAcceptWithDetails: (details) {
        context.read<TasksBloc>().add(
          UpdateTaskStatusRequested(taskId: details.data.id, status: status),
        );
      },
      builder: (context, candidate, rejected) {
        final highlighting = candidate.isNotEmpty;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
          decoration: BoxDecoration(
            color: highlighting
                ? colors.brand.withValues(alpha: 0.06)
                : colors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highlighting ? colors.brand : colors.border,
              width: highlighting ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      language.translate(status.localizationKey),
                      style: textStyles.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: sc.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${tasks.length}',
                      style: textStyles.captionSans.copyWith(
                        color: sc.fg,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
              if (canManage) ...[
                const SizedBox(height: 2),
                Text(
                  language.translate('tasks_board_drag_hint'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textTooltip,
                    fontSize: 11,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              const SizedBox(height: 8),
              Expanded(
                child: tasks.isEmpty
                    ? Center(
                        child: Text(
                          language.translate('tasks_board_empty_column'),
                          style: textStyles.captionSans.copyWith(
                            color: colors.textSecondary,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        primary: false,
                        padding: EdgeInsets.zero,
                        itemCount: tasks.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          final task = tasks[i];
                          return _BoardTaskCard(
                            task: task,
                            pending: pendingTaskIds.contains(task.id),
                            canMove: canManage,
                            onOpen: onOpenTask == null
                                ? null
                                : () => onOpenTask!(task),
                            onBack: statusIndex == 0
                                ? null
                                : () => context.read<TasksBloc>().add(
                                    UpdateTaskStatusRequested(
                                      taskId: task.id,
                                      status:
                                          TaskStatus.values[statusIndex - 1],
                                    ),
                                  ),
                            onForward:
                                statusIndex == TaskStatus.values.length - 1
                                ? null
                                : () => context.read<TasksBloc>().add(
                                    UpdateTaskStatusRequested(
                                      taskId: task.id,
                                      status:
                                          TaskStatus.values[statusIndex + 1],
                                    ),
                                  ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _BoardTaskCard extends StatelessWidget {
  const _BoardTaskCard({
    required this.task,
    required this.pending,
    required this.canMove,
    this.onOpen,
    this.onBack,
    this.onForward,
  });

  final Task task;
  final bool pending;
  final bool canMove;
  final VoidCallback? onOpen;
  final VoidCallback? onBack;
  final VoidCallback? onForward;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final isDone = task.status == TaskStatus.done;
    final isOverdue = !isDone && task.dueDate.isBefore(DateTime.now());
    final priorityColor = switch (task.priority) {
      TaskPriority.urgent => colors.accentRed,
      TaskPriority.high => colors.accentAmber,
      TaskPriority.low => colors.accentGreen,
      TaskPriority.medium => colors.brand,
    };

    final card = Material(
      color: colors.surfaceNested,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onOpen,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isOverdue
                  ? colors.accentRed.withValues(alpha: 0.4)
                  : colors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    margin: const EdgeInsets.only(top: 5, right: 8),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: priorityColor,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      task.title,
                      style: textStyles.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (task.assigneeName != null &&
                      task.assigneeName!.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          TablerIcons.user,
                          size: LedgerIconSize.xs,
                          color: colors.textSecondary,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          task.assigneeName!,
                          style: textStyles.captionSans.copyWith(
                            color: colors.textSecondary,
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        TablerIcons.calendar,
                        size: LedgerIconSize.xs,
                        color: isOverdue
                            ? colors.accentRed
                            : colors.textTooltip,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _formatLocalizedCompactDate(language, task.dueDate),
                        style: textStyles.captionSans.copyWith(
                          color: isOverdue
                              ? colors.accentRed
                              : colors.textTooltip,
                          fontWeight: isOverdue
                              ? FontWeight.w600
                              : FontWeight.w400,
                          fontSize: 11.5,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (canMove) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: pending ? null : onBack,
                      icon: Icon(
                        TablerIcons.chevron_left,
                        size: LedgerIconSize.md,
                        color: onBack == null || pending
                            ? colors.textTooltip
                            : colors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (pending)
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: pending ? null : onForward,
                      icon: Icon(
                        TablerIcons.chevron_right,
                        size: LedgerIconSize.md,
                        color: onForward == null || pending
                            ? colors.textTooltip
                            : colors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );

    if (!canMove || pending) return card;

    return LongPressDraggable<Task>(
      data: task,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(width: 240, child: Opacity(opacity: 0.92, child: card)),
      ),
      childWhenDragging: Opacity(opacity: 0.35, child: card),
      child: card,
    );
  }
}
