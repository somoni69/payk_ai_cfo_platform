import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_format.dart';

class LoyaltyClaimsTab extends StatefulWidget {
  const LoyaltyClaimsTab({
    super.key,
    required this.canPurchases,
    this.onOpenCountChanged,
  });

  final bool canPurchases;
  final ValueChanged<int>? onOpenCountChanged;

  @override
  State<LoyaltyClaimsTab> createState() => _LoyaltyClaimsTabState();
}

class _LoyaltyClaimsTabState extends State<LoyaltyClaimsTab> {
  String _status = 'open';
  var _pageNo = 1;
  var _loading = true;
  var _loadingMore = false;
  var _loadSeq = 0;
  String? _error;
  LoyaltyClaimsPage? _page;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = _page == null;
      _error = null;
      _pageNo = 1;
    });
    try {
      final page = await context.read<LoyaltyRepository>().claims(
        status: _status,
        page: 1,
      );
      if (!mounted || seq != _loadSeq) return;
      widget.onOpenCountChanged?.call(page.open);
      setState(() {
        _page = page;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final seq = _loadSeq;
    final nextPage = _pageNo + 1;
    setState(() => _loadingMore = true);
    try {
      final page = await context.read<LoyaltyRepository>().claims(
        status: _status,
        page: nextPage,
      );
      if (!mounted || seq != _loadSeq) return;
      widget.onOpenCountChanged?.call(page.open);
      setState(() {
        _pageNo = nextPage;
        final current = _page?.items ?? const <LoyaltyClaimRow>[];
        _page = LoyaltyClaimsPage(
          items: [...current, ...page.items],
          total: page.total,
          open: page.open,
          overdue: page.overdue,
        );
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loadingMore = false;
      });
    }
  }

  Future<void> _open(LoyaltyClaimRow row) async {
    final answered = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _ClaimDetailSheet(row: row, canPurchases: widget.canPurchases),
    );
    if (answered == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final page = _page;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final s in const ['open', 'answered', 'all'])
                ChoiceChip(
                  label: Text(
                    language.translate(switch (s) {
                      'open' => 'loyalty_claim_status_open',
                      'answered' => 'loyalty_claim_status_answered',
                      _ => 'cash_receipt_all',
                    }),
                  ),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() {
                      _status = s;
                      _pageNo = 1;
                    });
                    _load();
                  },
                ),
            ],
          ),
          if (page != null && page.overdue > 0) ...[
            const SizedBox(height: 8),
            Text(
              language.translate(
                'loyalty_claim_overdue_count',
                params: {'n': page.overdue},
              ),
              style: TextStyle(
                color: colors.accentRed,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          const SizedBox(height: 8),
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
          else if (page == null || page.items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(language.translate('loyalty_claim_empty')),
            )
          else ...[
            for (final item in page.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${item.memberName} · №${item.billNumber}',
                  style: item.overdue
                      ? TextStyle(
                          color: colors.accentRed,
                          fontWeight: FontWeight.w600,
                        )
                      : null,
                ),
                subtitle: Text(
                  [
                    loyaltyClaimKindLabel(language, item.kind),
                    formatLocalizedNumber(
                      context,
                      item.billAmount,
                      minimumFractionDigits: 2,
                      maximumFractionDigits: 2,
                    ),
                    if (item.overdue)
                      language.translate('loyalty_claim_overdue'),
                    if (item.text != null) item.text!,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: Text(
                  item.status == 'answered'
                      ? language.translate(
                          item.decision == 'accepted'
                              ? 'loyalty_claim_accepted'
                              : 'loyalty_claim_rejected',
                        )
                      : language.translate('loyalty_claim_status_open'),
                ),
                onTap: () => _open(item),
              ),
            if (page.total > page.items.length)
              TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(language.translate('loyalty_more')),
              ),
          ],
        ],
      ),
    );
  }
}

class _ClaimDetailSheet extends StatefulWidget {
  const _ClaimDetailSheet({required this.row, required this.canPurchases});

  final LoyaltyClaimRow row;
  final bool canPurchases;

  @override
  State<_ClaimDetailSheet> createState() => _ClaimDetailSheetState();
}

class _ClaimDetailSheetState extends State<_ClaimDetailSheet> {
  final _text = TextEditingController();
  String _decision = 'accepted';
  var _reverse = false;
  var _busy = false;
  String? _error;
  MemberPurchase? _receipt;
  var _loadingReceipt = false;

  @override
  void initState() {
    super.initState();
    if (widget.canPurchases) _loadDetail();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _loadDetail() async {
    setState(() => _loadingReceipt = true);
    try {
      final detail = await context.read<LoyaltyRepository>().claim(
        widget.row.id,
      );
      if (!mounted) return;
      setState(() {
        _receipt = detail.receipt;
        _loadingReceipt = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingReceipt = false);
    }
  }

  Future<void> _submit() async {
    final language = context.read<LanguageCubit>();
    if (_text.text.trim().length < 3) {
      setState(() => _error = language.translate('loyalty_claim_text_min'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final canReverse =
          widget.row.kind == 'not_mine' &&
          _decision == 'accepted' &&
          widget.row.billId != null;
      await context.read<LoyaltyRepository>().answerClaim(
        widget.row.id,
        decision: _decision,
        text: _text.text,
        reverse: canReverse && _reverse,
      );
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
    final row = widget.row;
    final canReverse =
        row.kind == 'not_mine' && _decision == 'accepted' && row.billId != null;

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
            '${loyaltyClaimKindLabel(language, row.kind)} · №${row.billNumber}',
            style: text.h2Sans,
          ),
          Text(
            '${row.memberName}${row.memberPhone != null ? ' · ${row.memberPhone}' : ''}',
          ),
          Text(
            '${formatLocalizedNumber(context, row.billAmount, minimumFractionDigits: 2, maximumFractionDigits: 2)} · ${row.billTs}',
            style: text.captionSans.copyWith(color: colors.textSecondary),
          ),
          if (row.text != null) ...[const SizedBox(height: 8), Text(row.text!)],
          if (_loadingReceipt)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: LinearProgressIndicator(),
            )
          else if (_receipt != null && _receipt!.lines.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              language.translate('loyalty_claim_receipt_lines'),
              style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            for (final line in _receipt!.lines)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(line.name),
                subtitle: Text(
                  '${formatLocalizedNumber(context, line.qty, maximumFractionDigits: 3)} × ${formatLocalizedNumber(context, line.price, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                ),
                trailing: Text(
                  formatLocalizedNumber(
                    context,
                    line.amount,
                    minimumFractionDigits: 2,
                    maximumFractionDigits: 2,
                  ),
                ),
              ),
          ],
          const Divider(height: 20),
          if (row.status == 'answered') ...[
            Text(
              '${language.translate(row.decision == 'accepted' ? 'loyalty_claim_accepted' : 'loyalty_claim_rejected')}${row.answeredBy != null ? ' · ${row.answeredBy}' : ''}',
              style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            if (row.answerText != null) Text(row.answerText!),
            if (row.reversed)
              Text(
                language.translate('loyalty_claim_reversed_badge'),
                style: text.captionSans.copyWith(color: colors.accentAmber),
              ),
          ] else ...[
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: Text(language.translate('loyalty_claim_accepted')),
                  selected: _decision == 'accepted',
                  onSelected: (_) => setState(() => _decision = 'accepted'),
                ),
                ChoiceChip(
                  label: Text(language.translate('loyalty_claim_rejected')),
                  selected: _decision == 'rejected',
                  onSelected: (_) => setState(() {
                    _decision = 'rejected';
                    _reverse = false;
                  }),
                ),
              ],
            ),
            if (canReverse)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _reverse,
                title: Text(language.translate('loyalty_claim_reverse_bill')),
                onChanged: (v) => setState(() => _reverse = v == true),
              ),
            TextField(
              controller: _text,
              minLines: 2,
              maxLines: 4,
              maxLength: 1000,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_claim_answer_field'),
              ),
            ),
            if (_error != null)
              Text(
                language.resolveMessage(_error!),
                style: TextStyle(color: colors.accentRed),
              ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: _busy ? null : _submit,
              child: Text(language.translate('loyalty_claim_send_answer')),
            ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(language.translate('common_cancel')),
          ),
        ],
      ),
    );
  }
}
