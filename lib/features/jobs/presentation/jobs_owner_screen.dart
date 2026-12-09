import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/routing/payk_back.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../domain/jobs_models.dart';
import '../domain/jobs_repository.dart';
import 'jobs_widgets.dart';

const _ownerTabs = <String>[
  'queue',
  'companies',
  'complaints',
  'promo',
  'bans',
  'metrics',
];

/// «Вакансии» владельца сети: переключатель раздела, модерация, компании,
/// жалобы, продвижение, запреты и метрики (web `views/jobs-owner`).
class JobsOwnerScreen extends StatefulWidget {
  const JobsOwnerScreen({super.key, this.initialTab});

  /// queue | companies | complaints | promo | bans | metrics — из уведомлений.
  final String? initialTab;

  @override
  State<JobsOwnerScreen> createState() => _JobsOwnerScreenState();
}

class _JobsOwnerScreenState extends State<JobsOwnerScreen> {
  var _loading = true;
  String? _error;
  JobsSettings? _settings;
  List<QueueItem> _queue = const [];
  List<OwnerPartner> _partners = const [];
  List<JobComplaint> _complaints = const [];
  List<PromoRequest> _promo = const [];
  List<JobBan> _bans = const [];
  JobsMetrics? _metrics;
  var _busy = false;

  NetworkJobsRepository get _repo => context.read<NetworkJobsRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final r = await Future.wait<Object>([
        _repo.settings(),
        _repo.queue(),
        _repo.partners(),
        _repo.complaints(),
        _repo.promo(),
        _repo.bans(),
        _repo.metrics(),
      ]);
      if (!mounted) return;
      setState(() {
        _settings = r[0] as JobsSettings;
        _queue = r[1] as List<QueueItem>;
        _partners = r[2] as List<OwnerPartner>;
        _complaints = r[3] as List<JobComplaint>;
        _promo = r[4] as List<PromoRequest>;
        _bans = r[5] as List<JobBan>;
        _metrics = r[6] as JobsMetrics;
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

  String _t(String key, [Map<String, Object?> params = const {}]) =>
      context.read<LanguageCubit>().translate(key, params: params);

  Future<void> _toggle(bool next) async {
    final settings = _settings;
    if (settings == null) return;
    final ok = await showConfirmDialog(
      context,
      title: _t(next ? 'jobs_owner_enableTitle' : 'jobs_owner_disableTitle'),
      message: _t(next ? 'jobs_owner_enableMsg' : 'jobs_owner_disableMsg'),
      confirmLabel: _t(next ? 'jobs_owner_enableOk' : 'jobs_owner_disableOk'),
      destructive: !next,
    );
    if (!ok || !mounted) return;
    await _run(
      () => _repo.saveSettings(
        jobsEnabled: next,
        promoPrices: settings.promoPrices,
      ),
      next ? 'jobs_owner_toast_enabled' : 'jobs_owner_toast_disabled',
    );
  }

  Future<void> _editPrices() async {
    final settings = _settings;
    if (settings == null) return;
    final text = await askJobsText(
      context,
      title: _t('jobs_owner_prices'),
      label: _t('jobs_owner_prices'),
      hint: _t('jobs_owner_pricesPh'),
      message: _t('jobs_owner_pricesHint'),
      submit: _t('jobs_owner_pricesSave'),
      initial: settings.promoPrices,
      required: false,
    );
    if (text == null || !mounted) return;
    await _run(
      () => _repo.saveSettings(
        jobsEnabled: settings.jobsEnabled,
        promoPrices: text,
      ),
      'jobs_owner_toast_prices',
    );
  }

  Future<void> _reject(QueueItem item) async {
    final reason = await askJobsText(
      context,
      title: _t('jobs_owner_rejectTitle'),
      label: _t('jobs_owner_rejectReason'),
      hint: _t('jobs_owner_rejectReasonPh'),
      submit: _t('jobs_owner_rejectSend'),
      danger: true,
    );
    if (reason == null || !mounted) return;
    await _run(
      () => _repo.reject(item.vacancy.id, reason),
      'jobs_owner_toast_rejected',
    );
  }

  Future<void> _blockPartner(OwnerPartner p) async {
    if (p.partner.blocked) {
      await _run(
        () => _repo.patchPartner(p.partner.storeId, blocked: false),
        'jobs_owner_toast_partner',
      );
      return;
    }
    final reason = await askJobsText(
      context,
      title: _t('jobs_owner_blockTitle'),
      label: _t('jobs_owner_blockReason'),
      message: _t('jobs_owner_blockMsg'),
      submit: _t('jobs_owner_block'),
      danger: true,
    );
    if (reason == null || !mounted) return;
    await _run(
      () => _repo.patchPartner(
        p.partner.storeId,
        blocked: true,
        blockedReason: reason,
      ),
      'jobs_owner_toast_partner',
    );
  }

  Future<void> _decidePromo(PromoRequest p, bool done) async {
    final note = await askJobsText(
      context,
      title: _t(done ? 'jobs_owner_promoDone' : 'jobs_owner_promoDecline'),
      label: _t('jobs_owner_prices'),
      submit: _t(done ? 'jobs_owner_promoDone' : 'jobs_owner_promoDecline'),
      required: false,
    );
    if (note == null || !mounted) return;
    await _run(
      () =>
          _repo.decidePromo(p.id, done: done, note: note.isEmpty ? null : note),
      'jobs_owner_toast_decided',
    );
  }

  Future<void> _decideComplaint(
    JobComplaint c, {
    required bool accept,
    required bool restore,
  }) async {
    await _run(
      () => _repo.decideComplaint(c.id, accept: accept, restore: restore),
      'jobs_owner_toast_decided',
    );
  }

  Future<void> _banMember(JobComplaint c) async {
    final reason = await askJobsText(
      context,
      title: _t('jobs_owner_banMember'),
      label: _t('jobs_owner_banReason'),
      submit: _t('jobs_owner_banMember'),
      danger: true,
    );
    if (reason == null || !mounted) return;
    await _run(
      () => _repo.addBan(memberId: c.targetId, reason: reason),
      'jobs_owner_toast_banned',
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final settings = _settings;
    final overdue = _queue.where((q) => q.overdue).length;
    final openComplaints = _complaints.where((c) => c.status == 'open').length;
    final pendingPromo = _promo.where((p) => p.status == 'pending').length;
    String label(String tab) {
      final base = language.translate('jobs_owner_tab_$tab');
      return switch (tab) {
        'queue' when _queue.isNotEmpty => '$base · ${_queue.length}',
        'complaints' when openComplaints > 0 => '$base · $openComplaints',
        'promo' when pendingPromo > 0 => '$base · $pendingPromo',
        'bans' => language.translate('jobs_owner_bans'),
        _ => base,
      };
    }

    final initial = _ownerTabs.indexOf(widget.initialTab ?? 'queue');
    return PaykBackScope(
      nested: true,
      fallback: '/network',
      child: DefaultTabController(
        length: _ownerTabs.length,
        initialIndex: initial < 0 ? 0 : initial,
        child: Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            title: Text(language.translate('jobs_owner_title')),
            bottom: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                for (final tab in _ownerTabs)
                  Tab(key: ValueKey('jobs-owner-tab-$tab'), text: label(tab)),
              ],
            ),
          ),
          body: JobsAsync(
            loading: _loading,
            error: settings == null ? _error : null,
            onRetry: _load,
            child: Column(
              children: [
                if (settings != null)
                  Material(
                    color: colors.surface,
                    child: SwitchListTile(
                      key: const ValueKey('jobs-owner-enabled'),
                      title: Text(language.translate('jobs_owner_enabled')),
                      subtitle: Text(
                        language.translate(
                          settings.jobsEnabled
                              ? 'jobs_owner_enabledOn'
                              : 'jobs_owner_enabledOff',
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: settings.jobsEnabled
                              ? colors.accentGreen
                              : colors.textTooltip,
                        ),
                      ),
                      value: settings.jobsEnabled,
                      onChanged: _toggle,
                    ),
                  ),
                if (overdue > 0)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    child: JobsBanner(
                      language.translate(
                        'jobs_owner_queueCount',
                        params: {'n': _queue.length, 'm': overdue},
                      ),
                      tone: JobsTone.bad,
                    ),
                  ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _list(
                        emptyText: 'jobs_owner_queueEmptyDesc',
                        _queue.isEmpty,
                        'jobs_owner_queueEmpty',
                        [for (final q in _queue) _queueCard(q)],
                      ),
                      _list(_partners.isEmpty, 'jobs_owner_companiesEmpty', [
                        for (final p in _partners) _partnerCard(p),
                      ]),
                      _list(
                        emptyText: 'jobs_owner_complaintsEmptyDesc',
                        _complaints.isEmpty,
                        'jobs_owner_complaintsEmpty',
                        [for (final c in _complaints) _complaintCard(c)],
                      ),
                      _list(false, '', [
                        _pricesCard(settings),
                        if (_promo.isEmpty)
                          JobsEmpty(
                            title: language.translate('jobs_owner_promoEmpty'),
                          ),
                        for (final p in _promo) _promoCard(p),
                      ]),
                      _list(
                        _bans.where((b) => b.active).isEmpty,
                        'jobs_owner_bansEmpty',
                        [
                          for (final b in _bans.where((b) => b.active))
                            _banCard(b),
                        ],
                      ),
                      _list(false, '', [_metricsView()]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(
    bool empty,
    String emptyKey,
    List<Widget> children, {
    String? emptyText,
  }) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: empty
            ? [
                JobsEmpty(
                  title: _t(emptyKey),
                  text: emptyText == null ? null : _t(emptyText),
                ),
              ]
            : [
                for (final c in children) ...[c, const SizedBox(height: 10)],
              ],
      ),
    );
  }

  Widget _title(String text, {Widget? trailing}) => Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: context.textStyles.bodySans.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      ?trailing,
    ],
  );

  Widget _caption(String text, {Color? color}) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Text(
      text,
      style: context.textStyles.captionSans.copyWith(
        color: color ?? context.colors.textSecondary,
      ),
    ),
  );

  String _diffValue(Object? v) {
    if (v == null || v == '' || (v is List && v.isEmpty)) {
      return _t('jobs_owner_empty');
    }
    if (v is bool) return _t(v ? 'jobs_owner_yes' : 'jobs_owner_no');
    if (v is List) return v.join(', ');
    return '$v';
  }

  Widget _queueCard(QueueItem q) {
    final colors = context.colors;
    final v = q.vacancy;
    return JobsCard(
      key: ValueKey('jobs-queue-${v.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            v.title,
            trailing: JobsBadge(
              _t(
                q.kind == 'edit' ? 'jobs_owner_kindEdit' : 'jobs_owner_kindNew',
              ),
              tone: q.kind == 'edit' ? JobsTone.brand : JobsTone.neutral,
            ),
          ),
          _caption(
            [
              q.store,
              if (v.salaryText.isNotEmpty) v.salaryText,
              _t('jobs_owner_since', {
                'at': jobsDate(
                  context,
                  q.since,
                  style: LocalizedDateTimeStyle.dayMonthTime,
                ),
              }),
            ].join(' · '),
          ),
          if (q.overdue)
            _caption(_t('jobs_owner_overdue'), color: colors.accentRed),
          if (q.diff.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final e in q.diff.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${_t('jobs_owner_diffField_${e.key}')}: ',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: _diffValue(e.value.$1),
                        style: TextStyle(
                          color: colors.accentRed,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const TextSpan(text: ' → '),
                      TextSpan(
                        text: _diffValue(e.value.$2),
                        style: TextStyle(color: colors.accentGreen),
                      ),
                    ],
                  ),
                  style: context.textStyles.captionSans,
                ),
              ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('jobs-reject-${v.id}'),
                  onPressed: () => _reject(q),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colors.accentRed,
                  ),
                  child: Text(_t('jobs_owner_reject')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  key: ValueKey('jobs-approve-${v.id}'),
                  onPressed: () => _run(
                    () => _repo.approve(v.id),
                    'jobs_owner_toast_approved',
                  ),
                  child: Text(_t('jobs_owner_approve')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _partnerCard(OwnerPartner p) {
    final partner = p.partner;
    return JobsCard(
      key: ValueKey('jobs-partner-${partner.storeId}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            p.storeName,
            trailing: JobsBadge(
              _t(
                partner.blocked
                    ? 'jobs_owner_blocked'
                    : partner.verified
                    ? 'jobs_owner_verified'
                    : 'jobs_owner_notVerified',
              ),
              tone: partner.blocked
                  ? JobsTone.bad
                  : partner.verified
                  ? JobsTone.good
                  : JobsTone.warn,
            ),
          ),
          _caption(
            partner.name.isEmpty ? _t('jobs_owner_noProfile') : partner.name,
          ),
          _caption(
            '${_t('jobs_owner_companyPublished', {'n': p.published})} · '
            '${_t('jobs_owner_companyModeration', {'n': p.moderation})}',
          ),
          if (partner.blocked && partner.blockedReason != null)
            _caption(partner.blockedReason!, color: context.colors.accentRed),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: () => _run(
                  () => _repo.patchPartner(
                    partner.storeId,
                    verified: !partner.verified,
                  ),
                  'jobs_owner_toast_partner',
                ),
                child: Text(
                  _t(
                    partner.verified
                        ? 'jobs_owner_unverify'
                        : 'jobs_owner_verify',
                  ),
                ),
              ),
              TextButton(
                onPressed: () => _blockPartner(p),
                child: Text(
                  _t(
                    partner.blocked ? 'jobs_owner_unblock' : 'jobs_owner_block',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _complaintCard(JobComplaint c) {
    final open = c.status == 'open';
    return JobsCard(
      key: ValueKey('jobs-complaint-${c.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            _t('jobs_owner_target_${c.target}'),
            trailing: JobsBadge(
              _t('jobs_owner_complaintStatus_${c.status}'),
              tone: open ? JobsTone.warn : JobsTone.muted,
            ),
          ),
          if (c.vacancyTitle != null) _caption(c.vacancyTitle!),
          if (c.target == 'member')
            _caption(_t('jobs_owner_fromMember', {'id': c.targetId})),
          const SizedBox(height: 6),
          Text(c.reason, style: context.textStyles.bodySans),
          if (c.vacancyStatus == 'hidden' && open)
            _caption(
              _t('jobs_owner_vacancyHidden'),
              color: context.colors.accentAmber,
            ),
          if (c.decisionNote != null) _caption(c.decisionNote!),
          _caption(jobsDate(context, c.createdAt)),
          if (open)
            Wrap(
              spacing: 4,
              children: [
                if (c.target == 'vacancy') ...[
                  TextButton(
                    onPressed: () =>
                        _decideComplaint(c, accept: true, restore: false),
                    child: Text(_t('jobs_owner_closeVacancy')),
                  ),
                  TextButton(
                    onPressed: () =>
                        _decideComplaint(c, accept: false, restore: true),
                    child: Text(_t('jobs_owner_restoreVacancy')),
                  ),
                ] else ...[
                  TextButton(
                    onPressed: () =>
                        _decideComplaint(c, accept: true, restore: false),
                    child: Text(_t('jobs_owner_acceptComplaint')),
                  ),
                  TextButton(
                    onPressed: () =>
                        _decideComplaint(c, accept: false, restore: false),
                    child: Text(_t('jobs_owner_rejectComplaint')),
                  ),
                ],
                if (c.target == 'member')
                  TextButton(
                    onPressed: () => _banMember(c),
                    child: Text(_t('jobs_owner_banMember')),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _pricesCard(JobsSettings? settings) {
    return JobsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(_t('jobs_owner_prices')),
          _caption(
            (settings?.promoPrices.trim().isEmpty ?? true)
                ? _t('jobs_promo_noPrices')
                : settings!.promoPrices,
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('jobs-owner-prices'),
            onPressed: _editPrices,
            child: Text(_t('jobs_owner_pricesSave')),
          ),
        ],
      ),
    );
  }

  Widget _promoCard(PromoRequest p) {
    final pending = p.status == 'pending';
    return JobsCard(
      key: ValueKey('jobs-promo-${p.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            p.title ?? '#${p.vacancyId}',
            trailing: JobsBadge(
              _t('jobs_owner_promoStatus_${p.status}'),
              tone: pending
                  ? JobsTone.warn
                  : p.status == 'done'
                  ? JobsTone.good
                  : JobsTone.muted,
            ),
          ),
          _caption(
            [
              if (p.store != null) p.store!,
              _t('jobs_owner_promoKind_${p.kind}', {'n': p.days}),
              jobsDate(context, p.createdAt),
            ].join(' · '),
          ),
          if (p.priceNote != null) _caption(p.priceNote!),
          if (pending)
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () => _decidePromo(p, true),
                  child: Text(_t('jobs_owner_promoDone')),
                ),
                TextButton(
                  onPressed: () => _decidePromo(p, false),
                  child: Text(_t('jobs_owner_promoDecline')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _banCard(JobBan b) {
    return JobsCard(
      key: ValueKey('jobs-ban-${b.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _title(
            b.memberId != null
                ? _t('jobs_owner_banMemberLabel', {'id': b.memberId})
                : '${_t('jobs_owner_banStoreLabel')} #${b.storeId ?? ''}',
          ),
          _caption(b.reason),
          _caption(jobsDate(context, b.createdAt)),
          TextButton(
            onPressed: () =>
                _run(() => _repo.liftBan(b.id), 'jobs_owner_toast_unbanned'),
            child: Text(_t('jobs_owner_lift')),
          ),
        ],
      ),
    );
  }

  Widget _metricsView() {
    final m = _metrics;
    if (m == null || m.opensByDay.isEmpty && m.appsItems.isEmpty) {
      return JobsEmpty(title: _t('jobs_owner_noData'));
    }
    final textStyles = context.textStyles;
    Widget tile(String label, String value, [String? hint]) => JobsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: textStyles.captionSans),
          const SizedBox(height: 4),
          Text(
            value,
            style: textStyles.h1Mono.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          if (hint != null) _caption(hint),
        ],
      ),
    );
    final share = m.answered48hShare;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(_t('jobs_owner_days30'), style: textStyles.captionSans),
        const SizedBox(height: 8),
        tile(
          _t('jobs_owner_opens'),
          '${m.opensTotal}',
          _t('jobs_owner_opensHint'),
        ),
        const SizedBox(height: 8),
        tile(_t('jobs_owner_appsAvg'), m.appsAvg.toStringAsFixed(1)),
        const SizedBox(height: 8),
        tile(
          _t('jobs_owner_answered48'),
          share == null ? '—' : '${(share * 100).round()} %',
        ),
        const SizedBox(height: 8),
        tile(_t('jobs_owner_hires'), '${m.hires}'),
        if (m.appsItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          _title(_t('jobs_owner_topVacancies')),
          for (final r in m.appsItems)
            _caption('${r.title} · ${r.store} — ${r.applications}'),
        ],
        if (m.timeToFirstVacancy.isNotEmpty) ...[
          const SizedBox(height: 12),
          _title(_t('jobs_owner_timeToFirst')),
          _caption(_t('jobs_owner_timeToFirstHint')),
          for (final r in m.timeToFirstVacancy)
            _caption(
              '${r.store} — ${r.hours == null ? '—' : _t('jobs_owner_hours', {'n': r.hours!.round()})}',
            ),
        ],
      ],
    );
  }
}
