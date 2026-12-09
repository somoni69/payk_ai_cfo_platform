import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import 'loyalty_care_ui.dart';
import 'loyalty_format.dart';

// ---------------------------------------------------------------- победители розыгрыша

/// Победитель с проверкой: чеки за период, «Подтвердить» / «Отклонить».
class RaffleWinnerCard extends StatefulWidget {
  const RaffleWinnerCard({
    super.key,
    required this.raffleId,
    required this.winner,
    required this.canEdit,
    required this.onChanged,
  });

  final int raffleId;
  final RaffleWinner winner;
  final bool canEdit;
  final ValueChanged<RaffleDetail> onChanged;

  @override
  State<RaffleWinnerCard> createState() => _RaffleWinnerCardState();
}

class _RaffleWinnerCardState extends State<RaffleWinnerCard> {
  var _busy = false;

  Future<void> _confirm() async {
    final repo = context.read<LoyaltyCareRepository>();
    await _run(
      () => repo.confirmRaffleWinner(widget.raffleId, widget.winner.id!),
    );
  }

  Future<void> _reject() async {
    final repo = context.read<LoyaltyCareRepository>();
    final language = context.read<LanguageCubit>();
    final reason = await _askReason(context, language);
    if (reason == null || !mounted) return;
    await _run(
      () => repo.rejectRaffleWinner(
        widget.raffleId,
        widget.winner.id!,
        reason: reason,
      ),
    );
  }

  Future<void> _run(Future<RaffleDetail> Function() action) async {
    setState(() => _busy = true);
    try {
      final detail = await action();
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onChanged(detail);
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      careSnack(
        context,
        context.read<LanguageCubit>().resolveMessage(error.toString()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final w = widget.winner;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(child: Text('${w.place}')),
            title: Text('${w.name} · ${w.code}'),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(w.phone),
                Wrap(
                  spacing: 6,
                  children: [
                    CarePill(
                      language.translate('loyalty_raffle_winner_${w.status}'),
                      tone: switch (w.status) {
                        'confirmed' => CareTone.ok,
                        'rejected' => CareTone.bad,
                        _ => CareTone.warn,
                      },
                    ),
                    if (w.isStaff)
                      CarePill(
                        language.translate('loyalty_raffle_staff_badge'),
                        tone: CareTone.bad,
                      ),
                    if (w.staffRelative)
                      CarePill(
                        language.translate('loyalty_raffle_relative_badge'),
                        tone: CareTone.warn,
                      ),
                  ],
                ),
                if (w.reason != null)
                  Text(
                    w.reason!,
                    style: text.smallSans.copyWith(color: colors.accentRed),
                  ),
              ],
            ),
          ),
          if (w.bills.isNotEmpty)
            for (final b in w.bills)
              Text(
                '№${b.extId} · ${loyaltyFormatLabel(language, b.format)} · ${careDate(b.saleAt, withTime: true)} · '
                '${careMoney(context, b.amount)}'
                '${b.returned > 0 ? ' (−${careMoney(context, b.returned)})' : ''}'
                '${b.codes.isNotEmpty ? ' · ${b.codes.join(', ')}' : ''}',
                style: text.smallSans,
              ),
          if (widget.canEdit && w.needsCheck)
            Wrap(
              spacing: 8,
              children: [
                ElevatedButton(
                  onPressed: _busy ? null : _confirm,
                  child: Text(language.translate('loyalty_raffle_confirm')),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : _reject,
                  child: Text(
                    language.translate('loyalty_raffle_reject'),
                    style: TextStyle(color: colors.accentRed),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

Future<String?> _askReason(BuildContext context, LanguageCubit language) async {
  final ctrl = TextEditingController();
  try {
    return await showDialog<String>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_raffle_reject')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 300,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_raffle_reject_reason'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              final v = ctrl.text.trim();
              if (v.length >= 3) Navigator.pop(dlg, v);
            },
            child: Text(language.translate('loyalty_raffle_reject')),
          ),
        ],
      ),
    );
  } finally {
    WidgetsBinding.instance.addPostFrameCallback((_) => ctrl.dispose());
  }
}

// ---------------------------------------------------------------- выдачи промокодов

Future<void> showRaffleIssuesSheet(BuildContext context, int raffleId) {
  final repo = context.read<LoyaltyCareRepository>();
  final language = context.read<LanguageCubit>();
  final search = TextEditingController();
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_raffle_issues'),
    disposables: [search],
    builder: (ctx, _) =>
        _IssuesBody(repo: repo, raffleId: raffleId, search: search),
  );
}

class _IssuesBody extends StatefulWidget {
  const _IssuesBody({
    required this.repo,
    required this.raffleId,
    required this.search,
  });

  final LoyaltyCareRepository repo;
  final int raffleId;
  final TextEditingController search;

  @override
  State<_IssuesBody> createState() => _IssuesBodyState();
}

class _IssuesBodyState extends State<_IssuesBody> {
  Timer? _debounce;
  var _state = '';
  var _seq = 0;
  List<RaffleIssueRow>? _items;
  var _more = false;
  var _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    final seq = append ? _seq : ++_seq;
    if (append) setState(() => _loadingMore = true);
    try {
      final page = await widget.repo.raffleIssues(
        widget.raffleId,
        q: widget.search.text,
        state: _state,
        beforeId: append && (_items?.isNotEmpty ?? false)
            ? _items!.last.id
            : null,
      );
      if (!mounted || seq != _seq) return;
      setState(() {
        _items = append ? [...?_items, ...page.items] : page.items;
        _more = page.more;
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = error.toString();
        _loadingMore = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.search,
          decoration: InputDecoration(
            prefixIcon: const Icon(TablerIcons.search),
            labelText: language.translate('loyalty_raffle_issues_search'),
          ),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 350), _load);
          },
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final s in const ['', 'ok', 'retry'])
              ChoiceChip(
                label: Text(
                  language.translate(
                    s.isEmpty ? 'cash_receipt_all' : 'loyalty_raffle_issue_$s',
                  ),
                ),
                selected: _state == s,
                onSelected: (_) {
                  setState(() => _state = s);
                  _load();
                },
              ),
          ],
        ),
        if (_error != null) CareError(error: _error!, onRetry: _load),
        if (items == null && _error == null)
          const CareLoading()
        else if (items != null && items.isEmpty)
          CareEmpty(title: language.translate('loyalty_raffle_issues_empty'))
        else if (items != null) ...[
          for (final r in items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${r.name} · ${r.phone}',
                style: r.state == 'retry'
                    ? TextStyle(color: colors.accentAmber)
                    : null,
              ),
              subtitle: Text(
                [
                  '№${r.billExtId ?? '—'} · ${loyaltyFormatLabel(language, r.format)} · ${careMoney(context, r.amount)} · ${careDate(r.saleAt, withTime: true)}',
                  [
                    language.translate(
                      'loyalty_raffle_issue_tickets',
                      params: {'n': r.tickets},
                    ),
                    language.translate('loyalty_raffle_via_${r.via}'),
                    ?r.terminal,
                    ?r.cashier,
                  ].join(' · '),
                  if (r.codes.isNotEmpty)
                    r.codes
                        .map(
                          (c) =>
                              '${c.code} (${loyaltyRaffleCodeStateLabel(language, c.state)})',
                        )
                        .join(', '),
                  if (r.error != null) '${r.error} · ×${r.attempts}',
                ].join('\n'),
                style: text.smallSans,
              ),
              isThreeLine: true,
            ),
          if (_more)
            TextButton(
              onPressed: _loadingMore ? null : () => _load(append: true),
              child: Text(language.translate('loyalty_more')),
            ),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- досыпать промокоды

/// Промокоды за чеки периода, которые прошли без выдачи: сначала расчёт,
/// потом «Выдать». true — выдано.
Future<bool> showRaffleBackfillSheet(BuildContext context, int raffleId) async {
  final repo = context.read<LoyaltyCareRepository>();
  final language = context.read<LanguageCubit>();
  var applied = false;
  await LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_raffle_backfill'),
    builder: (ctx, _) => _BackfillBody(
      repo: repo,
      raffleId: raffleId,
      onApplied: () => applied = true,
    ),
  );
  return applied;
}

class _BackfillBody extends StatefulWidget {
  const _BackfillBody({
    required this.repo,
    required this.raffleId,
    required this.onApplied,
  });

  final LoyaltyCareRepository repo;
  final int raffleId;
  final VoidCallback onApplied;

  @override
  State<_BackfillBody> createState() => _BackfillBodyState();
}

class _BackfillBodyState extends State<_BackfillBody> {
  RaffleBackfill? _result;
  String? _error;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _run(false);
  }

  Future<void> _run(bool apply) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await widget.repo.backfillRaffle(widget.raffleId, apply: apply);
      if (!mounted) return;
      if (r.applied) widget.onApplied();
      setState(() {
        _result = r;
        _busy = false;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = error.toString();
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;
    final r = _result;
    if (r == null) {
      return _error != null
          ? CareError(error: _error!, onRetry: () => _run(false))
          : const CareLoading(rows: 2);
    }
    final summary = language.translate(
      r.applied
          ? 'loyalty_raffle_backfill_done'
          : 'loyalty_raffle_backfill_preview',
      params: {
        'bills': r.bills,
        'members': r.members,
        'codes': r.codes,
        'since': careDate(r.since, withTime: true),
        'until': careDate(r.until, withTime: true),
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CareNote(
          tone: r.applied ? CareTone.ok : CareTone.info,
          child: Text(summary),
        ),
        for (final s in r.sample)
          Text(
            '№${s.billExtId ?? '—'} · ${loyaltyFormatLabel(language, s.format)} · ${careMoney(context, s.amount)} · ${s.name} · ${s.codes}',
            style: text.smallSans,
          ),
        if (_error != null) CareError(error: _error!),
        const SizedBox(height: 8),
        if (!r.applied && r.codes > 0)
          ElevatedButton(
            onPressed: _busy ? null : () => _run(true),
            child: Text(language.translate('loyalty_raffle_backfill_apply')),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- сотрудники в розыгрышах

Future<void> showRaffleStaffSheet(BuildContext context) {
  final repo = context.read<LoyaltyCareRepository>();
  final language = context.read<LanguageCubit>();
  final search = TextEditingController();
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_raffle_staff'),
    disposables: [search],
    builder: (ctx, _) => _StaffBody(repo: repo, search: search),
  );
}

class _StaffBody extends StatefulWidget {
  const _StaffBody({required this.repo, required this.search});

  final LoyaltyCareRepository repo;
  final TextEditingController search;

  @override
  State<_StaffBody> createState() => _StaffBodyState();
}

class _StaffBodyState extends State<_StaffBody> {
  Timer? _debounce;
  var _searchSeq = 0;
  RaffleStaffView? _view;
  List<RaffleStaffRow> _found = const [];
  String? _error;
  final _busy = <int>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final view = await widget.repo.raffleStaff();
      if (mounted) setState(() => _view = view);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final seq = ++_searchSeq;
      try {
        final rows = await widget.repo.searchRaffleStaff(q);
        if (mounted && seq == _searchSeq) setState(() => _found = rows);
      } catch (_) {}
    });
  }

  Future<void> _mark(
    RaffleStaffRow row, {
    bool? isStaff,
    bool? relative,
  }) async {
    final language = context.read<LanguageCubit>();
    setState(() => _busy.add(row.memberId));
    try {
      final res = await widget.repo.markRaffleStaff(
        row.memberId,
        isStaff: isStaff,
        staffRelative: relative,
      );
      if (!mounted) return;
      _busy.remove(row.memberId);
      careSnack(
        context,
        language.translate(
          'loyalty_raffle_staff_saved',
          params: {'added': res.added, 'cancelled': res.cancelled},
        ),
      );
      setState(() {
        _found = [
          for (final f in _found)
            f.memberId == row.memberId
                ? f.copyWith(
                    isStaff: res.isStaff,
                    staffRelative: res.staffRelative,
                  )
                : f,
        ];
      });
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy.remove(row.memberId));
      careSnack(context, language.resolveMessage(error.toString()));
    }
  }

  Widget _row(RaffleStaffRow r) {
    final language = context.read<LanguageCubit>();
    final busy = _busy.contains(r.memberId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('${r.name} · ${r.phone}'),
        if (r.employees.isNotEmpty)
          Text(
            r.employees.join(', '),
            style: context.textStyles.smallSans.copyWith(
              color: context.colors.textSecondary,
            ),
          ),
        Wrap(
          spacing: 8,
          children: [
            FilterChip(
              label: Text(language.translate('loyalty_raffle_staff_badge')),
              selected: r.isStaff,
              onSelected: busy ? null : (v) => _mark(r, isStaff: v),
            ),
            FilterChip(
              label: Text(language.translate('loyalty_raffle_relative_badge')),
              selected: r.staffRelative,
              onSelected: busy ? null : (v) => _mark(r, relative: v),
            ),
          ],
        ),
        const Divider(),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;
    final view = _view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          language.translate('loyalty_raffle_staff_hint'),
          style: text.captionSans.copyWith(color: context.colors.textSecondary),
        ),
        TextField(
          controller: widget.search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            prefixIcon: const Icon(TablerIcons.search),
            labelText: language.translate('loyalty_raffle_staff_search'),
          ),
        ),
        for (final r in _found) _row(r),
        if (_error != null) CareError(error: _error!, onRetry: _load),
        if (view == null && _error == null)
          const CareLoading(rows: 2)
        else if (view != null) ...[
          if (view.missingPhones > 0)
            CareNote(
              tone: CareTone.warn,
              child: Text(
                language.translate(
                  'loyalty_raffle_staff_missing',
                  params: {'n': view.missingPhones},
                ),
              ),
            ),
          if (view.candidates.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              language.translate('loyalty_raffle_staff_candidates'),
              style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            for (final r in view.candidates) _row(r),
          ],
          const SizedBox(height: 8),
          Text(
            language.translate('loyalty_raffle_staff_marked'),
            style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          if (view.marked.isEmpty)
            Text(language.translate('loyalty_raffle_staff_none'))
          else
            for (final r in view.marked) _row(r),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------- карточка клиента и телефон

class MemberCardSummarySection extends StatefulWidget {
  const MemberCardSummarySection({super.key, required this.memberId});

  final int memberId;

  @override
  State<MemberCardSummarySection> createState() =>
      _MemberCardSummarySectionState();
}

class _MemberCardSummarySectionState extends State<MemberCardSummarySection> {
  MemberCardSummary? _card;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final card = await context.read<LoyaltyCareRepository>().memberCard(
        widget.memberId,
      );
      if (mounted) setState(() => _card = card);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final card = _card;
    if (_error != null) return CareError(error: _error!, onRetry: _load);
    if (card == null) return const CareLoading(rows: 2);
    Widget line(String key, String value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Text('${language.translate(key)}: $value'),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (card.segment != null) line('loyalty_segment', card.segment!),
        line('loyalty_card_sum', careMoney(context, card.sum)),
        line('loyalty_card_bills', '${card.bills}'),
        if (card.avg != null)
          line('loyalty_card_avg', careMoney(context, card.avg!)),
        line(
          'loyalty_card_last',
          card.lastPurchase == null
              ? '—'
              : '${careDate(card.lastPurchase!.date)} · ${careMoney(context, card.lastPurchase!.amount)}',
        ),
        if (card.favGroups != null)
          line(
            'loyalty_card_fav',
            card.favGroups!.isEmpty ? '—' : card.favGroups!.join(', '),
          ),
      ],
    );
  }
}

/// «Показать» / «Позвонить»: полный номер, каждое нажатие — в журнал.
class RevealPhoneButtons extends StatefulWidget {
  const RevealPhoneButtons({super.key, required this.memberId});

  final int memberId;

  @override
  State<RevealPhoneButtons> createState() => _RevealPhoneButtonsState();
}

class _RevealPhoneButtonsState extends State<RevealPhoneButtons> {
  String? _phone;
  var _busy = false;

  Future<void> _reveal(String purpose) async {
    final repo = context.read<LoyaltyCareRepository>();
    final language = context.read<LanguageCubit>();
    setState(() => _busy = true);
    try {
      final phone = await repo.revealPhone(widget.memberId, purpose: purpose);
      if (!mounted) return;
      setState(() {
        _phone = phone;
        _busy = false;
      });
      if (purpose == 'call') {
        await launchUrl(Uri(scheme: 'tel', path: phone));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      careSnack(context, language.resolveMessage(error.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    return Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (_phone != null)
          InkWell(
            onTap: () {
              Clipboard.setData(ClipboardData(text: _phone!));
              careSnack(context, language.translate('loyalty_phone_copied'));
            },
            child: Text(
              _phone!,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          )
        else
          TextButton.icon(
            onPressed: _busy ? null : () => _reveal('show'),
            icon: const Icon(TablerIcons.eye, size: 18),
            label: Text(language.translate('loyalty_phone_show')),
          ),
        TextButton.icon(
          onPressed: _busy ? null : () => _reveal('call'),
          icon: const Icon(TablerIcons.phone, size: 18),
          label: Text(language.translate('loyalty_phone_call')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- прогноз рассылки

class LoyaltyForecastSection extends StatefulWidget {
  const LoyaltyForecastSection({super.key});

  @override
  State<LoyaltyForecastSection> createState() => _LoyaltyForecastSectionState();
}

class _LoyaltyForecastSectionState extends State<LoyaltyForecastSection> {
  LoyaltyForecast? _f;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final f = await context.read<LoyaltyCareRepository>().messagesForecast();
      if (mounted) setState(() => _f = f);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;
    final f = _f;
    if (_error != null) return CareError(error: _error!, onRetry: _load);
    if (f == null) return const CareLoading();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CareNote(
          child: Text(
            language.translate(
              'loyalty_forecast_head',
              params: {
                'date': careDate(f.date),
                'time': f.time,
                'n': f.total,
                'subs': f.subscribed,
              },
            ),
          ),
        ),
        if (f.counts.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final e in f.counts.entries)
                CarePill(
                  '${loyaltyMessageKindLabel(language, e.key)}: ${e.value}',
                  tone: CareTone.muted,
                ),
            ],
          ),
        if (f.items.isEmpty)
          CareEmpty(title: language.translate('loyalty_forecast_empty'))
        else
          for (final item in f.items)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${item.memberName} · ${loyaltyMessageKindLabel(language, item.kind)}',
              ),
              subtitle: Text(
                item.text,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: text.smallSans,
              ),
              trailing: item.telegram
                  ? const Icon(TablerIcons.brand_telegram, size: 18)
                  : null,
            ),
      ],
    );
  }
}

// ---------------------------------------------------------------- diff версий настроек

Future<void> showConfigDiffSheet(
  BuildContext context, {
  required int versionId,
  int? against,
}) {
  final repo = context.read<LoyaltyCareRepository>();
  final language = context.read<LanguageCubit>();
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate(
      'loyalty_config_diff_title',
      params: {'id': versionId},
    ),
    builder: (ctx, _) =>
        _DiffBody(repo: repo, versionId: versionId, against: against),
  );
}

class _DiffBody extends StatefulWidget {
  const _DiffBody({required this.repo, required this.versionId, this.against});

  final LoyaltyCareRepository repo;
  final int versionId;
  final int? against;

  @override
  State<_DiffBody> createState() => _DiffBodyState();
}

class _DiffBodyState extends State<_DiffBody> {
  List<LoyaltyConfigChange>? _changes;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final changes = await widget.repo.configDiff(
        widget.versionId,
        against: widget.against,
      );
      if (mounted) setState(() => _changes = changes);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final changes = _changes;
    if (_error != null) return CareError(error: _error!, onRetry: _load);
    if (changes == null) return const CareLoading(rows: 2);
    if (changes.isEmpty) {
      return CareEmpty(title: language.translate('loyalty_config_diff_empty'));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final c in changes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(c.path, style: text.smallMono),
                Text(
                  '− ${LoyaltyConfigChange.show(c.oldValue)}',
                  style: text.captionSans.copyWith(color: colors.accentRed),
                ),
                Text(
                  '+ ${LoyaltyConfigChange.show(c.newValue)}',
                  style: text.captionSans.copyWith(color: colors.accentGreen),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
