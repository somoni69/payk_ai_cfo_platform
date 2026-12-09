part of 'cash_screen.dart';

Widget _buildDocSheetHeader(
  BuildContext context, {
  required String title,
  String? subtitle,
  Widget? badge,
}) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  return Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Center(
        child: Container(
          width: 36,
          height: 4,
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: colors.border,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ),
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: textStyles.h2Sans.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badge != null) ...[const SizedBox(width: 8), badge],
                  ],
                ),
                if (subtitle != null && subtitle.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Icon(
              TablerIcons.x,
              size: LedgerIconSize.lg,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
      const SizedBox(height: 10),
      Divider(height: 1, thickness: 1, color: colors.border),
      const SizedBox(height: 12),
    ],
  );
}

Widget _buildDocListShimmer() {
  return const LedgerShimmer(
    child: Column(
      children: [
        LedgerCardShimmer(),
        SizedBox(height: 8),
        LedgerCardShimmer(),
        SizedBox(height: 8),
        LedgerCardShimmer(),
        SizedBox(height: 8),
        LedgerCardShimmer(),
      ],
    ),
  );
}

Widget _buildStatusPill(
  BuildContext context, {
  required String label,
  required Color color,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      label,
      style: context.textStyles.smallSans.copyWith(
        color: color,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

Color _receiptKindColor(BuildContext context, String kind) {
  final colors = context.colors;
  return switch (kind) {
    'return' => colors.accentRed,
    'exchange' => colors.accentAmber,
    _ => colors.accentGreen,
  };
}

IconData _receiptKindIcon(String kind) => switch (kind) {
  'return' => TablerIcons.receipt_refund,
  'exchange' => TablerIcons.arrows_exchange,
  _ => TablerIcons.receipt_2,
};

class CashReceiptsView extends StatefulWidget {
  const CashReceiptsView({super.key});

  @override
  State<CashReceiptsView> createState() => _CashReceiptsViewState();
}

class _CashReceiptsViewState extends State<CashReceiptsView> {
  var _loading = true;
  String? _error;
  String? _kind;
  List<PosReceipt> _items = const [];
  int? _paykTerminalId;

  @override
  void initState() {
    super.initState();
    _load();
    _loadPaykLink();
  }

  Future<void> _loadPaykLink() async {
    final cashState = context.read<CashBloc>().state;
    if (cashState is! CashLoaded || cashState.registers.isEmpty) return;
    for (final reg in cashState.registers) {
      final regId = int.tryParse(reg.id);
      if (regId == null) continue;
      try {
        final link = await context.read<PosDocumentsRepository>().posLoyalty(
          regId,
        );
        if (link.available && link.terminalId != null) {
          if (mounted) setState(() => _paykTerminalId = link.terminalId);
          return;
        }
      } catch (_) {}
    }
  }

  Future<void> _lookupByPaykQr() async {
    final terminalId = _paykTerminalId;
    if (terminalId == null) return;
    final language = context.read<LanguageCubit>();
    final codeCtrl = TextEditingController();
    PosLookupResult? result;
    String? error;
    var busy = false;

    final openId = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(kLedgerModalTopRadius),
        ),
      ),
      builder: (sheetCtx) => Theme(
        data: LedgerButtons.modalOverlay(sheetCtx),
        child: StatefulBuilder(
          builder: (sheetCtx, setSheet) => Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              16 + MediaQuery.viewInsetsOf(sheetCtx).bottom,
            ),
            child: ListView(
              shrinkWrap: true,
              children: [
                _buildDocSheetHeader(
                  sheetCtx,
                  title: language.translate('cash_receipt_payk_lookup'),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: codeCtrl,
                        decoration: InputDecoration(
                          labelText: language.translate('loyalty_pos_code'),
                          prefixIcon: Icon(
                            TablerIcons.qrcode,
                            size: LedgerIconSize.lg,
                            color: sheetCtx.colors.brand,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final scanned = await LedgerBarcodeScanner.open(
                                sheetCtx,
                              );
                              if (scanned != null) {
                                codeCtrl.text = scanned;
                              }
                            },
                      icon: Icon(
                        TablerIcons.scan,
                        size: LedgerIconSize.lg,
                        color: sheetCtx.colors.brand,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: busy
                      ? null
                      : () async {
                          final raw = codeCtrl.text.trim();
                          if (raw.isEmpty) return;
                          final parsed = parsePaykCode(raw);
                          setSheet(() {
                            busy = true;
                            error = null;
                          });
                          try {
                            final res = await context
                                .read<PosDocumentsRepository>()
                                .lookupPosLoyalty(
                                  terminalId: terminalId,
                                  code: parsed?.code ?? raw,
                                );
                            setSheet(() {
                              result = res;
                              busy = false;
                            });
                          } catch (e) {
                            setSheet(() {
                              error = e.toString();
                              busy = false;
                            });
                          }
                        },
                  child: Text(language.translate('loyalty_pos_identify')),
                ),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    language.resolveMessage(error!),
                    style: sheetCtx.textStyles.captionSans.copyWith(
                      color: sheetCtx.colors.accentRed,
                    ),
                  ),
                ],
                if (result != null) ...[
                  const SizedBox(height: 14),
                  LedgerCard(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              TablerIcons.award,
                              size: LedgerIconSize.md,
                              color: sheetCtx.colors.brand,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${result!.member.name} · ${result!.member.phone}',
                                style: sheetCtx.textStyles.bodySans.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (result!.bills.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              language.translate('cash_receipt_empty'),
                              style: sheetCtx.textStyles.captionSans.copyWith(
                                color: sheetCtx.colors.textSecondary,
                              ),
                            ),
                          )
                        else ...[
                          const SizedBox(height: 8),
                          for (var i = 0; i < result!.bills.length; i++) ...[
                            if (i > 0)
                              Divider(height: 1, color: sheetCtx.colors.border),
                            InkWell(
                              onTap: () => Navigator.pop(
                                sheetCtx,
                                result!.bills[i].posReceiptId,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '№${result!.bills[i].receiptNo ?? result!.bills[i].extId}',
                                            style: sheetCtx.textStyles.bodySans
                                                .copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          Text(
                                            '${result!.bills[i].ts} · ${result!.bills[i].state}',
                                            style: sheetCtx
                                                .textStyles
                                                .captionSans
                                                .copyWith(
                                                  color: sheetCtx
                                                      .colors
                                                      .textSecondary,
                                                ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      formatLocalizedNumber(
                                        sheetCtx,
                                        result!.bills[i].amount,
                                        minimumFractionDigits: 2,
                                        maximumFractionDigits: 2,
                                      ),
                                      style: sheetCtx.textStyles.bodyMono
                                          .copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      TablerIcons.chevron_right,
                                      size: LedgerIconSize.sm,
                                      color: sheetCtx.colors.textTooltip,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    codeCtrl.dispose();
    if (openId != null && mounted) await _open(openId);
  }

  Future<void> _load() async {
    setState(() {
      _loading = _items.isEmpty;
      _error = null;
    });
    try {
      final page = await context.read<PosDocumentsRepository>().receipts(
        kind: _kind,
      );
      if (!mounted) return;
      setState(() {
        _items = page.items;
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

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final suffix = language.translate('cash_currency_suffix');
    final selectedKind = _kind ?? 'all';
    final totalSum = _items.fold<double>(0, (sum, r) => sum + r.amount);

    return RefreshIndicator(
      onRefresh: _load,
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
          LedgerSegmentedControl<String>(
            height: 36,
            selectedValue: selectedKind,
            onValueChanged: (value) {
              HapticFeedback.selectionClick();
              setState(() => _kind = value == 'all' ? null : value);
              _load();
            },
            segments: [
              LedgerSegmentItem(
                value: 'all',
                label: language.translate('cash_receipt_all'),
              ),
              LedgerSegmentItem(
                value: 'sale',
                label: language.translate('cash_receipt_sale'),
              ),
              LedgerSegmentItem(
                value: 'return',
                label: language.translate('cash_receipt_return'),
              ),
              LedgerSegmentItem(
                value: 'exchange',
                label: language.translate('cash_receipt_exchange'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          LedgerCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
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
                        TablerIcons.receipt_2,
                        size: LedgerIconSize.md,
                        color: colors.brand,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            language.translate(
                              'cash_receipt_total_shown',
                              params: {'count': '${_items.length}'},
                            ),
                            style: textStyles.smallSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${formatLocalizedNumber(context, totalSum, minimumFractionDigits: 2, maximumFractionDigits: 2)} $suffix',
                              maxLines: 1,
                              style: textStyles.h1Mono.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (_paykTerminalId != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _lookupByPaykQr,
                      icon: Icon(
                        TablerIcons.qrcode,
                        size: LedgerIconSize.md,
                        color: colors.brand,
                      ),
                      label: Text(
                        language.translate('cash_receipt_payk_lookup'),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            _buildDocListShimmer()
          else if (_error != null)
            LedgerCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    TablerIcons.alert_triangle,
                    size: LedgerIconSize.empty,
                    color: colors.accentRed,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    language.resolveMessage(_error!),
                    style: textStyles.captionSans.copyWith(
                      color: colors.accentRed,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(language.translate('common_retry')),
                  ),
                ],
              ),
            )
          else if (_items.isEmpty)
            LedgerCard(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Icon(
                    TablerIcons.receipt_off,
                    size: LedgerIconSize.empty,
                    color: colors.textTooltip,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    language.translate('cash_receipt_empty'),
                    style: textStyles.bodySans.copyWith(
                      color: colors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            for (final receipt in _items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _buildReceiptCard(context, receipt, language, suffix),
              ),
        ],
      ),
    );
  }

  Widget _buildReceiptCard(
    BuildContext context,
    PosReceipt receipt,
    LanguageCubit language,
    String suffix,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final accent = _receiptKindColor(context, receipt.kind);
    final meta = [
      if (receipt.registerName != null && receipt.registerName!.isNotEmpty)
        receipt.registerName!,
      if (receipt.cashierName != null && receipt.cashierName!.isNotEmpty)
        receipt.cashierName!,
      formatLocalizedDateTime(context, receipt.occurredAt),
    ].join(' · ');

    return LedgerCard(
      onTap: () => _open(receipt.id),
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _receiptKindIcon(receipt.kind),
              size: LedgerIconSize.md,
              color: accent,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        '№${receipt.receiptNo ?? receipt.id}',
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildStatusPill(
                      context,
                      label: language.translate(_kindKey(receipt.kind)),
                      color: accent,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  meta,
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (receipt.paykAmount != null && receipt.paykAmount != 0) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        TablerIcons.award,
                        size: LedgerIconSize.xs,
                        color: colors.brand,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${language.translate('loyalty_pos_payk')}: ${formatLocalizedNumber(context, receipt.paykAmount!, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                        style: textStyles.smallSans.copyWith(
                          color: colors.brand,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${formatLocalizedNumber(context, receipt.amount, minimumFractionDigits: 2, maximumFractionDigits: 2)} $suffix',
                style: textStyles.bodyMono.copyWith(
                  fontWeight: FontWeight.w700,
                  color: receipt.kind == 'return'
                      ? colors.accentRed
                      : colors.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Icon(
                TablerIcons.chevron_right,
                size: LedgerIconSize.sm,
                color: colors.textTooltip,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _open(int id) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(kLedgerModalTopRadius),
        ),
      ),
      builder: (_) => _ReceiptSheet(id: id),
    );
    if (changed == true) {
      if (!mounted) return;
      context.read<CashBloc>().add(const LoadCashData());
      await _load();
    }
  }
}

String _kindKey(String kind) => switch (kind) {
  'return' => 'cash_receipt_return',
  'exchange' => 'cash_receipt_exchange',
  _ => 'cash_receipt_sale',
};

String _reasonKey(String reason) => switch (reason) {
  'defect' => 'cash_writeoff_defect',
  'expired' => 'cash_writeoff_expired',
  'damage' => 'cash_writeoff_damage',
  'shortage' => 'cash_writeoff_shortage',
  'internal' => 'cash_writeoff_internal',
  _ => 'cash_writeoff_other',
};

class _ReceiptSheet extends StatefulWidget {
  const _ReceiptSheet({required this.id});

  final int id;

  @override
  State<_ReceiptSheet> createState() => _ReceiptSheetState();
}

class _ReceiptSheetState extends State<_ReceiptSheet> {
  var _loading = true;
  String? _error;
  PosReceipt? _receipt;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final receipt = await context.read<PosDocumentsRepository>().receipt(
        widget.id,
      );
      if (!mounted) return;
      setState(() {
        _receipt = receipt;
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

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final suffix = language.translate('cash_currency_suffix');
    final receipt = _receipt;

    return Theme(
      data: LedgerButtons.modalOverlay(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: _loading
            ? const SizedBox(
                height: 220,
                child: Center(child: CircularProgressIndicator()),
              )
            : receipt == null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildDocSheetHeader(context, title: '№${widget.id}'),
                  Icon(
                    TablerIcons.alert_triangle,
                    size: LedgerIconSize.empty,
                    color: colors.accentRed,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    language.resolveMessage(_error ?? ''),
                    style: textStyles.bodySans.copyWith(
                      color: colors.accentRed,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  _buildDocSheetHeader(
                    context,
                    title: '№${receipt.receiptNo ?? receipt.id}',
                    subtitle: [
                      if (receipt.registerName != null) receipt.registerName!,
                      if (receipt.cashierName != null) receipt.cashierName!,
                      formatLocalizedDateTime(context, receipt.occurredAt),
                    ].join(' · '),
                    badge: _buildStatusPill(
                      context,
                      label: language.translate(_kindKey(receipt.kind)),
                      color: _receiptKindColor(context, receipt.kind),
                    ),
                  ),
                  LedgerCard(
                    style: LedgerCardStyle.tinted,
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Text(
                          language.translate('amount'),
                          style: textStyles.bodySans.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${formatLocalizedNumber(context, receipt.amount, minimumFractionDigits: 2, maximumFractionDigits: 2)} $suffix',
                          style: textStyles.h1Mono.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (receipt.loyalty != null) ...[
                    const SizedBox(height: 10),
                    LedgerCard(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                TablerIcons.award,
                                size: LedgerIconSize.md,
                                color: colors.brand,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  [
                                    language.translate('cash_payk_title'),
                                    if (receipt.loyalty!.memberName != null)
                                      receipt.loyalty!.memberName!,
                                    if (receipt.loyalty!.memberPhone != null)
                                      receipt.loyalty!.memberPhone!,
                                  ].join(' · '),
                                  style: textStyles.bodySans.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            [
                              if (receipt.loyalty!.mode != null)
                                loyaltyModeLabel(
                                  language,
                                  receipt.loyalty!.mode,
                                ),
                              '${language.translate('loyalty_pos_earn')}: +${formatLocalizedNumber(context, receipt.loyalty!.earn, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                              if (receipt.loyalty!.burn > 0)
                                '${language.translate('loyalty_pos_burn')}: ${formatLocalizedNumber(context, receipt.loyalty!.burn, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                              if (receipt.loyalty!.round > 0)
                                '${language.translate('loyalty_pos_coin')}: ${formatLocalizedNumber(context, receipt.loyalty!.round, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                              if (receipt.loyalty!.coupon > 0)
                                '${language.translate('loyalty_pos_coupon')}: ${formatLocalizedNumber(context, receipt.loyalty!.coupon, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                            ].join(' · '),
                            style: textStyles.captionSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (receipt.paykBack != null && receipt.paykBack! > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${language.translate('cash_return_payk_back')}: ${formatLocalizedNumber(context, receipt.paykBack!, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                        style: textStyles.captionSans.copyWith(
                          color: colors.brand,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  if (receipt.loyaltyNoteCode != null ||
                      receipt.loyaltyNote != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        _loyaltyNoteText(
                          language,
                          receipt.loyaltyNoteCode,
                          receipt.loyaltyNote,
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: colors.accentAmber,
                        ),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Text(
                    language.translate('cash_receipt_items_title'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  LedgerCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < receipt.lines.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: colors.border),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        receipt.lines[i].productName,
                                        style: textStyles.bodySans.copyWith(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${formatLocalizedNumber(context, receipt.lines[i].qty, maximumFractionDigits: 3)} ${receipt.lines[i].unit}',
                                        style: textStyles.captionSans.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatLocalizedNumber(
                                    context,
                                    receipt.lines[i].amount,
                                    minimumFractionDigits: 2,
                                    maximumFractionDigits: 2,
                                  ),
                                  style: textStyles.bodyMono.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (receipt.canAct) ...[
                    const SizedBox(height: 16),
                    LedgerPairRow(
                      gap: 10,
                      left: ElevatedButton.icon(
                        onPressed: () => _act(receipt, exchange: false),
                        icon: const Icon(
                          TablerIcons.arrow_back_up,
                          size: LedgerIconSize.md,
                        ),
                        label: Text(
                          language.translate('cash_receipt_return_action'),
                        ),
                      ),
                      right: OutlinedButton.icon(
                        onPressed: () => _act(receipt, exchange: true),
                        icon: Icon(
                          TablerIcons.arrows_exchange,
                          size: LedgerIconSize.md,
                          color: colors.brand,
                        ),
                        label: Text(
                          language.translate('cash_receipt_exchange_action'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  Future<void> _act(PosReceipt receipt, {required bool exchange}) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(kLedgerModalTopRadius),
        ),
      ),
      builder: (_) =>
          _ReturnExchangeSheet(receipt: receipt, exchange: exchange),
    );
    if (done == true && mounted) Navigator.pop(context, true);
  }
}

class _ReturnPick {
  _ReturnPick(this.line) : qty = line.leftQty;

  final PosReceiptLine line;
  bool selected = false;
  bool defect = false;
  double qty;
}

class _NewLine {
  _NewLine(this.product) : qty = 1;

  final SaleProduct product;
  double qty;
}

class _ReturnExchangeSheet extends StatefulWidget {
  const _ReturnExchangeSheet({required this.receipt, required this.exchange});

  final PosReceipt receipt;
  final bool exchange;

  @override
  State<_ReturnExchangeSheet> createState() => _ReturnExchangeSheetState();
}

String _loyaltyNoteText(
  LanguageCubit language,
  String? code,
  String? fallback,
) {
  final key = switch (code) {
    'claimed' => 'cash_loyalty_note_claimed',
    'deleted' => 'cash_loyalty_note_deleted',
    'program_off' => 'cash_loyalty_note_program_off',
    'no_terminal' => 'cash_loyalty_note_no_terminal',
    'no_bill' => 'cash_loyalty_note_no_bill',
    _ => null,
  };
  if (key != null) return language.translate(key);
  return fallback ?? '';
}

class _ReturnExchangeSheetState extends State<_ReturnExchangeSheet> {
  late final List<_ReturnPick> _picks;
  final _newLines = <_NewLine>[];
  final _comment = TextEditingController();
  final _scan = TextEditingController();
  final _pin = TextEditingController();
  String _reason = 'defect';
  var _busy = false;
  String? _error;
  ReturnQuote? _quote;
  var _quoting = false;

  @override
  void initState() {
    super.initState();
    _picks = [
      for (final line in widget.receipt.lines)
        if (line.kind == 'sale' && line.leftQty > 0) _ReturnPick(line),
    ];
  }

  @override
  void dispose() {
    _comment.dispose();
    _scan.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _refreshQuote() async {
    if (widget.receipt.loyalty == null) return;
    final chosen = _picks.where((p) => p.selected && p.qty > 0).toList();
    if (chosen.isEmpty) {
      setState(() => _quote = null);
      return;
    }
    setState(() => _quoting = true);
    try {
      final quote = await context.read<PosDocumentsRepository>().quoteReturn(
        receiptId: widget.receipt.id,
        registerId: widget.receipt.registerId,
        lines: [
          for (final p in chosen)
            ReturnLineInput(
              movementId: p.line.movementId,
              qty: p.qty,
              toWriteoff: p.defect,
            ),
        ],
      );
      if (!mounted) return;
      setState(() {
        _quote = quote;
        _quoting = false;
      });
    } catch (_) {
      if (mounted) setState(() => _quoting = false);
    }
  }

  Future<void> _submit() async {
    final language = context.read<LanguageCubit>();
    final chosen = _picks.where((p) => p.selected && p.qty > 0).toList();
    if (chosen.isEmpty) {
      setState(() => _error = language.translate('cash_receipt_pick'));
      return;
    }
    if (widget.exchange && _newLines.isEmpty) {
      setState(() => _error = language.translate('cash_receipt_need_new'));
      return;
    }
    if (chosen.any((p) => p.defect) &&
        _reason == 'other' &&
        _comment.text.trim().length < 2) {
      setState(() => _error = language.translate('cash_writeoff_other_hint'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final lines = [
      for (final pick in chosen)
        ReturnLineInput(
          movementId: pick.line.movementId,
          qty: pick.qty,
          toWriteoff: pick.defect,
        ),
    ];
    try {
      final repo = context.read<PosDocumentsRepository>();
      final pin = _pin.text.trim();
      final quote = _quote;
      final PosReceipt result;
      if (widget.exchange) {
        result = await repo.exchangeReceipt(
          receiptId: widget.receipt.id,
          registerId: widget.receipt.registerId,
          lines: lines,
          newLines: [
            for (final line in _newLines)
              PosSaleLine(
                productId: int.parse(line.product.id),
                qty: line.qty,
                price: line.product.price,
              ),
          ],
          paymentMethod: widget.receipt.paymentMethod,
          writeoffReason: chosen.any((p) => p.defect) ? _reason : null,
          comment: _comment.text,
          pin: pin.isEmpty ? null : pin,
          expectedPayk: quote?.paykBack,
          expectedPaykKept: quote != null && quote.paykKept > 0
              ? quote.paykKept
              : null,
          requestId: newDocumentKey(),
        );
      } else {
        result = await repo.returnReceipt(
          receiptId: widget.receipt.id,
          registerId: widget.receipt.registerId,
          lines: lines,
          paymentMethod: widget.receipt.paymentMethod,
          writeoffReason: chosen.any((p) => p.defect) ? _reason : null,
          comment: _comment.text,
          pin: pin.isEmpty ? null : pin,
          expectedTotal: quote?.moneyBack,
          expectedPayk: quote?.paykBack,
          expectedPaykKept: quote != null && quote.paykKept > 0
              ? quote.paykKept
              : null,
          requestId: newDocumentKey(),
        );
      }
      if (!mounted) return;
      if (result.loyaltyNoteCode != null || result.loyaltyNote != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _loyaltyNoteText(
                language,
                result.loyaltyNoteCode,
                result.loyaltyNote,
              ),
            ),
          ),
        );
      }
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _addScanned() async {
    final code = _scan.text.trim();
    if (code.isEmpty) return;
    try {
      final product = await context
          .read<CashRepository>()
          .getSaleProductByBarcode(code);
      if (!mounted) return;
      setState(() {
        final index = _newLines.indexWhere((l) => l.product.id == product.id);
        if (index >= 0) {
          _newLines[index].qty += 1;
        } else {
          _newLines.add(_NewLine(product));
        }
        _scan.clear();
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _scanBarcodeWithCamera() async {
    final code = await LedgerBarcodeScanner.open(context);
    if (code == null || code.isEmpty || !mounted) return;
    _scan.text = code;
    await _addScanned();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;

    return Theme(
      data: LedgerButtons.modalOverlay(context),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            _buildDocSheetHeader(
              context,
              title: language.translate(
                widget.exchange
                    ? 'cash_receipt_exchange_action'
                    : 'cash_receipt_return_action',
              ),
              subtitle: '№${widget.receipt.receiptNo ?? widget.receipt.id}',
            ),
            for (final pick in _picks)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LedgerCard(
                  borderColor: pick.selected
                      ? colors.brand.withValues(alpha: 0.45)
                      : colors.border,
                  padding: const EdgeInsets.fromLTRB(8, 8, 12, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Checkbox(
                            value: pick.selected,
                            activeColor: colors.brand,
                            onChanged: (value) {
                              setState(() => pick.selected = value == true);
                              _refreshQuote();
                            },
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  pick.line.productName,
                                  style: textStyles.bodySans.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                Text(
                                  '${language.translate('cash_receipt_qty')}: ${formatLocalizedNumber(context, pick.qty, maximumFractionDigits: 3)} / ${formatLocalizedNumber(context, pick.line.leftQty, maximumFractionDigits: 3)}',
                                  style: textStyles.captionSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      if (pick.selected) ...[
                        const SizedBox(height: 6),
                        Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(8),
                            onTap: () {
                              setState(() => pick.defect = !pick.defect);
                              _refreshQuote();
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: pick.defect
                                    ? colors.accentRed.withValues(alpha: 0.1)
                                    : colors.surfaceNested,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: pick.defect
                                      ? colors.accentRed.withValues(alpha: 0.5)
                                      : colors.border,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    TablerIcons.alert_triangle,
                                    size: LedgerIconSize.sm,
                                    color: pick.defect
                                        ? colors.accentRed
                                        : colors.textSecondary,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    language.translate(
                                      'cash_receipt_mark_defect',
                                    ),
                                    style: textStyles.captionSans.copyWith(
                                      color: pick.defect
                                          ? colors.accentRed
                                          : colors.textSecondary,
                                      fontWeight: pick.defect
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            if (_quoting)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              )
            else if (_quote != null) ...[
              const SizedBox(height: 4),
              LedgerCard(
                style: LedgerCardStyle.tinted,
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${language.translate('cash_return_money_back')}: ${formatLocalizedNumber(context, _quote!.moneyBack, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                      style: textStyles.bodyMono.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_quote!.paykBack > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${language.translate('cash_return_payk_back')}: ${formatLocalizedNumber(context, _quote!.paykBack, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                          style: textStyles.captionSans.copyWith(
                            color: colors.brand,
                          ),
                        ),
                      ),
                    if (_quote!.paykKept > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${language.translate('cash_return_payk_kept')}: ${formatLocalizedNumber(context, _quote!.paykKept, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                          style: textStyles.captionSans.copyWith(
                            color: colors.accentAmber,
                          ),
                        ),
                      ),
                    if (_quote!.reversedEarn > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${language.translate('cash_return_reversed_earn')}: −${formatLocalizedNumber(context, _quote!.reversedEarn, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                          style: textStyles.captionSans,
                        ),
                      ),
                    if (_quote!.burnLost > 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          '${language.translate('cash_return_burn_lost')}: ${formatLocalizedNumber(context, _quote!.burnLost, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
                          style: textStyles.captionSans.copyWith(
                            color: colors.accentRed,
                          ),
                        ),
                      ),
                    if (_quote!.couponAction != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          language.translate(
                            'cash_return_coupon_${_quote!.couponAction}',
                          ),
                          style: textStyles.captionSans,
                        ),
                      ),
                  ],
                ),
              ),
            ],
            if (_picks.any((p) => p.defect)) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _reason,
                decoration: InputDecoration(
                  labelText: language.translate('cash_writeoff_reason_label'),
                ),
                items: [
                  for (final reason in const [
                    'defect',
                    'expired',
                    'damage',
                    'shortage',
                    'internal',
                    'other',
                  ])
                    DropdownMenuItem(
                      value: reason,
                      child: Text(language.translate(_reasonKey(reason))),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _reason = value);
                },
              ),
            ],
            if (widget.exchange) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _scan,
                      decoration: InputDecoration(
                        labelText: language.translate('cash_pos_scan_hint'),
                        prefixIcon: Icon(
                          TablerIcons.barcode,
                          size: LedgerIconSize.lg,
                          color: colors.brand,
                        ),
                      ),
                      onSubmitted: (_) => _addScanned(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: language.translate('scan_barcode_title'),
                    onPressed: _scanBarcodeWithCamera,
                    icon: Icon(
                      TablerIcons.camera,
                      size: LedgerIconSize.lg,
                      color: colors.brand,
                    ),
                  ),
                  IconButton(
                    onPressed: _addScanned,
                    icon: Icon(
                      TablerIcons.plus,
                      size: LedgerIconSize.lg,
                      color: colors.brand,
                    ),
                  ),
                ],
              ),
              if (_newLines.isNotEmpty) ...[
                const SizedBox(height: 8),
                LedgerCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < _newLines.length; i++) ...[
                        if (i > 0) Divider(height: 1, color: colors.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _newLines[i].product.name,
                                  style: textStyles.bodySans,
                                ),
                              ),
                              Text(
                                formatLocalizedNumber(
                                  context,
                                  _newLines[i].qty,
                                  maximumFractionDigits: 3,
                                ),
                                style: textStyles.bodyMono.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              decoration: InputDecoration(
                labelText: language.translate('cash_writeoff_comment'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              obscureText: true,
              decoration: InputDecoration(
                labelText: language.translate('cash_pin_title'),
                prefixIcon: Icon(
                  TablerIcons.key,
                  size: LedgerIconSize.md,
                  color: colors.textSecondary,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                language.resolveMessage(_error!),
                style: textStyles.captionSans.copyWith(color: colors.accentRed),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.surface,
                      ),
                    )
                  : Text(language.translate('common_save')),
            ),
          ],
        ),
      ),
    );
  }
}

class CashWriteoffsView extends StatefulWidget {
  const CashWriteoffsView({super.key, required this.isViewer});

  final bool isViewer;

  @override
  State<CashWriteoffsView> createState() => _CashWriteoffsViewState();
}

class _CashWriteoffsViewState extends State<CashWriteoffsView> {
  var _loading = true;
  String? _error;
  String? _reason;
  WriteoffPage? _page;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _page == null;
      _error = null;
    });
    try {
      final page = await context.read<PosDocumentsRepository>().writeoffs(
        reason: _reason,
      );
      if (!mounted) return;
      setState(() {
        _page = page;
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

  Future<void> _openCreateWriteoff() async {
    int? registerId;
    try {
      final cashState = context.read<CashBloc>().state;
      if (cashState is CashLoaded && cashState.registers.isNotEmpty) {
        registerId = int.tryParse(cashState.registers.first.id);
      }
    } catch (_) {}
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(kLedgerModalTopRadius),
        ),
      ),
      builder: (_) => _WriteoffSheet(registerId: registerId),
    );
    if (done == true && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final suffix = language.translate('cash_currency_suffix');
    final page = _page;
    final reasons = const <String?>[
      null,
      'defect',
      'expired',
      'damage',
      'shortage',
      'internal',
      'other',
    ];

    return RefreshIndicator(
      onRefresh: _load,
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
          LedgerCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: colors.accentRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        TablerIcons.trash,
                        size: LedgerIconSize.md,
                        color: colors.accentRed,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            language.translate('cash_writeoff_total_cost'),
                            style: textStyles.smallSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${formatLocalizedNumber(context, page?.totalCost ?? 0, minimumFractionDigits: 2, maximumFractionDigits: 2)} $suffix',
                              maxLines: 1,
                              style: textStyles.h1Mono.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: (page?.totalCost ?? 0) > 0
                                    ? colors.accentRed
                                    : colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (page != null) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceNested,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          language.translate(
                            'cash_writeoff_docs_count',
                            params: {'count': '${page.items.length}'},
                          ),
                          style: textStyles.smallSans.copyWith(
                            color: colors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (!widget.isViewer) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _openCreateWriteoff,
                      icon: const Icon(
                        TablerIcons.plus,
                        size: LedgerIconSize.md,
                      ),
                      label: Text(language.translate('cash_writeoff_new')),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: reasons.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (context, index) {
                final reason = reasons[index];
                final selected = _reason == reason;
                return ChoiceChip(
                  label: Text(
                    language.translate(
                      reason == null ? 'cash_receipt_all' : _reasonKey(reason),
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) {
                    HapticFeedback.selectionClick();
                    setState(() => _reason = reason);
                    _load();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            _buildDocListShimmer()
          else if (_error != null)
            LedgerCard(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Icon(
                    TablerIcons.alert_triangle,
                    size: LedgerIconSize.empty,
                    color: colors.accentRed,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    language.resolveMessage(_error!),
                    style: textStyles.captionSans.copyWith(
                      color: colors.accentRed,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(language.translate('common_retry')),
                  ),
                ],
              ),
            )
          else if (page == null || page.items.isEmpty)
            LedgerCard(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Column(
                children: [
                  Icon(
                    TablerIcons.trash_off,
                    size: LedgerIconSize.empty,
                    color: colors.textTooltip,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    language.translate('cash_writeoff_empty'),
                    style: textStyles.bodySans.copyWith(
                      color: colors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            for (final doc in page.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: LedgerCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: colors.accentRed.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          TablerIcons.trash,
                          size: LedgerIconSize.md,
                          color: colors.accentRed,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '№${doc.number}',
                                    style: textStyles.bodySans.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildStatusPill(
                                  context,
                                  label: language.translate(
                                    _reasonKey(doc.reason),
                                  ),
                                  color: colors.accentAmber,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              [
                                for (final line in doc.lines) line.productName,
                                if (doc.comment != null &&
                                    doc.comment!.isNotEmpty)
                                  doc.comment!,
                              ].join(' · '),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '−${formatLocalizedNumber(context, doc.totalCost, minimumFractionDigits: 2, maximumFractionDigits: 2)} $suffix',
                        style: textStyles.bodyMono.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.accentRed,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _WriteoffLine {
  _WriteoffLine(this.product) : qty = 1;
  final SaleProduct product;
  double qty;
}

class _WriteoffSheet extends StatefulWidget {
  const _WriteoffSheet({this.registerId});

  final int? registerId;

  @override
  State<_WriteoffSheet> createState() => _WriteoffSheetState();
}

class _WriteoffSheetState extends State<_WriteoffSheet> {
  final _lines = <_WriteoffLine>[];
  final _scan = TextEditingController();
  final _comment = TextEditingController();
  final _pin = TextEditingController();
  String _reason = 'defect';
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _scan.dispose();
    _comment.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final code = _scan.text.trim();
    if (code.isEmpty) return;
    try {
      final product = await context
          .read<CashRepository>()
          .getSaleProductByBarcode(code);
      if (!mounted) return;
      setState(() {
        final index = _lines.indexWhere((l) => l.product.id == product.id);
        if (index >= 0) {
          _lines[index].qty += 1;
        } else {
          _lines.add(_WriteoffLine(product));
        }
        _scan.clear();
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _scanWithCamera() async {
    final code = await LedgerBarcodeScanner.open(context);
    if (code == null || code.isEmpty || !mounted) return;
    _scan.text = code;
    await _add();
  }

  Future<void> _save() async {
    final language = context.read<LanguageCubit>();
    if (_lines.isEmpty) {
      setState(() => _error = language.translate('cash_pos_empty_cart'));
      return;
    }
    if (_reason == 'other' && _comment.text.trim().length < 2) {
      setState(() => _error = language.translate('cash_writeoff_other_hint'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final productLines = <PosSaleLine>[];
      for (final line in _lines) {
        final pid = int.tryParse(line.product.id);
        if (pid == null) continue;
        productLines.add(
          PosSaleLine(productId: pid, qty: line.qty, price: line.product.price),
        );
      }
      await context.read<PosDocumentsRepository>().createWriteoff(
        registerId: widget.registerId,
        reason: _reason,
        comment: _comment.text,
        pin: _pin.text.trim().isEmpty ? null : _pin.text.trim(),
        lines: productLines,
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
    final textStyles = context.textStyles;

    return Theme(
      data: LedgerButtons.modalOverlay(context),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            _buildDocSheetHeader(
              context,
              title: language.translate('cash_writeoff_new'),
            ),
            DropdownButtonFormField<String>(
              initialValue: _reason,
              decoration: InputDecoration(
                labelText: language.translate('cash_writeoff_reason_label'),
              ),
              items: [
                for (final reason in const [
                  'defect',
                  'expired',
                  'damage',
                  'shortage',
                  'internal',
                  'other',
                ])
                  DropdownMenuItem(
                    value: reason,
                    child: Text(language.translate(_reasonKey(reason))),
                  ),
              ],
              onChanged: (value) {
                if (value != null) setState(() => _reason = value);
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _scan,
                    decoration: InputDecoration(
                      labelText: language.translate('cash_pos_scan_hint'),
                      prefixIcon: Icon(
                        TablerIcons.barcode,
                        size: LedgerIconSize.lg,
                        color: colors.brand,
                      ),
                    ),
                    onSubmitted: (_) => _add(),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: language.translate('scan_barcode_title'),
                  onPressed: _scanWithCamera,
                  icon: Icon(
                    TablerIcons.camera,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                ),
                IconButton(
                  onPressed: _add,
                  icon: Icon(
                    TablerIcons.plus,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                ),
              ],
            ),
            if (_lines.isNotEmpty) ...[
              const SizedBox(height: 12),
              LedgerCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                child: Column(
                  children: [
                    for (var i = 0; i < _lines.length; i++) ...[
                      if (i > 0) Divider(height: 1, color: colors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _lines[i].product.name,
                                style: textStyles.bodySans.copyWith(
                                  fontWeight: FontWeight.w500,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                setState(() {
                                  if (_lines[i].qty <= 1) {
                                    _lines.removeAt(i);
                                  } else {
                                    _lines[i].qty -= 1;
                                  }
                                });
                              },
                              icon: Icon(
                                _lines[i].qty <= 1
                                    ? TablerIcons.trash
                                    : TablerIcons.minus,
                                size: LedgerIconSize.sm,
                                color: _lines[i].qty <= 1
                                    ? colors.accentRed
                                    : colors.textSecondary,
                              ),
                            ),
                            Text(
                              formatLocalizedNumber(
                                context,
                                _lines[i].qty,
                                maximumFractionDigits: 3,
                              ),
                              style: textStyles.bodyMono.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  setState(() => _lines[i].qty += 1),
                              icon: Icon(
                                TablerIcons.plus,
                                size: LedgerIconSize.sm,
                                color: colors.brand,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              decoration: InputDecoration(
                labelText: language.translate('cash_writeoff_comment'),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pin,
              obscureText: true,
              decoration: InputDecoration(
                labelText: language.translate('cash_pin_title'),
                prefixIcon: Icon(
                  TablerIcons.key,
                  size: LedgerIconSize.md,
                  color: colors.textSecondary,
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                language.resolveMessage(_error!),
                style: textStyles.captionSans.copyWith(color: colors.accentRed),
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.surface,
                      ),
                    )
                  : Text(language.translate('common_save')),
            ),
          ],
        ),
      ),
    );
  }
}
