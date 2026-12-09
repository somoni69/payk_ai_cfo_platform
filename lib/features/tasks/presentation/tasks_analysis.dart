part of 'tasks_screen.dart';

extension _TasksAnalysisBuilders on _TasksViewMixin {
  Widget _buildAnalysisTab(
    BuildContext context,
    List<TaskOverload> overloaded,
    List<TaskCriticalPath> critical, {
    required bool isLoading,
    required bool isLoaded,
    String? error,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();

    if (!isLoaded) {
      if (isLoading || error == null) {
        return const TasksAnalyticsShimmer();
      }
      return RefreshIndicator(
        onRefresh: () async {
          final bloc = context.read<TasksBloc>();
          bloc.add(const LoadTaskAnalytics(forceRefresh: true));
          try {
            await bloc.stream
                .firstWhere(
                  (state) => state is! TasksLoaded || !state.isAnalyticsLoading,
                )
                .timeout(const Duration(seconds: 15));
          } catch (_) {}
        },
        child: ListView(
          primary: false,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.alert_triangle,
                    size: LedgerIconSize.empty,
                    color: colors.accentRed,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    language.translateMessage(error),
                    style: textStyles.bodySans,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () {
                      context.read<TasksBloc>().add(
                        const LoadTaskAnalytics(forceRefresh: true),
                      );
                    },
                    child: Text(language.translate('tasks_retry')),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () async {
        final bloc = context.read<TasksBloc>();
        bloc.add(const LoadTaskAnalytics(forceRefresh: true));
        try {
          await bloc.stream
              .firstWhere(
                (state) => state is! TasksLoaded || !state.isAnalyticsLoading,
              )
              .timeout(const Duration(seconds: 15));
        } catch (_) {}
      },
      child: ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + kLiquidNavClearance,
        ),
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.accentRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  TablerIcons.alert_triangle,
                  color: colors.accentRed,
                  size: LedgerIconSize.sm,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  language.translate('tasks_analysis_overload_title'),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (overloaded.isEmpty)
            LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  language.translate('tasks_analysis_no_overload'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ...overloaded.map((ov) {
              final initial = ov.assigneeName.isNotEmpty
                  ? ov.assigneeName.characters.first.toUpperCase()
                  : '?';
              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: LedgerCard(
                  borderRadius: 12,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: colors.brand.withValues(alpha: 0.1),
                        child: Text(
                          initial,
                          style: textStyles.captionSans.copyWith(
                            color: colors.brand,
                            fontWeight: FontWeight.w600,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              language.translateMessage(ov.assigneeName),
                              style: textStyles.bodySans.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.accentRed.withValues(
                                      alpha: 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    language.translate(
                                      'tasks_analysis_active_count',
                                      params: {'count': ov.activeCount},
                                    ),
                                    style: textStyles.captionSans.copyWith(
                                      color: colors.accentRed,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                if (ov.overdueCount > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.accentAmber.withValues(
                                        alpha: 0.1,
                                      ),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      language.translate(
                                        'tasks_analysis_overdue_count',
                                        params: {'count': ov.overdueCount},
                                      ),
                                      style: textStyles.captionSans.copyWith(
                                        color: colors.accentAmber,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),

          const SizedBox(height: 20),

          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  TablerIcons.git_branch,
                  color: colors.brand,
                  size: LedgerIconSize.sm,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  language.translate('tasks_analysis_critical_path_title'),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (critical.isEmpty)
            LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(16),
              child: Center(
                child: Text(
                  language.translate('tasks_analysis_no_critical_path'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            )
          else
            ...critical.map((cp) {
              String statusLabel = language.translate(
                TaskStatus.todo.localizationKey,
              );
              Color statusColor = colors.textSecondary;
              if (cp.status == 'in_progress') {
                statusLabel = language.translate(
                  TaskStatus.inProgress.localizationKey,
                );
                statusColor = colors.brand;
              } else if (cp.status == 'review') {
                statusLabel = language.translate('tasks_gantt_legend_review');
                statusColor = colors.accentAmber;
              } else if (cp.status == 'done') {
                statusLabel = language.translate(
                  TaskStatus.done.localizationKey,
                );
                statusColor = colors.accentGreen;
              }

              return Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: LedgerCard(
                  borderRadius: 12,
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cp.title,
                              style: textStyles.bodySans.copyWith(
                                fontWeight: FontWeight.w500,
                                fontSize: 13.5,
                              ),
                            ),
                            if (cp.dueDate != null) ...[
                              const SizedBox(height: 4),
                              Text(
                                language.translate(
                                  'tasks_due_value',
                                  params: {
                                    'date': _formatLocalizedCompactDateWithYear(
                                      language,
                                      cp.dueDate!,
                                    ),
                                  },
                                ),
                                style: textStyles.captionSans.copyWith(
                                  color: colors.textSecondary,
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              statusLabel,
                              style: textStyles.captionSans.copyWith(
                                color: statusColor,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (cp.blocksCount > 0) ...[
                            const SizedBox(height: 4),
                            Text(
                              language.translate(
                                'tasks_analysis_blocks_count',
                                params: {'count': cp.blocksCount},
                              ),
                              style: textStyles.smallMono.copyWith(
                                color: colors.accentRed,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
