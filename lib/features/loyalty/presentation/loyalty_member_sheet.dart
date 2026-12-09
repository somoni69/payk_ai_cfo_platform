import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_care_sections.dart';
import 'loyalty_format.dart';
import 'loyalty_gifts.dart';
import 'loyalty_size_offers.dart';
import 'loyalty_store_chats.dart';

class LoyaltyMemberSheet extends StatefulWidget {
  const LoyaltyMemberSheet({
    super.key,
    required this.id,
    required this.canManage,
    required this.canEdit,
    required this.canEditSizes,
    required this.canPurchases,
  });

  final int id;
  final bool canManage;
  final bool canEdit;
  final bool canEditSizes;
  final bool canPurchases;

  @override
  State<LoyaltyMemberSheet> createState() => _LoyaltyMemberSheetState();
}

class _LoyaltyMemberSheetState extends State<LoyaltyMemberSheet> {
  var _loading = true;
  var _busy = false;
  var _loadingMorePurchases = false;
  var _purchasesSeq = 0;
  var _abcSeq = 0;
  String? _error;
  String? _segmentError;
  String? _purchasesError;
  String? _abcError;
  LoyaltyMemberCard? _card;
  LoyaltySegmentCard? _segment;
  MemberPurchasesPage? _purchases;
  MemberAbc? _abc;
  var _tab = 'profile';
  String? _purchasesFmt;
  var _abcWindow = 90;
  var _abcBy = 'product';
  final _abcMetric = 'amount';
  var _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final card = await context.read<LoyaltyRepository>().member(widget.id);
      if (!mounted) return;
      setState(() {
        _card = card;
        _loading = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadSegment() async {
    if (_segment != null) return;
    setState(() => _segmentError = null);
    try {
      final seg = await context.read<LoyaltyRepository>().memberSegment(
        widget.id,
      );
      if (mounted) setState(() => _segment = seg);
    } catch (error) {
      if (mounted) setState(() => _segmentError = error.toString());
    }
  }

  Future<void> _loadPurchases({bool more = false}) async {
    if (more && _loadingMorePurchases) return;
    final seq = more ? _purchasesSeq : ++_purchasesSeq;
    setState(() {
      if (more) {
        _loadingMorePurchases = true;
      } else {
        _purchasesError = null;
      }
    });
    try {
      final page = await context.read<LoyaltyRepository>().memberPurchases(
        widget.id,
        fmt: _purchasesFmt,
        beforeId: more ? _purchases?.nextBeforeId : null,
      );
      if (!mounted || seq != _purchasesSeq) return;
      setState(() {
        _purchases = more && _purchases != null
            ? MemberPurchasesPage(
                items: [..._purchases!.items, ...page.items],
                nextBeforeId: page.nextBeforeId,
              )
            : page;
        _loadingMorePurchases = false;
      });
    } catch (error) {
      if (!mounted || seq != _purchasesSeq) return;
      setState(() {
        _purchasesError = error.toString();
        _loadingMorePurchases = false;
      });
    }
  }

  Future<void> _loadAbc() async {
    final seq = ++_abcSeq;
    setState(() => _abcError = null);
    try {
      final abc = await context.read<LoyaltyRepository>().memberAbc(
        widget.id,
        window: _abcWindow,
        by: _abcBy,
        metric: _abcMetric,
      );
      if (mounted && seq == _abcSeq) setState(() => _abc = abc);
    } catch (error) {
      if (mounted && seq == _abcSeq) {
        setState(() => _abcError = error.toString());
      }
    }
  }

  void _selectTab(String tab) {
    setState(() {
      _tab = tab;
      _error = null;
    });
    if (tab == 'segment') _loadSegment();
    if (tab == 'purchases' && _purchases == null) _loadPurchases();
    if (tab == 'abc' && _abc == null) _loadAbc();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final card = _card;
    final member = card?.member;

    String money(double v) => formatLocalizedNumber(
      context,
      v,
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    );

    final tabs = <(String, String)>[
      ('profile', language.translate('loyalty_m360_profile')),
      ('card', language.translate('loyalty_m360_card')),
      ('ledger', language.translate('loyalty_m360_ledger')),
      ('segment', language.translate('loyalty_segment')),
      if (widget.canPurchases) ...[
        ('purchases', language.translate('loyalty_m360_purchases')),
        ('abc', 'ABC'),
      ],
    ];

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
          : member == null
          ? Text(language.resolveMessage(_error ?? ''))
          : ListView(
              shrinkWrap: true,
              children: [
                Text(member.name, style: text.h2Sans),
                Text(
                  '${member.phone} · ${loyaltyStatusLabel(language, member.status)} · ${language.translate('loyalty_balance')} ${money(member.balance)}',
                ),
                if (widget.canManage) RevealPhoneButtons(memberId: member.id),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final t in tabs)
                      ChoiceChip(
                        label: Text(t.$2),
                        selected: _tab == t.$1,
                        onSelected: (_) => _selectTab(t.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_error != null)
                  Text(
                    language.resolveMessage(_error!),
                    style: TextStyle(color: colors.accentRed),
                  ),
                if (_tab == 'card')
                  MemberCardSummarySection(memberId: member.id),
                if (_tab == 'profile') ...[
                  if (card!.onHold > 0)
                    Text(
                      '${language.translate('loyalty_on_hold')}: ${money(card.onHold)}',
                    ),
                  if (member.debt > 0)
                    Text(
                      '${language.translate('loyalty_debt')}: ${money(member.debt)}',
                      style: TextStyle(color: colors.accentRed),
                    ),
                  Text(
                    '${language.translate('loyalty_spend_month')}: ${money(member.spendMonth)} '
                    '(${loyaltyFormatLabel(language, 'SM')} ${money(member.spendSm)} · '
                    '${loyaltyFormatLabel(language, 'CL')} ${money(member.spendCl)} · '
                    '${loyaltyFormatLabel(language, 'RS')} ${money(member.spendRs)})',
                  ),
                  if (card.rates.isNotEmpty)
                    for (final fmt in kLoyaltyFormats)
                      if (card.rates.containsKey(fmt))
                        Text(
                          '${loyaltyFormatLabel(language, fmt)}: '
                          '${language.translate('loyalty_pos_earn')} ${(card.rates[fmt]!.earn * 100).toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}% · '
                          '${language.translate('loyalty_pos_burn')} ${(card.rates[fmt]!.burnCap * 100).toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '')}%',
                          style: text.captionSans.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                  Text(
                    '${language.translate('loyalty_member_google')}: '
                    '${card.google ? (card.googleEmail ?? language.translate('loyalty_member_google_on')) : language.translate('loyalty_member_google_off')}',
                  ),
                  if (member.birthDate != null)
                    Text(
                      '${language.translate('loyalty_birthday')}: ${member.birthDate}',
                    ),
                  if (member.country != null)
                    Text(
                      '${language.translate('loyalty_country')}: ${member.country}',
                    ),
                  if (card.welcome != null)
                    Text(
                      '${language.translate('loyalty_welcome_gift')}: +${money(card.welcome!.amount)} (${card.welcome!.source})',
                    ),
                  if (card.referrer != null)
                    Text(
                      '${language.translate('loyalty_referrer')}: ${card.referrer!.name} (${loyaltyReferrerSourceLabel(language, card.referrer!.source)})',
                    ),
                  if (card.invitees.isNotEmpty)
                    Text(
                      '${language.translate('loyalty_invitees')}: ${card.invitees.length} · ${money(card.referralTotal)}',
                    ),
                  if (card.coupons.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      language.translate('loyalty_pos_coupon'),
                      style: text.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    for (final c in card.coupons.take(4))
                      Text(
                        '${c.year}: ${money(c.amount)} · ${c.status} (${c.validFrom}..${c.validTo})',
                        style: text.captionSans,
                      ),
                  ],
                  const SizedBox(height: 8),
                  MemberSizesSection(
                    member: member,
                    canEdit: widget.canEditSizes,
                    onSaved: (updated) {
                      _changed = true;
                      _load();
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (widget.canEdit)
                        OutlinedButton(
                          onPressed: () => _editMember(member),
                          child: Text(
                            language.translate('loyalty_member_edit'),
                          ),
                        ),
                      if (widget.canManage)
                        OutlinedButton(
                          onPressed: _adjust,
                          child: Text(language.translate('loyalty_adjust')),
                        ),
                      if (widget.canManage)
                        OutlinedButton(
                          onPressed: () => openStoreChatForMember(
                            context,
                            memberId: member.id,
                            canAct: widget.canManage,
                          ),
                          child: Text(language.translate('loyalty_chat_write')),
                        ),
                      if (widget.canManage)
                        OutlinedButton(
                          onPressed: () async {
                            final sent = await showPersonalGiftSheet(
                              context,
                              member: member,
                            );
                            if (sent) _changed = true;
                          },
                          child: Text(language.translate('loyalty_pgift_open')),
                        ),
                      if (widget.canEdit)
                        OutlinedButton(
                          onPressed: _sendTest,
                          child: Text(language.translate('loyalty_test_msg')),
                        ),
                      if (widget.canManage &&
                          member.wholesaleFlag == 'pending') ...[
                        OutlinedButton(
                          onPressed: () => _wholesale('confirm'),
                          child: Text(
                            language.translate('loyalty_wholesale_confirm'),
                          ),
                        ),
                        OutlinedButton(
                          onPressed: () => _wholesale('dismiss'),
                          child: Text(
                            language.translate('loyalty_wholesale_dismiss'),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final bill in card.bills.take(6))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(bill.extId),
                      subtitle: Text(
                        '${loyaltyModeLabel(language, bill.mode)} · ${bill.ts}',
                      ),
                      trailing: Text(money(bill.amount), style: text.bodyMono),
                    ),
                ] else if (_tab == 'ledger') ...[
                  for (final e in card!.ledger.take(30))
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${e.type}${e.billExtId != null ? ' · ${e.billExtId}' : ''}',
                      ),
                      subtitle: Text(
                        [e.createdAt, if (e.note != null) e.note!].join(' · '),
                      ),
                      trailing: Text(
                        '${e.amount >= 0 ? '+' : ''}${money(e.amount)}',
                        style: text.bodyMono.copyWith(
                          color: e.amount >= 0
                              ? colors.accentGreen
                              : colors.accentRed,
                        ),
                      ),
                    ),
                ] else if (_tab == 'segment') ...[
                  if (_segmentError != null && _segment == null)
                    Column(
                      children: [
                        Text(
                          language.resolveMessage(_segmentError!),
                          style: TextStyle(color: colors.accentRed),
                        ),
                        TextButton(
                          onPressed: _loadSegment,
                          child: Text(language.translate('common_retry')),
                        ),
                      ],
                    )
                  else if (_segment == null)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    for (final entry in _segment!.windows.entries)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          '${language.translate('loyalty_days', params: {'n': entry.key})}: ${entry.value.segment}',
                        ),
                        subtitle: Text(
                          '${money(entry.value.amount)} · ${entry.value.visitDays}',
                        ),
                      ),
                    if (_segment!.isRegular)
                      Text(
                        language.translate('loyalty_regular'),
                        style: TextStyle(
                          color: colors.accentGreen,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    for (final m in _segment!.months)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(m.month),
                        trailing: Text('${money(m.amount)} · ${m.visits}'),
                      ),
                  ],
                ] else if (_tab == 'purchases') ...[
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final fmt in <String?>[null, ...kLoyaltyFormats])
                        ChoiceChip(
                          label: Text(
                            fmt == null
                                ? language.translate('cash_receipt_all')
                                : loyaltyFormatLabel(language, fmt),
                          ),
                          selected: _purchasesFmt == fmt,
                          onSelected: (_) {
                            if (_purchasesFmt == fmt) return;
                            setState(() {
                              _purchasesFmt = fmt;
                              _purchases = null;
                            });
                            _loadPurchases();
                          },
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_purchasesError != null && _purchases == null)
                    Column(
                      children: [
                        Text(
                          language.resolveMessage(_purchasesError!),
                          style: TextStyle(color: colors.accentRed),
                        ),
                        TextButton(
                          onPressed: _loadPurchases,
                          child: Text(language.translate('common_retry')),
                        ),
                      ],
                    )
                  else if (_purchases == null)
                    const Center(child: CircularProgressIndicator())
                  else if (_purchases!.items.isEmpty)
                    Text(language.translate('loyalty_m360_purchases_empty'))
                  else ...[
                    for (final p in _purchases!.items)
                      ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        title: Text('№${p.number} · ${money(p.amount)}'),
                        subtitle: Text(
                          '${p.ts}${p.format.isNotEmpty ? ' · ${loyaltyFormatLabel(language, p.format)}' : ''} · ${loyaltyModeLabel(language, p.mode)} · +${money(p.earn)}${p.burn > 0 ? ' −${money(p.burn)}' : ''}',
                        ),
                        children: [
                          for (final line in p.lines)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(line.name),
                              subtitle: Text(
                                '${formatLocalizedNumber(context, line.qty, maximumFractionDigits: 3)} × ${money(line.price)}',
                              ),
                              trailing: Text(money(line.amount)),
                            ),
                          for (final ret in p.returns)
                            ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                '${language.translate('loyalty_pos_return')} · ${money(ret.amount)}',
                                style: TextStyle(color: colors.accentRed),
                              ),
                              subtitle: Text(ret.ts),
                            ),
                        ],
                      ),
                    if (_purchases!.nextBeforeId != null)
                      TextButton(
                        onPressed: _loadingMorePurchases
                            ? null
                            : () => _loadPurchases(more: true),
                        child: Text(language.translate('loyalty_more')),
                      ),
                  ],
                ] else if (_tab == 'abc') ...[
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final w in const [30, 90, 365])
                        ChoiceChip(
                          label: Text(
                            language.translate(
                              'loyalty_days',
                              params: {'n': w},
                            ),
                          ),
                          selected: _abcWindow == w,
                          onSelected: (_) {
                            setState(() {
                              _abcWindow = w;
                              _abc = null;
                            });
                            _loadAbc();
                          },
                        ),
                      ChoiceChip(
                        label: Text(language.translate('loyalty_abc_by_prod')),
                        selected: _abcBy == 'product',
                        onSelected: (_) {
                          setState(() {
                            _abcBy = 'product';
                            _abc = null;
                          });
                          _loadAbc();
                        },
                      ),
                      ChoiceChip(
                        label: Text(language.translate('loyalty_abc_by_group')),
                        selected: _abcBy == 'group',
                        onSelected: (_) {
                          setState(() {
                            _abcBy = 'group';
                            _abc = null;
                          });
                          _loadAbc();
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_abcError != null && _abc == null)
                    Column(
                      children: [
                        Text(
                          language.resolveMessage(_abcError!),
                          style: TextStyle(color: colors.accentRed),
                        ),
                        TextButton(
                          onPressed: _loadAbc,
                          child: Text(language.translate('common_retry')),
                        ),
                      ],
                    )
                  else if (_abc == null)
                    const Center(child: CircularProgressIndicator())
                  else ...[
                    if (_abc!.favourites.isNotEmpty)
                      Text(
                        '${language.translate('loyalty_abc_favs')}: ${_abc!.favourites.join(', ')}',
                        style: text.captionSans.copyWith(color: colors.brand),
                      ),
                    for (final row in _abc!.rows.take(40))
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          radius: 14,
                          child: Text(row.abcClass),
                        ),
                        title: Text(row.name),
                        subtitle: Text(
                          '${(row.share * 100).toStringAsFixed(1)}% · ${row.visits}',
                        ),
                        trailing: Text(money(row.amount), style: text.bodyMono),
                      ),
                  ],
                ],
                TextButton(
                  onPressed: () => Navigator.pop(context, _changed),
                  child: Text(language.translate('common_cancel')),
                ),
              ],
            ),
    );
  }

  Future<void> _editMember(LoyaltyMember member) async {
    final language = context.read<LanguageCubit>();
    final birth = TextEditingController(text: member.birthDate ?? '');
    final reason = TextEditingController();
    final country = TextEditingController(text: member.country ?? '');
    var isStaff = member.isStaff;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => StatefulBuilder(
        builder: (dlg, setDialog) => AlertDialog(
          title: Text(language.translate('loyalty_member_edit')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: birth,
                decoration: InputDecoration(
                  labelText:
                      '${language.translate('loyalty_birthday')} (YYYY-MM-DD)',
                ),
              ),
              TextField(
                controller: reason,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_reason'),
                ),
              ),
              TextField(
                controller: country,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_country'),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(language.translate('loyalty_is_staff')),
                value: isStaff,
                onChanged: (v) => setDialog(() => isStaff = v),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlg, false),
              child: Text(language.translate('common_cancel')),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(dlg, true),
              child: Text(language.translate('common_save')),
            ),
          ],
        ),
      ),
    );
    final bText = birth.text.trim();
    final rText = reason.text.trim();
    final cText = country.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      birth.dispose();
      reason.dispose();
      country.dispose();
    });
    if (ok != true || !mounted || _busy) return;
    _busy = true;
    try {
      final birthChanged =
          bText.isNotEmpty && bText != (member.birthDate ?? '');
      await context.read<LoyaltyRepository>().updateMember(
        widget.id,
        birthDate: birthChanged ? bText : null,
        reason: birthChanged ? rText : null,
        country: cText != (member.country ?? '') ? cText : null,
        isStaff: isStaff != member.isStaff ? isStaff : null,
      );
      _changed = true;
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _sendTest() async {
    final language = context.read<LanguageCubit>();
    try {
      await context.read<LoyaltyRepository>().sendTestMessage(widget.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('loyalty_test_msg_sent'))),
      );
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<String?> _askReason(String title) async {
    final language = context.read<LanguageCubit>();
    final reason = TextEditingController();
    final amount = TextEditingController();
    final withAmount = title == language.translate('loyalty_adjust');
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (withAmount)
              TextField(
                controller: amount,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_adjust_amount'),
                ),
              ),
            TextField(
              controller: reason,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_reason'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(language.translate('common_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(language.translate('common_save')),
          ),
        ],
      ),
    );
    final text = reason.text.trim();
    final sum = amount.text.trim().replaceAll(',', '.');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      reason.dispose();
      amount.dispose();
    });
    if (ok != true || text.length < 3) return null;
    return withAmount ? '$sum|$text' : text;
  }

  Future<void> _adjust() async {
    if (_busy) return;
    final language = context.read<LanguageCubit>();
    final packed = await _askReason(language.translate('loyalty_adjust'));
    if (packed == null || !mounted || _busy) return;
    final parts = packed.split('|');
    if (parts.length < 2 || parts[0].isEmpty) return;
    _busy = true;
    try {
      await context.read<LoyaltyRepository>().adjustMember(
        widget.id,
        amount: parts[0],
        reason: parts.sublist(1).join('|'),
      );
      _changed = true;
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _wholesale(String action) async {
    if (_busy) return;
    final language = context.read<LanguageCubit>();
    final reason = await _askReason(
      language.translate(
        action == 'confirm'
            ? 'loyalty_wholesale_confirm'
            : 'loyalty_wholesale_dismiss',
      ),
    );
    if (reason == null || !mounted || _busy) return;
    _busy = true;
    try {
      await context.read<LoyaltyRepository>().setWholesale(
        widget.id,
        action: action,
        reason: reason,
      );
      _changed = true;
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _busy = false;
    }
  }
}
