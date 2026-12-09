import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../auth/bloc/auth_state.dart';
import '../../auth/domain/app_access.dart';
import '../../permissions/cubit/permissions_cubit.dart';
import '../../permissions/domain/my_permissions.dart';
import '../domain/jobs_models.dart';
import '../domain/jobs_repository.dart';
import 'job_chat_screen.dart';
import 'jobs_widgets.dart';
import 'vacancy_form.dart';

/// Правка в «Вакансиях» — как `canWrite && can("hr", "edit")` веба.
bool canWriteJobs(BuildContext context) {
  final auth = context.read<AuthBloc>().state;
  if (auth is! AuthAuthenticated || !auth.role.canManage(AppCapability.hr)) {
    return false;
  }
  final data = context.read<PermissionsCubit>().state.data;
  return data == null || data.isDirector || data.can('hr', PermAction.edit);
}

/// «Кадры → Вакансии»: вакансии магазина, чаты с соискателями, профиль компании.
class JobsScreen extends StatefulWidget {
  const JobsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  var _unread = 0;

  @override
  void initState() {
    super.initState();
    _loadUnread();
  }

  Future<void> _loadUnread() async {
    try {
      final n = await context.read<JobsRepository>().chatsUnread();
      if (mounted) setState(() => _unread = n);
    } catch (_) {
      // Значок — подсказка; список чатов покажет ошибку сам.
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final language = context.watch<LanguageCubit>();
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(language.translate('jobs_owner_title')),
          bottom: TabBar(
            tabs: [
              Tab(text: language.translate('jobs_list_title')),
              Tab(
                key: const ValueKey('jobs-tab-chats'),
                text: _unread > 0
                    ? '${language.translate('jobs_stats_chats')} ($_unread)'
                    : language.translate('jobs_stats_chats'),
              ),
              Tab(text: language.translate('jobs_partner_title')),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            const VacanciesTab(),
            JobChatsTab(onUnreadChanged: _loadUnread),
            const JobPartnerTab(),
          ],
        ),
      ),
    );
  }
}

class VacanciesTab extends StatefulWidget {
  const VacanciesTab({super.key});

  @override
  State<VacanciesTab> createState() => _VacanciesTabState();
}

class _VacanciesTabState extends State<VacanciesTab> {
  var _loading = true;
  String? _error;
  JobPartnerPayload? _partner;
  List<Vacancy> _items = const [];
  var _busy = false;

  JobsRepository get _repo => context.read<JobsRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _partner == null;
      _error = null;
    });
    try {
      final results = await Future.wait([_repo.partner(), _repo.vacancies()]);
      if (!mounted) return;
      setState(() {
        _partner = results[0] as JobPartnerPayload;
        _items = results[1] as List<Vacancy>;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action, String okKey) async {
    if (_busy) return;
    _busy = true;
    try {
      await action();
      if (!mounted) return;
      jobsToast(context, okKey);
      await _load();
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _edit([Vacancy? vacancy]) async {
    final input = await showVacancyForm(context, editing: vacancy);
    if (input == null || !mounted) return;
    await _run(
      () async {
        if (vacancy == null) {
          await _repo.createVacancy(input);
        } else {
          await _repo.updateVacancy(vacancy.id, input);
        }
      },
      vacancy?.status == 'published'
          ? 'jobs_toast_editPending'
          : 'jobs_toast_saved',
    );
  }

  Future<void> _act(Vacancy vacancy, VacancyAction action) async {
    if (action == VacancyAction.close) {
      final language = context.read<LanguageCubit>();
      final ok = await showConfirmDialog(
        context,
        title: language.translate('jobs_confirmClose_title'),
        message: language.translate(
          'jobs_confirmClose_message',
          params: {'title': vacancy.title},
        ),
        confirmLabel: language.translate('jobs_action_close'),
      );
      if (!ok || !mounted) return;
    }
    await _run(
      () => _repo.vacancyAction(vacancy.id, action),
      'jobs_toast_${action.name}',
    );
  }

  Future<void> _promo(Vacancy vacancy) async {
    final req = await showPromoSheet(
      context,
      prices: _partner?.promoPrices ?? '',
    );
    if (req == null || !mounted) return;
    await _run(
      () => _repo.requestPromo(vacancy.id, kind: req.kind, days: req.days),
      'jobs_toast_promo',
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final writable = canWriteJobs(context);
    final partner = _partner?.partner;
    final verified = partner != null && partner.verified && !partner.blocked;
    String t(String key, [Map<String, Object?> p = const {}]) =>
        language.translate(key, params: p);

    return Scaffold(
      backgroundColor: colors.background,
      floatingActionButton: writable && partner != null
          ? FloatingActionButton.extended(
              key: const ValueKey('jobs-new'),
              onPressed: () => _edit(),
              icon: const Icon(TablerIcons.plus),
              label: Text(t('jobs_list_new')),
            )
          : null,
      body: JobsAsync(
        loading: _loading,
        error: partner == null ? _error : null,
        onRetry: _load,
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
            children: [
              if (partner != null && !partner.verified) ...[
                JobsBanner(t('jobs_partner_notVerified')),
                const SizedBox(height: 8),
              ],
              if (partner != null && partner.blocked) ...[
                JobsBanner(
                  partner.blockedReason == null
                      ? t('jobs_partner_blocked')
                      : '${t('jobs_partner_blocked')}: ${partner.blockedReason}',
                  tone: JobsTone.bad,
                ),
                const SizedBox(height: 8),
              ],
              Text(
                t('jobs_list_count', {'n': _items.length}),
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              if (_items.isEmpty)
                JobsEmpty(
                  title: t('jobs_list_emptyTitle'),
                  text: t('jobs_list_emptyDesc'),
                ),
              for (final v in _items) ...[
                _VacancyCard(
                  vacancy: v,
                  writable: writable,
                  canSubmit: verified,
                  onEdit: () => _edit(v),
                  onAction: (a) => _act(v, a),
                  onPromo: () => _promo(v),
                ),
                const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

const _statKeys = <String>[
  'views',
  'applications',
  'chats',
  'calls',
  'invites',
  'hires',
];

class _VacancyCard extends StatelessWidget {
  const _VacancyCard({
    required this.vacancy,
    required this.writable,
    required this.canSubmit,
    required this.onEdit,
    required this.onAction,
    required this.onPromo,
  });

  final Vacancy vacancy;
  final bool writable;
  final bool canSubmit;
  final VoidCallback onEdit;
  final ValueChanged<VacancyAction> onAction;
  final VoidCallback onPromo;

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    String t(String key) => language.translate(key);
    final v = vacancy;
    final stats = <String, int>{
      'views': v.stats.views,
      'applications': v.stats.applications,
      'chats': v.stats.chats,
      'calls': v.stats.calls,
      'invites': v.stats.invites,
      'hires': v.stats.hires,
    };
    return JobsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  v.title.isEmpty ? t('jobs_list_untitled') : v.title,
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              JobsBadge(
                t('jobs_status_${v.status}'),
                tone: vacancyStatusTone(v.status),
              ),
            ],
          ),
          if (v.salaryText.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              v.salaryText,
              style: textStyles.bodyMono.copyWith(
                fontSize: 14,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            [
              if (v.category != null) t('jobs_category_${v.category}'),
              if (v.expiresAt != null)
                '${t('jobs_list_expires')} ${jobsDate(context, v.expiresAt)}',
              if (v.pinnedUntil != null)
                '${t('jobs_list_pinned')} ${jobsDate(context, v.pinnedUntil)}',
              if (v.complaintsOpen > 0)
                '${t('jobs_list_complaints')}: ${v.complaintsOpen}',
            ].join(' · '),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          if (v.hasPending) ...[
            const SizedBox(height: 6),
            JobsBanner(
              language.translate(
                'jobs_form_pendingEdit',
                params: {
                  'at': jobsDate(
                    context,
                    DateTime.tryParse('${v.raw['pending_at'] ?? ''}'),
                    style: LocalizedDateTimeStyle.dateTime,
                  ),
                },
              ),
              tone: JobsTone.brand,
            ),
          ],
          if (v.rejectReason != null && v.status == 'draft') ...[
            const SizedBox(height: 6),
            JobsBanner(
              '${t('jobs_form_rejected')}: ${v.rejectReason}',
              tone: JobsTone.bad,
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final k in _statKeys)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceNested,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${t('jobs_stats_$k')}: ${stats[k]}',
                    style: textStyles.smallSans.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
            ],
          ),
          if (writable) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              children: [
                if (vacancyEditable(v.status))
                  TextButton(
                    key: ValueKey('jobs-edit-${v.id}'),
                    onPressed: onEdit,
                    child: Text(t('common_edit')),
                  ),
                for (final a in vacancyActionsFor(v.status))
                  TextButton(
                    key: ValueKey('jobs-${a.name}-${v.id}'),
                    onPressed: a == VacancyAction.submit && !canSubmit
                        ? null
                        : () => onAction(a),
                    style: a == VacancyAction.close
                        ? TextButton.styleFrom(
                            foregroundColor: colors.accentRed,
                          )
                        : null,
                    child: Text(t('jobs_action_${a.name}')),
                  ),
                if (vacancyPromotable(v.status))
                  TextButton(
                    key: ValueKey('jobs-promo-${v.id}'),
                    onPressed: onPromo,
                    child: Text(t('jobs_action_promo')),
                  ),
              ],
            ),
            if (v.status == 'draft' && !canSubmit)
              Text(
                t('jobs_partner_askOwner'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textTooltip,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class JobChatsTab extends StatefulWidget {
  const JobChatsTab({super.key, this.onUnreadChanged});

  final VoidCallback? onUnreadChanged;

  @override
  State<JobChatsTab> createState() => _JobChatsTabState();
}

class _JobChatsTabState extends State<JobChatsTab> {
  var _loading = true;
  String? _error;
  List<JobThread> _threads = const [];
  var _onlyUnread = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = null;
    });
    try {
      final list = await context.read<JobsRepository>().chats();
      if (!mounted) return;
      setState(() {
        _threads = list;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _open(JobThread thread) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            JobChatScreen(threadId: thread.id, title: thread.peerName),
      ),
    );
    if (!mounted) return;
    widget.onUnreadChanged?.call();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final shown = _onlyUnread
        ? _threads.where((t) => t.staffUnread > 0).toList()
        : _threads;
    return JobsAsync(
      loading: _loading,
      error: _threads.isEmpty ? _error : null,
      onRetry: _load,
      child: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(language.translate('jobs_chat_onlyUnread')),
              value: _onlyUnread,
              onChanged: (v) => setState(() => _onlyUnread = v),
            ),
            if (shown.isEmpty)
              JobsEmpty(
                title: language.translate(
                  _onlyUnread ? 'jobs_chat_noUnread' : 'jobs_chat_noThreads',
                ),
                text: _onlyUnread
                    ? null
                    : language.translate('jobs_chat_noThreadsDesc'),
              ),
            for (final th in shown) ...[
              JobsCard(
                key: ValueKey('job-thread-${th.id}'),
                onTap: () => _open(th),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            th.peerName,
                            style: textStyles.bodySans.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            th.vacancyTitle,
                            style: textStyles.captionSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          if (th.lastText != null)
                            Text(
                              th.lastText!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textStyles.captionSans,
                            ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          jobsDate(
                            context,
                            th.lastAt,
                            style: LocalizedDateTimeStyle.dayMonthTime,
                          ),
                          style: textStyles.smallMono.copyWith(
                            color: colors.textTooltip,
                          ),
                        ),
                        const SizedBox(height: 4),
                        if (th.blocked)
                          JobsBadge(
                            language.translate('jobs_chat_blockedBadge'),
                            tone: JobsTone.bad,
                          )
                        else if (th.staffUnread > 0)
                          JobsBadge('${th.staffUnread}', tone: JobsTone.brand),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }
}

class JobPartnerTab extends StatefulWidget {
  const JobPartnerTab({super.key});

  @override
  State<JobPartnerTab> createState() => _JobPartnerTabState();
}

class _JobPartnerTabState extends State<JobPartnerTab> {
  var _loading = true;
  String? _error;
  JobPartnerPayload? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await context.read<JobsRepository>().partner();
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _edit(JobPartner partner) async {
    final repo = context.read<JobsRepository>();
    final form = await showPartnerForm(context, partner: partner);
    if (form == null || !mounted) return;
    try {
      final data = await repo.savePartner(
        name: form.name,
        about: form.about,
        city: form.city,
        logoPath: partner.logo,
      );
      if (!mounted) return;
      setState(() => _data = data);
      jobsToast(context, 'jobs_toast_partnerSaved');
    } catch (error) {
      if (mounted) jobsToast(context, error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final data = _data;
    String t(String key) => language.translate(key);
    return JobsAsync(
      loading: _loading,
      error: data == null ? _error : null,
      onRetry: _load,
      child: data == null
          ? const SizedBox.shrink()
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                JobsCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              data.partner.name.isEmpty
                                  ? t('jobs_partner_noName')
                                  : data.partner.name,
                              style: textStyles.h2Sans,
                            ),
                          ),
                          JobsBadge(
                            data.partner.verified
                                ? t('jobs_partner_verified')
                                : t('jobs_partner_notVerifiedShort'),
                            tone: data.partner.verified
                                ? JobsTone.good
                                : JobsTone.warn,
                          ),
                        ],
                      ),
                      if (data.partner.city != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          data.partner.city!,
                          style: textStyles.captionSans.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                      if (data.partner.about.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(data.partner.about, style: textStyles.bodySans),
                      ],
                      if (canWriteJobs(context)) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          key: const ValueKey('jobs-partner-edit'),
                          onPressed: () => _edit(data.partner),
                          icon: const Icon(TablerIcons.edit, size: 18),
                          label: Text(t('jobs_partner_edit')),
                        ),
                      ],
                    ],
                  ),
                ),
                if (data.partner.blocked) ...[
                  const SizedBox(height: 12),
                  JobsBanner(t('jobs_partner_blocked'), tone: JobsTone.bad),
                ],
                const SizedBox(height: 12),
                Text(
                  t('jobs_promo_prices'),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  data.promoPrices.trim().isEmpty
                      ? t('jobs_promo_noPrices')
                      : data.promoPrices,
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ],
            ),
    );
  }
}
