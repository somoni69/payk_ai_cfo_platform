import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../features/branches/domain/branch_models.dart';
import '../../../features/branches/domain/branches_repository.dart';
import '../../../core/observability/app_error_reporter.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../features/auth/bloc/auth_bloc.dart';
import '../../../features/auth/bloc/auth_state.dart';
import '../../../features/auth/domain/app_access.dart';
import '../../../features/checklists/bloc/checklists_bloc.dart';
import '../../../features/checklists/bloc/checklists_event.dart';
import '../../../features/checklists/bloc/checklists_state.dart';
import '../../../features/checklists/domain/checklist_models.dart';
import '../../../features/checklists/domain/checklists_repository.dart';
import '../../../presentation/widgets/expansible_widget.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../../presentation/widgets/ledger_fab.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';

enum ChecklistSection { runs, templates, summary }

String _checklistSectionTitle(
  LanguageCubit language,
  ChecklistSection section,
) {
  return language.translate(switch (section) {
    ChecklistSection.runs => 'checklists_tab_runs',
    ChecklistSection.templates => 'checklists_tab_templates',
    ChecklistSection.summary => 'checklists_tab_summary',
  });
}

void _openChecklistSection(BuildContext context, ChecklistSection section) {
  final bloc = context.read<ChecklistsBloc>();
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: ChecklistSectionScreen(section: section),
      ),
    ),
  );
}

/// Pull-to-refresh: spins until the reload actually settles (bounded).
Future<void> _refreshChecklists(BuildContext context) async {
  final completion = Completer<void>();
  context.read<ChecklistsBloc>().add(
    LoadChecklists(forceRefresh: true, completion: completion),
  );
  try {
    await completion.future.timeout(const Duration(seconds: 15));
  } catch (_) {
    // Timeout: stop the indicator; the state shows the outcome.
  }
}

Future<void> _openRegulation(String raw) async {
  final uri = Uri.tryParse(raw);
  if (uri == null) return;
  try {
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // No app can open the link: nothing else to do.
  }
}

class _ChecklistsErrorView extends StatelessWidget {
  final String message;
  const _ChecklistsErrorView({required this.message});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(TablerIcons.alert_circle, size: 40, color: colors.accentRed),
            const SizedBox(height: 16),
            Text(
              locale.translateMessage(message),
              style: textStyles.bodySans,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => context.read<ChecklistsBloc>().add(
                const LoadChecklists(forceRefresh: true),
              ),
              child: Text(locale.translate('common_retry')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows mutation results (success toasts and errors on top of loaded data).
class _ChecklistsActionListener extends StatelessWidget {
  final Widget child;
  const _ChecklistsActionListener({required this.child});

  @override
  Widget build(BuildContext context) {
    return BlocListener<ChecklistsBloc, ChecklistsState>(
      listenWhen: (previous, current) =>
          current is ChecklistsLoaded &&
          current.actionMessage != null &&
          (previous is! ChecklistsLoaded ||
              previous.actionNonce != current.actionNonce),
      listener: (context, state) {
        final loaded = state as ChecklistsLoaded;
        final locale = context.read<LanguageCubit>();
        final colors = context.colors;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(locale.translateMessage(loaded.actionMessage!)),
              backgroundColor: loaded.actionIsError
                  ? colors.accentRed
                  : colors.accentGreen,
            ),
          );
      },
      child: child,
    );
  }
}

class ChecklistsScreen extends StatelessWidget {
  const ChecklistsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ChecklistsBloc>(
      create: (context) =>
          ChecklistsBloc(context.read<ChecklistsRepository>())
            ..add(const LoadChecklists()),
      child: const ChecklistsView(),
    );
  }
}

class ChecklistsView extends StatefulWidget {
  const ChecklistsView({super.key});

  @override
  State<ChecklistsView> createState() => _ChecklistsViewState();
}

class _ChecklistsViewState extends State<ChecklistsView> {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();
    final authState = context.watch<AuthBloc>().state;
    final canManage =
        authState is AuthAuthenticated &&
        authState.role.canManage(AppCapability.checklists);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          locale.translate('checklists_title'),
          style: textStyles.h2Sans.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.border),
        ),
      ),
      // The hub stays mounted under the section screens, so one listener
      // here covers every mutation result without duplicate SnackBars.
      body: _ChecklistsActionListener(
        child: BlocBuilder<ChecklistsBloc, ChecklistsState>(
          builder: (context, state) {
            if (state is ChecklistsLoading) {
              return const ChecklistsOverviewShimmer();
            }
            if (state is ChecklistsError) {
              return _ChecklistsErrorView(message: state.message);
            }
            if (state is ChecklistsLoaded) {
              return _buildChecklistsOverviewHub(context, state, canManage);
            }
            return const ChecklistsOverviewShimmer();
          },
        ),
      ),
    );
  }

  Widget _buildChecklistsOverviewHub(
    BuildContext context,
    ChecklistsLoaded state,
    bool canManage,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();

    final totalRuns = state.todayRuns.length;
    final completedRuns = state.todayRuns
        .where((r) => r.progressPercentage >= 1.0)
        .length;

    int totalItems = 0;
    int totalDone = 0;
    for (final run in state.todayRuns) {
      totalItems += run.totalCount;
      totalDone += run.doneCount;
    }
    final overallProgress = totalItems > 0 ? (totalDone / totalItems) : 1.0;

    return RefreshIndicator(
      onRefresh: () => _refreshChecklists(context),
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        children: [
          // 1. Hero Card: Execution & Compliance
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        locale.translate('checklists_hero_title'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                          fontWeight: FontWeight.w500,
                          fontSize: 13.5,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: overallProgress >= 1.0
                            ? colors.accentGreen.withValues(alpha: 0.1)
                            : colors.brand.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            overallProgress >= 1.0
                                ? TablerIcons.circle_check
                                : TablerIcons.list_check,
                            size: 14,
                            color: overallProgress >= 1.0
                                ? colors.accentGreen
                                : colors.brand,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${(overallProgress * 100).toInt()}%',
                            style: textStyles.captionSans.copyWith(
                              color: overallProgress >= 1.0
                                  ? colors.accentGreen
                                  : colors.brand,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$totalDone из $totalItems пунктов выполнено',
                  style: textStyles.h2Sans.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 20,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: overallProgress,
                    backgroundColor: colors.surfaceNested,
                    color: overallProgress >= 1.0
                        ? colors.accentGreen
                        : colors.brand,
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 12),
                Container(height: 1, color: colors.border),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(TablerIcons.clock, size: 16, color: colors.brand),
                    const SizedBox(width: 6),
                    Text(
                      '$totalRuns ${locale.translate('checklists_runs_count', params: {'count': ''}).toLowerCase()}',
                      style: textStyles.captionSans.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '• ${state.templates.length} ${locale.translate('checklists_tab_templates').toLowerCase()}',
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. Quick Action Button (if canManage)
          if (canManage) ...[
            ElevatedButton.icon(
              onPressed: () => _showTemplateModal(context),
              icon: const Icon(TablerIcons.plus),
              label: Text(
                locale.translate('checklists_action_template'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 12),
          ],

          // 4. Main 2x2 Navigation Grid
          Row(
            children: [
              Expanded(
                child: _buildHubCard(
                  context,
                  title: locale.translate('checklists_tab_runs'),
                  subtitle: locale.translate(
                    'checklists_runs_count',
                    params: {'count': '${state.todayRuns.length}'},
                  ),
                  icon: TablerIcons.calendar_event,
                  onTap: () =>
                      _openChecklistSection(context, ChecklistSection.runs),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _buildHubCard(
                  context,
                  title: locale.translate('checklists_tab_templates'),
                  subtitle: '${state.templates.length} регламентов',
                  icon: TablerIcons.file_text,
                  onTap: () => _openChecklistSection(
                    context,
                    ChecklistSection.templates,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildHubCard(
                  context,
                  title: locale.translate('checklists_tab_summary'),
                  subtitle: '$completedRuns из $totalRuns смен закрыто',
                  icon: TablerIcons.chart_bar,
                  onTap: () =>
                      _openChecklistSection(context, ChecklistSection.summary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 5. Recent Checklist Runs Feed
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                locale.translate('checklists_recent_runs'),
                style: textStyles.h2Sans.copyWith(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              TextButton(
                onPressed: () =>
                    _openChecklistSection(context, ChecklistSection.runs),
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: Row(
                  children: [
                    Text(
                      locale.translate('checklists_all_runs'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.brand,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      TablerIcons.chevron_right,
                      size: 14,
                      color: colors.brand,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (state.todayRuns.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              alignment: Alignment.center,
              child: Text(
                locale.translate('checklists_empty'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                  fontSize: 13.5,
                ),
              ),
            )
          else
            ...state.todayRuns.take(3).map((run) {
              final progressPercent = run.progressPercentage;
              final isDone = progressPercent >= 1.0;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              run.title,
                              style: textStyles.bodySans.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isDone
                                  ? colors.accentGreen.withValues(alpha: 0.1)
                                  : colors.brand.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${(progressPercent * 100).toInt()}% · ${run.doneCount}/${run.totalCount}',
                              style: textStyles.captionSans.copyWith(
                                color: isDone
                                    ? colors.accentGreen
                                    : colors.brand,
                                fontWeight: FontWeight.w600,
                                fontSize: 11.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${run.branchName} • ${run.responsiblePerson}',
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          value: progressPercent,
                          backgroundColor: colors.surfaceNested,
                          color: isDone ? colors.accentGreen : colors.brand,
                          minHeight: 5,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ...run.entries
                          .take(3)
                          .map(
                            (entry) => CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                entry.text,
                                style: textStyles.bodySans.copyWith(
                                  decoration: entry.isDone
                                      ? TextDecoration.lineThrough
                                      : null,
                                  color: entry.isDone
                                      ? colors.textSecondary
                                      : colors.textPrimary,
                                  fontSize: 13.5,
                                ),
                              ),
                              value: entry.isDone,
                              activeColor: colors.brand,
                              onChanged: (val) {
                                if (val != null) {
                                  context.read<ChecklistsBloc>().add(
                                    ToggleEntryRequested(
                                      runId: run.id,
                                      entryId: entry.id,
                                      isDone: val,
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
            }),
        ],
      ),
    );
  }

  Widget _buildHubCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 20, color: colors.brand),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 14.5,
                  color: colors.textPrimary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                  fontSize: 12.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChecklistSectionScreen extends StatelessWidget {
  final ChecklistSection section;

  const ChecklistSectionScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();
    final authState = context.watch<AuthBloc>().state;
    final canManage =
        authState is AuthAuthenticated &&
        authState.role.canManage(AppCapability.checklists);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: const BackButton(),
        title: Text(
          _checklistSectionTitle(locale, section),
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
      floatingActionButton: canManage && section == ChecklistSection.templates
          ? LedgerFab(
              heroTag: null,
              onPressed: () => _showTemplateModal(context),
              icon: TablerIcons.plus,
              label: locale.translate('checklists_new_template'),
            )
          : null,
      body: BlocBuilder<ChecklistsBloc, ChecklistsState>(
        builder: (context, state) {
          if (state is ChecklistsLoading) {
            return switch (section) {
              ChecklistSection.summary => const ChecklistsSummaryShimmer(),
              ChecklistSection.runs => const ChecklistsRunsShimmer(),
              _ => const Padding(
                padding: EdgeInsets.all(16),
                child: LedgerListShimmer(itemCount: 4),
              ),
            };
          }
          if (state is ChecklistsError) {
            return _ChecklistsErrorView(message: state.message);
          }
          if (state is! ChecklistsLoaded) {
            return const Padding(
              padding: EdgeInsets.all(16),
              child: LedgerListShimmer(itemCount: 4),
            );
          }

          return switch (section) {
            ChecklistSection.runs => _buildRunsTab(
              context,
              state.todayRuns,
              canManage,
            ),
            ChecklistSection.templates => _buildTemplatesTab(
              context,
              state.templates,
              canManage,
            ),
            ChecklistSection.summary => _buildSummaryTab(
              context,
              state.summary,
            ),
          };
        },
      ),
    );
  }

  Widget _buildRunsTab(
    BuildContext context,
    List<ChecklistRun> runs,
    bool canManage,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;

    if (runs.isEmpty) {
      return Center(
        child: Text(
          context.read<LanguageCubit>().translate('checklists_empty'),
          style: textStyles.bodySans.copyWith(color: colors.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _refreshChecklists(context),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
        itemCount: runs.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final run = runs[index];
          final progressPercent = run.progressPercentage;
          final isDone = progressPercent >= 1.0;

          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        run.title,
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: isDone
                            ? colors.accentGreen.withValues(alpha: 0.1)
                            : colors.brand.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${(progressPercent * 100).toInt()}% · ${run.doneCount}/${run.totalCount}',
                        style: textStyles.captionSans.copyWith(
                          color: isDone ? colors.accentGreen : colors.brand,
                          fontWeight: FontWeight.w600,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${run.branchName} • ${run.responsiblePerson}',
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
                if (run.regulationUrl != null &&
                    run.regulationUrl!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () {
                      _openRegulation(run.regulationUrl!);
                    },
                    child: Text(
                      run.regulationName ??
                          context.read<LanguageCubit>().translate(
                            'checklists_open_regulation',
                          ),
                      style: textStyles.captionSans.copyWith(
                        color: colors.brand,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: progressPercent,
                    backgroundColor: colors.surfaceNested,
                    color: isDone ? colors.accentGreen : colors.brand,
                    minHeight: 5,
                  ),
                ),
                const SizedBox(height: 10),
                const Divider(),
                ...run.entries.map(
                  (entry) => CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      entry.text,
                      style: textStyles.bodySans.copyWith(
                        decoration: entry.isDone
                            ? TextDecoration.lineThrough
                            : null,
                        color: entry.isDone
                            ? colors.textSecondary
                            : colors.textPrimary,
                      ),
                    ),
                    subtitle: entry.doneByName == null
                        ? null
                        : Text(
                            entry.doneByName!,
                            style: textStyles.captionSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                    secondary: canManage
                        ? IconButton(
                            tooltip: context.read<LanguageCubit>().translate(
                              'common_delete',
                            ),
                            icon: Icon(
                              TablerIcons.trash,
                              size: 16,
                              color: colors.accentRed,
                            ),
                            onPressed: () {
                              context.read<ChecklistsBloc>().add(
                                DeleteEntryRequested(
                                  runId: run.id,
                                  entryId: entry.id,
                                ),
                              );
                            },
                          )
                        : null,
                    value: entry.isDone,
                    activeColor: colors.brand,
                    onChanged: (val) {
                      if (val != null) {
                        context.read<ChecklistsBloc>().add(
                          ToggleEntryRequested(
                            runId: run.id,
                            entryId: entry.id,
                            isDone: val,
                          ),
                        );
                      }
                    },
                  ),
                ),
                if (canManage)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _promptAddChecklistEntry(context, run),
                      icon: Icon(
                        TablerIcons.plus,
                        size: 16,
                        color: colors.brand,
                      ),
                      label: Text(
                        context.read<LanguageCubit>().translate(
                          'checklists_add_entry',
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: colors.brand,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildTemplatesTab(
    BuildContext context,
    List<ChecklistTemplate> templates,
    bool canManage,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.read<LanguageCubit>();

    if (templates.isEmpty) {
      return Center(
        child: Text(
          locale.translate('checklists_templates_empty'),
          style: textStyles.bodySans.copyWith(color: colors.textSecondary),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => _refreshChecklists(context),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
        itemCount: templates.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final t = templates[index];
          return InkWell(
            onTap: canManage
                ? () => _showTemplateModal(context, template: t)
                : null,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: colors.brand.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          TablerIcons.file_text,
                          size: 20,
                          color: colors.brand,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              style: textStyles.bodySans.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 14.5,
                              ),
                            ),
                            Text(
                              locale.translate(
                                'checklists_tasks_count',
                                params: {
                                  'count': t.items.length,
                                  'branch': t.branchName ?? '—',
                                },
                              ),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (t.regulationText != null &&
                      t.regulationText!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      t.regulationText!,
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (t.regulationUrl != null &&
                      t.regulationUrl!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    InkWell(
                      onTap: () {
                        _openRegulation(t.regulationUrl!);
                      },
                      child: Text(
                        locale.translate('checklists_open_regulation'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.brand,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryTab(
    BuildContext context,
    List<ChecklistSummaryRow> summary,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.read<LanguageCubit>();

    final totalRuns = summary.length;
    final completedRuns = summary.where((r) => r.percent >= 100).length;

    final header = <Widget>[
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            Column(
              children: [
                Text(
                  '$totalRuns',
                  style: textStyles.h1Sans.copyWith(
                    color: colors.brand,
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  locale.translate('checklists_total_shifts'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
            Container(width: 1, height: 40, color: colors.border),
            Column(
              children: [
                Text(
                  '$completedRuns',
                  style: textStyles.h1Sans.copyWith(
                    color: colors.accentGreen,
                    fontWeight: FontWeight.w700,
                    fontSize: 24,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  locale.translate('checklists_fully_done'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      if (summary.isEmpty)
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.border),
          ),
          alignment: Alignment.center,
          child: Text(
            locale.translate('checklists_summary_empty'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
        ),
    ];

    Widget buildRow(ChecklistSummaryRow row) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    row.checklistName,
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 14.5,
                    ),
                  ),
                  if (row.branchName != null)
                    Text(
                      row.branchName!,
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              '${row.doneCount}/${row.totalCount} · ${row.percent.toStringAsFixed(0)}%',
              style: textStyles.bodyMono.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 14,
                color: colors.brand,
              ),
            ),
          ],
        ),
      ),
    );

    return RefreshIndicator(
      onRefresh: () => _refreshChecklists(context),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 88),
        itemCount: header.length + summary.length,
        itemBuilder: (context, index) => index < header.length
            ? header[index]
            : buildRow(summary[index - header.length]),
      ),
    );
  }
}

Future<void> _promptAddChecklistEntry(
  BuildContext context,
  ChecklistRun run,
) async {
  final locale = context.read<LanguageCubit>();
  final checklistsBloc = context.read<ChecklistsBloc>();
  final controller = TextEditingController();
  final text = await LedgerBottomSheet.show<String>(
    context: context,
    // Disposed once the sheet has left the tree (after its animation).
    disposables: [controller],
    title: locale.translate('checklists_add_entry'),
    builder: (sheetContext, setSheetState) {
      return TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(
          labelText: locale.translate('checklists_entry_hint'),
        ),
        onSubmitted: (value) {
          if (value.trim().isNotEmpty) {
            Navigator.pop(sheetContext, value.trim());
          }
        },
      );
    },
    footerBuilder: (sheetContext, setSheetState) {
      return ElevatedButton(
        onPressed: () {
          final value = controller.text.trim();
          if (value.isEmpty) return;
          Navigator.pop(sheetContext, value);
        },
        child: Text(locale.translate('common_save')),
      );
    },
  );
  if (text != null && text.trim().isNotEmpty) {
    checklistsBloc.add(AddEntryRequested(runId: run.id, text: text.trim()));
  }
}

Future<void> _showTemplateModal(
  BuildContext context, {
  ChecklistTemplate? template,
}) async {
  final checklistsBloc = context.read<ChecklistsBloc>();
  final colors = context.colors;
  final locale = context.read<LanguageCubit>();
  final titleCtrl = TextEditingController(text: template?.name ?? '');
  final regCtrl = TextEditingController(text: template?.regulationText ?? '');
  final urlCtrl = TextEditingController(text: template?.regulationUrl ?? '');
  final itemCtrl = TextEditingController();
  // Existing items keep their id so saving an edit only adds/removes the
  // difference instead of creating a second template.
  final items = <({String? id, String text})>[
    for (final i in template?.items ?? const <ChecklistTemplateItem>[])
      (id: i.id, text: i.text),
  ];
  var branches = <Branch>[];
  Branch? selectedBranch;
  var branchesLoaded = false;
  // Until the user picks a branch, saving keeps the template's own branch
  // (branches may still be loading or may have failed to load).
  var branchTouched = false;
  final branchesRepository = context.read<BranchesRepository>();

  await LedgerBottomSheet.show(
    context: context,
    // Disposed after the sheet leaves the tree, not while it animates out.
    disposables: [titleCtrl, regCtrl, urlCtrl, itemCtrl],
    title: template == null
        ? locale.translate('checklists_new_template')
        : template.name,
    builder: (context, setSheetState) {
      if (!branchesLoaded) {
        branchesLoaded = true;
        branchesRepository
            .getBranches()
            .then((list) {
              if (!context.mounted) return;
              setSheetState(() {
                branches = list;
                if (template?.branchId != null) {
                  selectedBranch = list
                      .where((b) => b.id == template!.branchId)
                      .firstOrNull;
                }
              });
            })
            .catchError((Object e, StackTrace st) {
              // The branch picker is optional: the form still saves.
              AppErrorReporter.reportOptional(
                e,
                st,
                context: 'checklists_branches',
              );
            });
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: titleCtrl,
            decoration: InputDecoration(
              labelText: locale.translate('checklists_template_title'),
            ),
          ),
          const SizedBox(height: 12),
          if (branches.isNotEmpty) ...[
            ExpansibleWidget<Branch?>.selection(
              borderRadius: 8,
              title: Text(
                selectedBranch?.name ??
                    locale.translate('checklists_all_branches'),
              ),
              items: [null, ...branches],
              selectedValue: selectedBranch,
              itemLabelBuilder: (b) =>
                  b?.name ?? locale.translate('checklists_all_branches'),
              onSelected: (b) => setSheetState(() {
                selectedBranch = b;
                branchTouched = true;
              }),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: regCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: locale.translate('checklists_regulation'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: urlCtrl,
            decoration: InputDecoration(
              labelText: locale.translate('checklists_regulation_url'),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: itemCtrl,
                  decoration: InputDecoration(
                    labelText: locale.translate('checklists_item_label'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: Icon(TablerIcons.plus, color: colors.brand),
                onPressed: () {
                  if (itemCtrl.text.trim().isNotEmpty) {
                    setSheetState(() {
                      items.add((id: null, text: itemCtrl.text.trim()));
                      itemCtrl.clear();
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (items.isNotEmpty)
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: items
                  .map(
                    (it) => Chip(
                      label: Text(it.text),
                      onDeleted: () {
                        setSheetState(() {
                          items.remove(it);
                        });
                      },
                    ),
                  )
                  .toList(),
            ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              onPressed: () {
                if (titleCtrl.text.trim().isEmpty) return;
                final regulation = regCtrl.text.trim();
                final url = urlCtrl.text.trim();
                checklistsBloc.add(
                  template == null
                      ? CreateTemplateRequested(
                          name: titleCtrl.text.trim(),
                          regulationText: regulation.isEmpty
                              ? null
                              : regulation,
                          regulationUrl: url.isEmpty ? null : url,
                          branchId: selectedBranch?.id,
                          items: [for (final i in items) i.text],
                        )
                      : UpdateTemplateRequested(
                          template: template,
                          name: titleCtrl.text.trim(),
                          regulationText: regulation,
                          regulationUrl: url,
                          branchId: branchTouched
                              ? selectedBranch?.id
                              : template.branchId,
                          items: List.of(items),
                        ),
                );
                Navigator.pop(context);
              },
              child: Text(
                locale.translate(
                  template == null ? 'common_create' : 'common_save',
                ),
              ),
            ),
          ),
          if (template != null) ...[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: kLedgerModalButtonHeight,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final confirmed = await showConfirmDialog(
                    context,
                    title: locale.translate('common_delete_confirm_title'),
                    message: locale.translate('common_delete_confirm_message'),
                  );
                  if (!confirmed || !context.mounted) return;
                  checklistsBloc.add(DeleteTemplateRequested(template.id));
                  Navigator.pop(context);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.accentRed,
                  side: BorderSide(
                    color: colors.accentRed.withValues(alpha: 0.5),
                  ),
                ),
                icon: const Icon(TablerIcons.trash, size: 18),
                label: Text(locale.translate('common_delete')),
              ),
            ),
          ],
        ],
      );
    },
  );
}
