import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_care_sections.dart';
import 'loyalty_format.dart';

class LoyaltyRafflesTab extends StatefulWidget {
  const LoyaltyRafflesTab({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<LoyaltyRafflesTab> createState() => _LoyaltyRafflesTabState();
}

class _LoyaltyRafflesTabState extends State<LoyaltyRafflesTab> {
  var _loading = true;
  String? _error;
  List<RaffleRow> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    try {
      final rows = await context.read<LoyaltyRepository>().raffles();
      if (!mounted) return;
      setState(() {
        _items = rows;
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

  Future<void> _openForm({RaffleRow? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RaffleFormSheet(existing: existing),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _openDetail(RaffleRow row) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RaffleDetailSheet(id: row.id, canEdit: widget.canEdit),
    );
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (widget.canEdit) ...[
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _openForm(),
                  icon: const Icon(TablerIcons.trophy, size: 18),
                  label: Text(language.translate('loyalty_raffle_new')),
                ),
                OutlinedButton.icon(
                  onPressed: () => showRaffleStaffSheet(context),
                  icon: const Icon(TablerIcons.users, size: 18),
                  label: Text(language.translate('loyalty_raffle_staff')),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            )
          else if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(language.translate('loyalty_raffle_empty')),
            )
          else
            for (final item in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.title),
                subtitle: Text(
                  '${item.startsOn} — ${item.endsOn} · '
                  '${language.translate('loyalty_raffle_step_short', params: {'n': formatLocalizedNumber(context, item.stepAmount)})} · '
                  '${language.translate('loyalty_raffle_codes_count', params: {'n': item.codes})} · '
                  '${language.translate('loyalty_raffle_members_count', params: {'n': item.members})}',
                ),
                trailing: Text(
                  loyaltyRaffleStateLabel(language, item.state),
                  style: text.captionSans.copyWith(
                    color: switch (item.state) {
                      'active' => colors.accentGreen,
                      'ended' => colors.accentAmber,
                      'drawn' => colors.brand,
                      _ => colors.textSecondary,
                    },
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onTap: () => _openDetail(item),
              ),
        ],
      ),
    );
  }
}

class _RaffleFormSheet extends StatefulWidget {
  const _RaffleFormSheet({this.existing});

  final RaffleRow? existing;

  @override
  State<_RaffleFormSheet> createState() => _RaffleFormSheetState();
}

class _RaffleFormSheetState extends State<_RaffleFormSheet> {
  final _title = TextEditingController();
  final _prizes = TextEditingController();
  final _starts = TextEditingController();
  final _ends = TextEditingController();
  final _step = TextEditingController();
  final _winners = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final today = DateTime.now();
    final endDefault = today.add(const Duration(days: 30));
    _title.text = e?.title ?? '';
    _prizes.text = e?.prizes ?? '';
    _starts.text = e?.startsOn ?? today.toIso8601String().substring(0, 10);
    _ends.text = e?.endsOn ?? endDefault.toIso8601String().substring(0, 10);
    _step.text = e != null ? e.stepAmount.toStringAsFixed(0) : '500';
    _winners.text = '${e?.winnersCount ?? 3}';
  }

  @override
  void dispose() {
    _title.dispose();
    _prizes.dispose();
    _starts.dispose();
    _ends.dispose();
    _step.dispose();
    _winners.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final winners = int.tryParse(_winners.text.trim()) ?? 0;
    if (_title.text.trim().isEmpty || winners <= 0) {
      setState(
        () => _error = context.read<LanguageCubit>().translate(
          'error_validation',
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = context.read<LoyaltyRepository>();
      final existing = widget.existing;
      if (existing == null) {
        await repo.createRaffle(
          RaffleInput(
            title: _title.text,
            prizes: _prizes.text,
            startsOn: _starts.text,
            endsOn: _ends.text,
            stepAmount: _step.text,
            winnersCount: winners,
          ),
        );
      } else {
        await repo.updateRaffle(existing.id, {
          'title': _title.text.trim(),
          'prizes': _prizes.text.trim(),
          'ends_on': _ends.text.trim(),
          'winners_count': winners,
          if (!existing.hasCodes) ...{
            'starts_on': _starts.text.trim(),
            'step_amount': _step.text.trim().replaceAll(',', '.'),
          },
        });
      }
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final locked = widget.existing?.hasCodes == true;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            language.translate(
              widget.existing == null
                  ? 'loyalty_raffle_new'
                  : 'loyalty_raffle_edit',
            ),
            style: context.textStyles.h2Sans,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_program_title'),
            ),
          ),
          TextField(
            controller: _prizes,
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_raffle_prizes'),
            ),
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _starts,
                  enabled: !locked,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_raffle_starts'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _ends,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_raffle_ends'),
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _step,
                  enabled: !locked,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_raffle_step'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _winners,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_raffle_winners'),
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            ),
          ],
          const SizedBox(height: 12),
          ElevatedButton(
            onPressed: _busy ? null : _save,
            child: Text(language.translate('common_save')),
          ),
        ],
      ),
    );
  }
}

class _RaffleDetailSheet extends StatefulWidget {
  const _RaffleDetailSheet({required this.id, required this.canEdit});

  final int id;
  final bool canEdit;

  @override
  State<_RaffleDetailSheet> createState() => _RaffleDetailSheetState();
}

class _RaffleDetailSheetState extends State<_RaffleDetailSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  var _loading = true;
  var _loadingMore = false;
  var _codesSeq = 0;
  var _busy = false;
  var _changed = false;
  String? _error;
  RaffleDetail? _detail;
  String _codeState = '';
  List<RaffleCodeRow> _codes = const [];
  var _moreCodes = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final seq = ++_codesSeq;
    try {
      final repo = context.read<LoyaltyRepository>();
      final results = await Future.wait<Object>([
        repo.raffle(widget.id),
        repo.raffleCodes(
          widget.id,
          q: _search.text,
          state: _codeState.isEmpty ? null : _codeState,
        ),
      ]);
      if (!mounted || seq != _codesSeq) return;
      final detail = results[0] as RaffleDetail;
      final codes = results[1] as RaffleCodesPage;
      setState(() {
        _detail = detail;
        _codes = codes.items;
        _moreCodes = codes.more;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || seq != _codesSeq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadCodes({bool append = false}) async {
    if (append && _loadingMore) return;
    final seq = append ? _codesSeq : ++_codesSeq;
    if (append) setState(() => _loadingMore = true);
    try {
      final beforeId = append && _codes.isNotEmpty ? _codes.last.id : null;
      final page = await context.read<LoyaltyRepository>().raffleCodes(
        widget.id,
        q: _search.text,
        state: _codeState.isEmpty ? null : _codeState,
        beforeId: beforeId,
      );
      if (!mounted || seq != _codesSeq) return;
      setState(() {
        _codes = append ? [..._codes, ...page.items] : page.items;
        _moreCodes = page.more;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _codesSeq) return;
      setState(() {
        _error = error.toString();
        _loadingMore = false;
      });
    }
  }

  Future<void> _draw() async {
    final language = context.read<LanguageCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_raffle_draw')),
        content: Text(language.translate('loyalty_raffle_draw_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(language.translate('loyalty_raffle_draw')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final drawn = await context.read<LoyaltyRepository>().drawRaffle(
        widget.id,
      );
      _changed = true;
      if (!mounted) return;
      setState(() {
        _detail = drawn;
        _busy = false;
      });
      await _loadCodes();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _delete() async {
    final language = context.read<LanguageCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('common_delete')),
        content: Text(language.translate('loyalty_raffle_delete_confirm')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: Text(language.translate('common_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(language.translate('common_delete')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<LoyaltyRepository>().deleteRaffle(widget.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final detail = _detail;
    final raffle = detail?.raffle;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: _loading
          ? const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            )
          : raffle == null
          ? Text(language.resolveMessage(_error ?? ''))
          : ListView(
              shrinkWrap: true,
              children: [
                Text(raffle.title, style: text.h2Sans),
                Text(
                  '${loyaltyRaffleStateLabel(language, raffle.state)} · ${raffle.startsOn} — ${raffle.endsOn}',
                  style: text.captionSans.copyWith(color: colors.textSecondary),
                ),
                if (raffle.prizes.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(raffle.prizes),
                ],
                const SizedBox(height: 6),
                Text(
                  '${language.translate('loyalty_raffle_step')}: ${formatLocalizedNumber(context, raffle.stepAmount)} · '
                  '${language.translate('loyalty_raffle_winners')}: ${raffle.winnersCount} · '
                  '${language.translate('loyalty_raffle_codes_count', params: {'n': raffle.codes})}',
                  style: text.captionSans,
                ),
                if (widget.canEdit) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (raffle.state != 'drawn')
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final saved =
                                      await showModalBottomSheet<bool>(
                                        context: context,
                                        isScrollControlled: true,
                                        useSafeArea: true,
                                        builder: (_) =>
                                            _RaffleFormSheet(existing: raffle),
                                      );
                                  if (saved == true && mounted) {
                                    _changed = true;
                                    await _load();
                                  }
                                },
                          child: Text(
                            language.translate('loyalty_raffle_edit'),
                          ),
                        ),
                      if (raffle.state == 'ended' && raffle.codes > 0)
                        ElevatedButton(
                          onPressed: _busy ? null : _draw,
                          child: Text(
                            language.translate('loyalty_raffle_draw'),
                          ),
                        ),
                      if (raffle.state != 'upcoming')
                        OutlinedButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final applied = await showRaffleBackfillSheet(
                                    context,
                                    raffle.id,
                                  );
                                  if (applied && mounted) {
                                    _changed = true;
                                    await _load();
                                  }
                                },
                          child: Text(
                            language.translate('loyalty_raffle_backfill'),
                          ),
                        ),
                      if (!raffle.hasCodes)
                        TextButton(
                          onPressed: _busy ? null : _delete,
                          child: Text(
                            language.translate('common_delete'),
                            style: TextStyle(color: colors.accentRed),
                          ),
                        ),
                    ],
                  ),
                ],
                if (detail!.winners.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    language.translate('loyalty_raffle_winners_list'),
                    style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
                  ),
                  for (final w in detail.winners)
                    RaffleWinnerCard(
                      key: ValueKey('winner-${w.id ?? w.place}'),
                      raffleId: raffle.id,
                      winner: w,
                      canEdit: widget.canEdit,
                      onChanged: (next) => setState(() {
                        _detail = next;
                        _changed = true;
                      }),
                    ),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    language.resolveMessage(_error!),
                    style: TextStyle(color: colors.accentRed),
                  ),
                ],
                const Divider(height: 24),
                if (raffle.hasCodes)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () =>
                          showRaffleIssuesSheet(context, raffle.id),
                      icon: const Icon(TablerIcons.receipt, size: 18),
                      label: Text(language.translate('loyalty_raffle_issues')),
                    ),
                  ),
                Text(
                  language.translate('loyalty_raffle_codes_title'),
                  style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_members_search'),
                  ),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 350),
                      _loadCodes,
                    );
                  },
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    for (final s in const ['', 'active', 'won', 'cancelled'])
                      ChoiceChip(
                        label: Text(
                          s.isEmpty
                              ? language.translate('cash_receipt_all')
                              : loyaltyRaffleCodeStateLabel(language, s),
                        ),
                        selected: _codeState == s,
                        onSelected: (_) {
                          setState(() => _codeState = s);
                          _loadCodes();
                        },
                      ),
                  ],
                ),
                for (final row in _codes)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${row.code} · ${row.name}'),
                    subtitle: Text(
                      [
                        row.phone,
                        loyaltyRaffleCodeStateLabel(language, row.state),
                        if (row.place != null) '#${row.place}',
                        if (row.billExtId != null) row.billExtId!,
                      ].join(' · '),
                    ),
                  ),
                if (_moreCodes)
                  TextButton(
                    onPressed: () => _loadCodes(append: true),
                    child: Text(language.translate('loyalty_more')),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context, _changed),
                  child: Text(language.translate('common_cancel')),
                ),
              ],
            ),
    );
  }
}
