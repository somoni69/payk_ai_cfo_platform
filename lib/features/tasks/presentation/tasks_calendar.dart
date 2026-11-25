part of 'tasks_screen.dart';

extension _TasksCalendarBuilders on _TasksViewMixin {
  Widget _buildCalendarTab(
    BuildContext context,
    List<Task> tasks,
    List<TaskProject> projects,
    List<TaskAssignee> assignees,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();

    final year = _calendarMonth.year;
    final month = _calendarMonth.month;

    final firstDay = DateTime(year, month, 1);
    final weekdayOffset = (firstDay.weekday - 1) % 7;
    final startGridDate = firstDay.subtract(Duration(days: weekdayOffset));

    final gridDates = List<DateTime>.generate(
      42,
      (index) => startGridDate.add(Duration(days: index)),
    );

    final tasksByDay = <DateTime, List<Task>>{};
    for (final task in tasks) {
      final day = DateUtils.dateOnly(task.dueDate);
      (tasksByDay[day] ??= <Task>[]).add(task);
    }
    final monthNames = [
      language.translate('tasks_month_january'),
      language.translate('tasks_month_february'),
      language.translate('tasks_month_march'),
      language.translate('tasks_month_april'),
      language.translate('tasks_month_may'),
      language.translate('tasks_month_june'),
      language.translate('tasks_month_july'),
      language.translate('tasks_month_august'),
      language.translate('tasks_month_september'),
      language.translate('tasks_month_october'),
      language.translate('tasks_month_november'),
      language.translate('tasks_month_december'),
    ];
    final weekdayLabels = List.generate(
      7,
      (index) => language.translate(_weekdayLocalizationKey(index + 1)),
    );

    return Column(
      children: [
        // Segmented Mode Switcher: [ Календарь | Гант ]
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: LedgerSegmentedControl<bool>(
            height: 38,
            selectedValue: _isGanttMode,
            onValueChanged: (value) {
              HapticFeedback.selectionClick();
              _rebuild(() => _isGanttMode = value);
            },
            segments: [
              LedgerSegmentItem(
                value: false,
                label: language.translate('tasks_view_mode_calendar'),
              ),
              LedgerSegmentItem(
                value: true,
                label: language.translate('tasks_view_mode_gantt'),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isGanttMode
              ? _GanttTaskTab(
                  tasks: tasks,
                  onRefresh: () => _refreshTasks(context),
                )
              : RefreshIndicator(
                  onRefresh: () => _refreshTasks(context),
                  child: ListView(
                    primary: false,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      16 + kLiquidNavClearance,
                    ),
                    children: [
                      LedgerCard(
                        borderRadius: 12,
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    language.translate(
                                      'tasks_calendar_month_year',
                                      params: {
                                        'month': monthNames[month - 1],
                                        'year': year,
                                      },
                                    ),
                                    style: textStyles.h2Sans.copyWith(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      icon: const Icon(
                                        TablerIcons.chevron_left,
                                        size: LedgerIconSize.lg,
                                      ),
                                      tooltip: language.translate(
                                        'common_previous',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () {
                                        _rebuild(() {
                                          _calendarMonth = DateTime(
                                            year,
                                            month - 1,
                                            1,
                                          );
                                          _selectedCalendarDay = null;
                                        });
                                      },
                                    ),
                                    TextButton(
                                      onPressed: () {
                                        _rebuild(() {
                                          _calendarMonth = DateTime.now();
                                          _selectedCalendarDay = DateTime.now();
                                        });
                                      },
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        minimumSize: Size.zero,
                                        tapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                      ),
                                      child: Text(
                                        language.translate(
                                          'tasks_calendar_today',
                                        ),
                                        style: textStyles.captionSans.copyWith(
                                          color: colors.brand,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(
                                        TablerIcons.chevron_right,
                                        size: LedgerIconSize.lg,
                                      ),
                                      tooltip: language.translate(
                                        'common_next',
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () {
                                        _rebuild(() {
                                          _calendarMonth = DateTime(
                                            year,
                                            month + 1,
                                            1,
                                          );
                                          _selectedCalendarDay = null;
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              language.translate(
                                'tasks_calendar_workload_hint',
                              ),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 10),
                            GridView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 7,
                                    mainAxisSpacing: 4,
                                    crossAxisSpacing: 4,
                                    childAspectRatio: 1.5,
                                  ),
                              itemCount: 7,
                              itemBuilder: (context, index) {
                                return Center(
                                  child: Text(
                                    weekdayLabels[index],
                                    style: textStyles.captionSans.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: colors.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 4),
                            GridView.builder(
                              padding: EdgeInsets.zero,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              gridDelegate:
                                  const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 7,
                                    mainAxisSpacing: 4,
                                    crossAxisSpacing: 4,
                                    childAspectRatio: 1.0,
                                  ),
                              itemCount: 42,
                              itemBuilder: (context, index) {
                                final day = gridDates[index];
                                final isCurrentMonth = day.month == month;
                                final isToday = DateUtils.isSameDay(
                                  day,
                                  DateTime.now(),
                                );
                                final isSelected =
                                    _selectedCalendarDay != null &&
                                    DateUtils.isSameDay(
                                      day,
                                      _selectedCalendarDay,
                                    );
                                final dayTasks =
                                    tasksByDay[DateUtils.dateOnly(day)] ??
                                    const <Task>[];

                                return GestureDetector(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    _rebuild(() {
                                      _selectedCalendarDay = day;
                                    });
                                  },
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: isSelected
                                          ? colors.brand.withValues(alpha: 0.14)
                                          : isCurrentMonth
                                          ? colors.surface
                                          : colors.background,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: isSelected
                                            ? colors.brand
                                            : isToday
                                            ? colors.brand.withValues(
                                                alpha: 0.5,
                                              )
                                            : colors.border,
                                        width: isSelected ? 1.5 : 1.0,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          '${day.day}',
                                          style: textStyles.smallMono.copyWith(
                                            fontWeight: isToday || isSelected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            color: isCurrentMonth
                                                ? (isToday
                                                      ? colors.brand
                                                      : colors.textPrimary)
                                                : colors.textTooltip,
                                          ),
                                        ),
                                        if (dayTasks.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: dayTasks.take(3).map((t) {
                                              Color dotColor = colors.brand;
                                              if (t.priority ==
                                                  TaskPriority.urgent) {
                                                dotColor = colors.accentRed;
                                              } else if (t.priority ==
                                                  TaskPriority.high) {
                                                dotColor = colors.accentAmber;
                                              } else if (t.priority ==
                                                  TaskPriority.low) {
                                                dotColor = colors.accentGreen;
                                              }
                                              return Container(
                                                width: 5,
                                                height: 5,
                                                margin:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 1,
                                                    ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: dotColor,
                                                ),
                                              );
                                            }).toList(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_selectedCalendarDay != null) ...[
                        Text(
                          language.translate(
                            'tasks_calendar_due_on',
                            params: {
                              'date': _formatLocalizedLongDate(
                                language,
                                _selectedCalendarDay!,
                              ),
                            },
                          ),
                          style: textStyles.bodySans.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildDayTasksList(
                          context,
                          tasksByDay[DateUtils.dateOnly(
                                _selectedCalendarDay!,
                              )] ??
                              const <Task>[],
                          projects,
                          assignees,
                        ),
                      ] else ...[
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Text(
                              language.translate('tasks_calendar_select_day'),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildDayTasksList(
    BuildContext context,
    List<Task> dayTasks,
    List<TaskProject> projects,
    List<TaskAssignee> assignees,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();

    if (dayTasks.isEmpty) {
      return LedgerCard(
        borderRadius: 12,
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            language.translate('tasks_calendar_empty_day'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
        ),
      );
    }

    return Column(
      children: dayTasks.map((task) {
        final sc = _boardStatusColors(context, task.status);
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LedgerCard(
            borderRadius: 12,
            padding: const EdgeInsets.all(12),
            onTap: () {
              if (task.isPersonal) {
                _showPersonalTaskSheet(context, editing: task);
                return;
              }
              if (_canManageTasks(context)) {
                _showEditTaskBottomSheet(context, task, projects, assignees);
              }
            },
            child: Row(
              children: [
                Container(
                  width: 4,
                  height: 32,
                  decoration: BoxDecoration(
                    color: task.priority == TaskPriority.urgent
                        ? colors.accentRed
                        : task.priority == TaskPriority.high
                        ? colors.accentAmber
                        : task.priority == TaskPriority.low
                        ? colors.accentGreen
                        : colors.brand,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.title,
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: task.isPersonal
                                  ? colors.accentAmber.withValues(alpha: 0.12)
                                  : colors.surfaceNested,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              language.translate(
                                task.isPersonal
                                    ? 'tasks_source_personal'
                                    : 'tasks_source_corporate',
                              ),
                              style: textStyles.captionSans.copyWith(
                                color: task.isPersonal
                                    ? colors.accentAmber
                                    : colors.textSecondary,
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (task.projectName != null)
                            Text(
                              language.translate(
                                'tasks_project_value',
                                params: {'project': task.projectName!},
                              ),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                          if (task.assigneeName != null &&
                              task.assigneeName!.trim().isNotEmpty)
                            Text(
                              language.translateMessage(task.assigneeName!),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                                fontSize: 11,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: sc.bg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    language.translate(task.status.localizationKey),
                    style: textStyles.captionSans.copyWith(
                      color: sc.fg,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }
}
