part of 'cash_screen.dart';

class _PosLine {
  _PosLine({
    required this.product,
    required this.qty,
    required this.price,
    this.discountPercent,
  });

  final SaleProduct product;
  double qty;
  double price;
  double? discountPercent;
}

bool _isWeighedUnit(String unit) {
  const weighed = {'кг', 'г', 'гр', 'л', 'мл', 'kg', 'g', 'l', 'ml'};
  return weighed.contains(unit.trim().toLowerCase());
}

class CashPosView extends StatefulWidget {
  const CashPosView({super.key, required this.state, required this.isViewer});

  final CashLoaded state;
  final bool isViewer;

  @override
  State<CashPosView> createState() => _CashPosViewState();
}

class _CashPosViewState extends State<CashPosView> {
  final _scanController = TextEditingController();
  final _scanFocus = FocusNode();
  final _gotController = TextEditingController();
  final _cashPartController = TextEditingController();
  final _cashlessPartController = TextEditingController();

  List<SaleProduct> _products = const [];
  var _loadingProducts = true;
  final _lines = <_PosLine>[];
  PaymentMethod _method = PaymentMethod.cash;
  String? _registerId;
  String? _bankId;
  int? _heldId;
  var _heldCount = 0;
  double? _receiptDiscountPercent;
  List<BankAccount> _banks = const [];
  String? _error;
  var _submitting = false;
  var _scanning = false;
  var _pinSet = false;
  var _isCashier = false;
  var _isPosAdmin = false;

  /// Сервер сказал, нужен ли этому пользователю код (`/cash/pos/permit`);
  /// null — ответа нет, решаем по роли.
  bool? _needsPin;

  // Интеграция с программой лояльности «ПАЙК»
  PosLoyaltyLink? _loyaltyLink;
  final _paykCodeController = TextEditingController();
  LoyaltyPosState? _paykPos;
  ({int payk, int coupon, int money, int cash})? _paykSeen;
  var _paykAcked = true;
  var _paykIdentifying = false;
  var _paykPricing = false;
  String? _paykPricedKey;
  String? _paykError;
  Timer? _paykDebounce;
  ForegroundTicker? _paykPoll;
  var _paykPollInFlight = false;
  LoyaltyRepository? _loyaltyRepo;

  bool get _pinNeeded => (_needsPin ?? _isCashier) && _pinSet;

  @override
  void initState() {
    super.initState();
    final registers = widget.state.registers;
    if (registers.isNotEmpty) {
      _registerId = registers.first.id;
      final shiftName = widget.state.activeShift?.registerName;
      if (shiftName != null && shiftName.isNotEmpty) {
        final match = registers.where((r) => r.name == shiftName);
        if (match.isNotEmpty) _registerId = match.first.id;
      }
    }
    _loadCatalog();
    _loadBanks();
    _loadHeld();
    _loadLoyaltyLink();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadPinStatus();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loyaltyRepo = context.read<LoyaltyRepository>();
  }

  @override
  void dispose() {
    _paykDebounce?.cancel();
    _paykPoll?.dispose();
    _paykPoll = null;
    if (_paykPos != null && _paykPos!.preview.isOpen) {
      _loyaltyRepo?.cancelPreview(_paykPos!.preview.id).catchError((_) {});
    }
    _paykCodeController.dispose();
    _scanController.dispose();
    _scanFocus.dispose();
    _gotController.dispose();
    _cashPartController.dispose();
    _cashlessPartController.dispose();
    super.dispose();
  }

  Future<void> _loadLoyaltyLink() async {
    final registerId = int.tryParse(_registerId ?? '');
    if (registerId == null) return;
    try {
      final link = await context.read<PosDocumentsRepository>().posLoyalty(
        registerId,
      );
      if (!mounted) return;
      setState(() => _loyaltyLink = link);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loyaltyLink = null);
    }
  }

  String _paykCartKey() {
    final pay = posPayKindOf(_method.apiValue);
    final card = pay == 'mixed'
        ? (parseLocalizedNumber(context, _cashlessPartController.text) ?? 0)
        : 0;
    return [
      _registerId ?? '',
      pay,
      moneyApi(card),
      _receiptDiscountPercent?.toStringAsFixed(2) ?? '',
      for (final l in _lines)
        '${l.product.id}:${qtyApi(l.qty)}:${moneyApi(l.price)}:${l.discountPercent ?? ''}',
    ].join('|');
  }

  int get _paykCouponCents {
    final p = _paykPos?.preview;
    if (p == null || !p.priced || _paykPricedKey != _paykCartKey()) return 0;
    return p.coupon.applied ? toCents(p.coupon.amount) : 0;
  }

  int get _paykPayCents {
    final p = _paykPos?.preview;
    if (p == null || !p.priced || _paykPricedKey != _paykCartKey()) return 0;
    return toCents(p.payk);
  }

  PosCouponCart get _couponCart => applyPosCoupon(_priced, _paykCouponCents);

  PosPayParts get _payParts {
    final pay = posPayKindOf(_method.apiValue);
    final cardVal = pay == 'mixed'
        ? (parseLocalizedNumber(context, _cashlessPartController.text) ?? 0)
        : 0;
    return posPayParts(
      totalCents: _couponCart.totalCents,
      paykCents: _paykPayCents,
      payKind: pay,
      cardCents: toCents(cardVal),
    );
  }

  ({int payk, int coupon, int money, int cash}) _seenOfPreview(
    LoyaltyPreview p,
  ) {
    final payk = toCents(p.payk);
    final total = toCents(p.amount ?? 0);
    final money = total > payk ? total - payk : 0;
    final cash = toCents(p.cashToPay);
    final coupon = p.coupon.applied ? toCents(p.coupon.amount) : 0;
    return (payk: payk, coupon: coupon, money: money, cash: cash);
  }

  void _startPaykPoll(LoyaltyPreview preview) {
    _paykPoll?.dispose();
    _paykPoll = null;
    if (preview.state != 'pending') return;
    _paykPoll = ForegroundTicker(const Duration(seconds: 2), () {
      _refreshPaykPreview();
    });
  }

  Future<void> _refreshPaykPreview() async {
    final current = _paykPos;
    if (current == null || _submitting || _paykPricing || _paykPollInFlight) {
      return;
    }
    _paykPollInFlight = true;
    try {
      final next = await context.read<LoyaltyRepository>().preview(
        current.preview.id,
      );
      if (!mounted || _paykPos?.preview.id != current.preview.id) return;
      if (next.preview.state == 'cancelled') {
        _dropPayk(
          error: context.read<LanguageCubit>().translate('cash_payk_cancelled'),
        );
        return;
      }
      final nextSeen = _seenOfPreview(next.preview);
      final prevSeen = _paykSeen;
      final changed =
          prevSeen != null &&
          (nextSeen.payk != prevSeen.payk ||
              nextSeen.coupon != prevSeen.coupon ||
              nextSeen.money != prevSeen.money ||
              nextSeen.cash != prevSeen.cash);
      setState(() {
        _paykPos = next;
        if (changed) _paykAcked = false;
      });
    } catch (_) {
    } finally {
      _paykPollInFlight = false;
    }
  }

  void _schedulePaykPrice() {
    _paykDebounce?.cancel();
    if (_paykPos == null || _lines.isEmpty || _registerId == null) return;
    if (!_paykPos!.preview.isOpen) return;
    setState(() => _paykError = null);
    _paykDebounce = Timer(const Duration(milliseconds: 400), () {
      _pricePaykNow();
    });
  }

  Future<void> _pricePaykNow() async {
    final current = _paykPos;
    final registerId = int.tryParse(_registerId ?? '');
    if (current == null || registerId == null || _lines.isEmpty) return;
    final key = _paykCartKey();
    final pay = posPayKindOf(_method.apiValue);
    final cardVal = pay == 'mixed'
        ? parseLocalizedNumber(context, _cashlessPartController.text)
        : null;
    setState(() {
      _paykPricing = true;
      _paykError = null;
    });
    try {
      final res = await context
          .read<PosDocumentsRepository>()
          .pricePosLoyaltyCart(
            previewId: current.preview.id,
            registerId: registerId,
            lines: _saleLines,
            receiptDiscountPercent: _receiptDiscountPercent,
            pay: pay,
            cardAmount: cardVal,
          );
      if (!mounted || _paykPos?.preview.id != current.preview.id) return;
      final seen = _seenOfPreview(res.pos.preview);
      setState(() {
        _paykPos = res.pos;
        _paykPricedKey = key;
        _paykSeen = seen;
        _paykAcked = true;
        _paykPricing = false;
      });
      _startPaykPoll(res.pos.preview);
      if (_paykCartKey() != key) _schedulePaykPrice();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _paykPricing = false;
        _paykError = error.toString();
      });
    }
  }

  Future<void> _identifyPayk(String raw) async {
    final link = _loyaltyLink;
    final language = context.read<LanguageCubit>();
    if (link == null || !link.available || link.terminalId == null) {
      setState(
        () => _paykError = language.translate(
          link?.programOff == true ? 'loyalty_pos_off' : 'cash_payk_not_linked',
        ),
      );
      return;
    }
    final parsed = parsePaykCode(raw);
    final code = parsed?.code ?? raw.trim();
    if (code.isEmpty) return;
    setState(() {
      _paykIdentifying = true;
      _paykError = null;
    });
    try {
      final repo = context.read<LoyaltyRepository>();
      final old = _paykPos;
      final next = await repo.identify(
        terminalId: link.terminalId!,
        code: code,
      );
      if (old != null &&
          old.preview.id != next.preview.id &&
          old.preview.isOpen) {
        repo.cancelPreview(old.preview.id).catchError((_) {});
      }
      if (!mounted) return;
      _paykCodeController.clear();
      setState(() {
        _paykPos = next;
        _paykSeen = null;
        _paykAcked = true;
        _paykPricedKey = null;
        _paykIdentifying = false;
      });
      if (_lines.isNotEmpty) _schedulePaykPrice();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _paykIdentifying = false;
        _paykError = error.toString();
      });
    }
  }

  void _dropPayk({bool cancelServer = false, String? error}) {
    _paykDebounce?.cancel();
    _paykPoll?.dispose();
    _paykPoll = null;
    final current = _paykPos;
    if (cancelServer && current != null && current.preview.isOpen) {
      context
          .read<LoyaltyRepository>()
          .cancelPreview(current.preview.id)
          .catchError((_) {});
    }
    setState(() {
      _paykPos = null;
      _paykSeen = null;
      _paykAcked = true;
      _paykPricedKey = null;
      _paykPricing = false;
      _paykError = error;
    });
  }

  Future<void> _suggestPaykRound() async {
    final current = _paykPos;
    if (current == null) return;
    try {
      final next = await context.read<LoyaltyRepository>().suggestRound(
        current.preview.id,
      );
      if (!mounted || _paykPos?.preview.id != current.preview.id) return;
      setState(() => _paykPos = next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _paykError = error.toString());
    }
  }

  Future<void> _scanPaykClient() async {
    final code = await LedgerBarcodeScanner.open(context);
    if (code == null || !mounted) return;
    await _identifyPayk(code);
  }

  Future<void> _loadCatalog() async {
    try {
      final list = await context.read<CashRepository>().getSaleProducts();
      if (!mounted) return;
      setState(() {
        _products = list;
        _loadingProducts = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingProducts = false);
    }
  }

  Future<void> _loadBanks() async {
    try {
      final list = await context.read<FinOpsRepository>().getBankAccounts();
      if (!mounted) return;
      setState(() => _banks = list.where((b) => b.isActive).toList());
    } catch (e, st) {
      // Banks only feed the non-cash option; cash sale still works.
      AppErrorReporter.reportOptional(e, st, context: 'cash_pos_banks');
    }
  }

  Future<void> _loadPinStatus() async {
    final auth = context.read<AuthBloc>().state;
    if (auth is! AuthAuthenticated) return;
    final repo = context.read<CashRepository>();
    try {
      final permit = await repo.getPosPermit();
      if (!mounted) return;
      setState(() {
        _needsPin = permit.needsPin;
        _pinSet = permit.pinSet;
      });
    } catch (e, st) {
      // Старый сервер без /permit — остаётся проверка по роли.
      AppErrorReporter.reportOptional(e, st, context: 'cash_pos_permit');
    }
    if (!mounted) return;
    final isCashier = auth.role == UserRole.cashier;
    final isAdmin =
        auth.role == UserRole.owner || auth.role == UserRole.director;
    if (!isCashier && !isAdmin) return;
    try {
      final isSet = await context.read<CashRepository>().getPosPinStatus();
      if (!mounted) return;
      setState(() {
        _isCashier = isCashier;
        _isPosAdmin = isAdmin;
        _pinSet = isSet;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCashier = isCashier;
        _isPosAdmin = isAdmin;
      });
    }
  }

  List<PosCartLine> _cartSnapshot() {
    return [
      for (final line in _lines)
        PosCartLine(
          name: line.product.name,
          barcode: line.product.barcode,
          qty: line.qty.toDouble(),
          price: line.price,
        ),
    ];
  }

  Future<bool> _confirmCartEdit({
    required String kind,
    required SaleProduct product,
    required double qtyBefore,
    required double qtyAfter,
  }) async {
    if (!_pinNeeded) return true;
    final language = context.read<LanguageCubit>();
    final registerId = int.tryParse(_registerId ?? '');
    final action = PosEditAction(
      kind: kind,
      registerId: registerId,
      productName: product.name,
      productBarcode: product.barcode,
      price: product.price,
      qtyBefore: qtyBefore,
      qtyAfter: qtyAfter,
      cart: _cartSnapshot(),
    );
    final pinController = TextEditingController();
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dlg) {
          var error = '';
          var busy = false;
          return Theme(
            data: LedgerButtons.modalOverlay(dlg),
            child: StatefulBuilder(
              builder: (context, setDialog) {
                final colors = context.colors;
                return AlertDialog(
                  title: Text(language.translate('cash_pin_title')),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 8,
                        autofocus: true,
                        decoration: InputDecoration(
                          labelText: language.translate('cash_pin_title'),
                          counterText: '',
                        ),
                        onSubmitted: (_) async {
                          if (busy) return;
                          final ok = await _submitPin(
                            pinController.text,
                            action,
                            language,
                            (msg) => setDialog(() => error = msg),
                          );
                          if (ok && dlg.mounted) Navigator.pop(dlg, true);
                        },
                      ),
                      if (error.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          error,
                          style: TextStyle(
                            color: colors.accentRed,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dlg, false),
                      child: Text(language.translate('common_cancel')),
                    ),
                    ElevatedButton(
                      onPressed: busy
                          ? null
                          : () async {
                              setDialog(() => busy = true);
                              final ok = await _submitPin(
                                pinController.text,
                                action,
                                language,
                                (msg) => setDialog(() {
                                  error = msg;
                                  busy = false;
                                }),
                              );
                              if (ok && dlg.mounted) Navigator.pop(dlg, true);
                              if (!ok && dlg.mounted) {
                                setDialog(() => busy = false);
                              }
                            },
                      child: Text(language.translate('cash_pin_confirm')),
                    ),
                  ],
                );
              },
            ),
          );
        },
      );
      return confirmed == true;
    } finally {
      pinController.dispose();
    }
  }

  Future<bool> _submitPin(
    String pin,
    PosEditAction action,
    LanguageCubit language,
    void Function(String message) onError,
  ) async {
    final trimmed = pin.replaceAll(RegExp(r'\D'), '');
    if (trimmed.length < 4) {
      onError(language.translate('cash_pin_too_short'));
      return false;
    }
    try {
      final result = await context.read<CashRepository>().verifyPosPin(
        trimmed,
        action: action,
      );
      if (result.ok) return true;
      if (result.retryAfter > 0) {
        onError(
          '${language.translate('cash_pin_locked')} ${result.retryAfter} ${language.translate('cash_pin_seconds')}',
        );
      } else {
        onError(language.translate('cash_pin_wrong'));
      }
      return false;
    } catch (_) {
      onError(language.translate('cash_pin_failed'));
      return false;
    }
  }

  Future<void> _qtyDown(_PosLine line) async {
    final weighed = _isWeighedUnit(line.product.unit);
    final remove = weighed || line.qty <= 1;
    final ok = await _confirmCartEdit(
      kind: remove ? 'remove' : 'qty_down',
      product: line.product,
      qtyBefore: line.qty,
      qtyAfter: remove ? 0 : line.qty - 1,
    );
    if (!ok || !mounted) return;
    setState(() {
      if (remove) {
        _lines.remove(line);
      } else {
        line.qty -= 1;
      }
    });
    _schedulePaykPrice();
  }

  Future<void> _showPinSetup() async {
    final language = context.read<LanguageCubit>();
    final pinController = TextEditingController();
    final repeatController = TextEditingController();
    try {
      await showDialog<void>(
        context: context,
        builder: (dlg) {
          var error = '';
          var busy = false;
          return Theme(
            data: LedgerButtons.modalOverlay(dlg),
            child: StatefulBuilder(
              builder: (context, setDialog) {
                final colors = context.colors;
                return AlertDialog(
                  title: Text(language.translate('cash_pin_setup_title')),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextField(
                        controller: pinController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 8,
                        decoration: InputDecoration(
                          labelText: language.translate('cash_pin_new'),
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: repeatController,
                        keyboardType: TextInputType.number,
                        obscureText: true,
                        maxLength: 8,
                        decoration: InputDecoration(
                          labelText: language.translate('cash_pin_repeat'),
                          counterText: '',
                        ),
                      ),
                      if (error.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          error,
                          style: TextStyle(
                            color: colors.accentRed,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dlg),
                      child: Text(language.translate('common_cancel')),
                    ),
                    ElevatedButton(
                      onPressed: busy
                          ? null
                          : () async {
                              final pin = pinController.text.replaceAll(
                                RegExp(r'\D'),
                                '',
                              );
                              final repeat = repeatController.text.replaceAll(
                                RegExp(r'\D'),
                                '',
                              );
                              if (pin.length < 4) {
                                setDialog(
                                  () => error = language.translate(
                                    'cash_pin_too_short',
                                  ),
                                );
                                return;
                              }
                              if (pin != repeat) {
                                setDialog(
                                  () => error = language.translate(
                                    'cash_pin_mismatch',
                                  ),
                                );
                                return;
                              }
                              setDialog(() => busy = true);
                              final messenger = ScaffoldMessenger.of(context);
                              final repo = context.read<CashRepository>();
                              try {
                                await repo.savePosPin(pin);
                                if (!mounted) return;
                                setState(() => _pinSet = true);
                                if (dlg.mounted) Navigator.pop(dlg);
                                messenger.showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      language.translate('cash_pin_saved'),
                                    ),
                                  ),
                                );
                              } catch (e) {
                                setDialog(() {
                                  busy = false;
                                  error = language.translateMessage(
                                    e.toString(),
                                  );
                                });
                              }
                            },
                      child: Text(language.translate('common_save')),
                    ),
                  ],
                );
              },
            ),
          );
        },
      );
    } finally {
      pinController.dispose();
      repeatController.dispose();
    }
  }

  double get _total => _priced.total;

  PosCartPrice get _priced => pricePosCart(
    lines: [
      for (final line in _lines)
        PosPriceLine(
          qty: line.qty,
          price: line.price,
          discountPercent: line.discountPercent,
        ),
    ],
    receiptDiscountPercent: _receiptDiscountPercent,
  );

  List<PosSaleLine> get _saleLines => [
    for (final line in _lines)
      PosSaleLine(
        productId: int.parse(line.product.id),
        qty: line.qty,
        price: line.price,
        discountPercent: line.discountPercent,
      ),
  ];

  bool get _cashierNeedsShift {
    final auth = context.read<AuthBloc>().state;
    if (auth is! AuthAuthenticated) return false;
    if (auth.role != UserRole.cashier) return false;
    final shift = widget.state.activeShift;
    return shift == null || !shift.isOpen;
  }

  void _addProduct(SaleProduct product, {double qty = 1}) {
    setState(() {
      _error = null;
      final index = _lines.indexWhere((l) => l.product.id == product.id);
      if (index >= 0) {
        _lines[index].qty += qty;
      } else {
        _lines.add(_PosLine(product: product, qty: qty, price: product.price));
      }
    });
    _scanController.clear();
    _scanFocus.requestFocus();
    _schedulePaykPrice();
  }

  Future<void> _pickProduct(SaleProduct product) async {
    if (_isWeighedUnit(product.unit)) {
      final qty = await _askWeight(product);
      if (qty == null || qty <= 0 || !mounted) return;
      _addProduct(product, qty: qty);
      return;
    }
    _addProduct(product);
  }

  Future<double?> _askWeight(SaleProduct product) async {
    final language = context.read<LanguageCubit>();
    final controller = TextEditingController();
    try {
      return await showDialog<double>(
        context: context,
        builder: (dlg) {
          return Theme(
            data: LedgerButtons.modalOverlay(dlg),
            child: AlertDialog(
              title: Text(language.translate('cash_pos_weight_title')),
              content: TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText:
                      '${language.translate('cash_pos_weight_qty')} (${product.unit})',
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dlg),
                  child: Text(language.translate('common_cancel')),
                ),
                ElevatedButton(
                  onPressed: () {
                    final value =
                        parseLocalizedNumber(context, controller.text) ??
                        double.tryParse(controller.text.replaceAll(',', '.'));
                    if (value == null || value <= 0) return;
                    Navigator.pop(dlg, value);
                  },
                  child: Text(language.translate('common_add')),
                ),
              ],
            ),
          );
        },
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _openCamera() async {
    if (_scanning) return;
    final code = await LedgerBarcodeScanner.open(context);
    if (code == null || !mounted) return;
    _scanController.text = code;
    await _handleScan();
  }

  Future<void> _handleScan() async {
    final code = _scanController.text.trim();
    if (code.isEmpty || _scanning) return;
    if (isPaykQrCode(code) && _loyaltyLink?.available == true) {
      _scanController.clear();
      await _identifyPayk(code);
      return;
    }
    setState(() {
      _scanning = true;
      _error = null;
    });
    final local = _products.where((p) {
      final needle = code.toLowerCase();
      return (p.barcode != null && p.barcode == code) ||
          (p.sku != null && p.sku == code) ||
          p.name.toLowerCase() == needle;
    });
    if (local.isNotEmpty) {
      await _pickProduct(local.first);
      if (mounted) setState(() => _scanning = false);
      return;
    }
    try {
      final found = await context
          .read<CashRepository>()
          .getSaleProductByBarcode(code);
      if (!mounted) return;
      await _pickProduct(found);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = context.read<LanguageCubit>().translate('cash_pos_not_found');
      });
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _checkout() async {
    final language = context.read<LanguageCubit>();
    if (_lines.isEmpty) {
      setState(() => _error = language.translate('cash_pos_empty_cart'));
      return;
    }
    if (_cashierNeedsShift) {
      setState(() => _error = language.translate('cash_pos_no_shift'));
      return;
    }
    if (_registerId == null || _registerId!.isEmpty) return;

    if (_paykPos != null) {
      if (_paykPricing || _paykPricedKey != _paykCartKey()) {
        setState(() => _error = language.translate('cash_payk_wait'));
        return;
      }
      if (!_paykAcked) {
        setState(() => _error = language.translate('loyalty_pos_changed'));
        return;
      }
      if (_couponCart.invalid || _payParts.invalid) {
        setState(() => _error = language.translate('cash_mixed_err_sum'));
        return;
      }
    }

    final parts = _payParts;
    double? cashPart;
    double? cashlessPart;
    if (_method == PaymentMethod.mixed) {
      cashPart = parseLocalizedNumber(context, _cashPartController.text);
      cashlessPart = parseLocalizedNumber(
        context,
        _cashlessPartController.text,
      );
      if (cashPart == null ||
          cashlessPart == null ||
          cashPart < 0 ||
          cashlessPart < 0 ||
          (cashPart + cashlessPart - parts.money).abs() > 0.01) {
        setState(() => _error = language.translate('cash_mixed_err_sum'));
        return;
      }
    }

    if (_method == PaymentMethod.cash && parts.cash > 0) {
      final proceed = await _confirmCashChange(language, parts.cash);
      if (proceed != true) return;
      if (!mounted) return;
    }

    setState(() => _submitting = true);
    try {
      String? pin;
      final needsPermit =
          (_receiptDiscountPercent ?? 0) > 0 ||
          _lines.any(
            (line) =>
                (line.discountPercent ?? 0) > 0 ||
                line.price + 0.001 < line.product.price,
          );
      if (needsPermit && _pinNeeded) {
        pin = await _askSalePin(language);
        if (pin == null) {
          if (mounted) setState(() => _submitting = false);
          return;
        }
      }
      if (!mounted) return;
      final registerId = int.parse(_registerId!);
      final paykInput = _paykPos == null
          ? null
          : PosLoyaltyInput(
              previewId: _paykPos!.preview.id,
              expectedCash: parts.cash,
              expectedCoupon: _couponCart.coupon,
              expectedPayk: parts.payk,
            );
      final receipt = await context.read<PosDocumentsRepository>().sell(
        registerId: registerId,
        lines: _saleLines,
        paymentMethod: _method.apiValue,
        expectedTotal: parts.total,
        cashAmount: cashPart,
        bankId: _method == PaymentMethod.cash
            ? null
            : int.tryParse(_bankId ?? ''),
        receiptDiscountPercent: _receiptDiscountPercent,
        heldId: _heldId,
        pin: pin,
        loyalty: paykInput,
        requestId: newDocumentKey(),
      );
      if (!mounted) return;
      context.read<CashBloc>().add(const LoadCashData());
      _paykDebounce?.cancel();
      _paykPoll?.dispose();
      _paykPoll = null;
      _gotController.clear();
      _cashPartController.clear();
      _cashlessPartController.clear();
      setState(() {
        _lines.clear();
        _heldId = null;
        _receiptDiscountPercent = null;
        _paykPos = null;
        _paykSeen = null;
        _paykAcked = true;
        _paykPricedKey = null;
        _paykError = null;
        _error = null;
        _submitting = false;
      });
      _loadHeld();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            language.translate(
              'cash_pos_sale_done',
              params: {'no': receipt.receiptNo ?? receipt.id},
            ),
          ),
          backgroundColor: context.colors.accentGreen,
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = language.resolveMessage(error.toString());
      });
      if (_paykPos != null) _refreshPaykPreview();
    }
  }

  Future<String?> _askSalePin(LanguageCubit language) {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('cash_pos_pin_for_discount')),
        content: TextField(
          controller: controller,
          obscureText: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            labelText: language.translate('cash_pin_title'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dlg, controller.text.trim()),
            child: Text(language.translate('cash_pin_confirm')),
          ),
        ],
      ),
    ).whenComplete(() => controller.dispose());
  }

  Future<void> _loadHeld() async {
    final registerId = int.tryParse(_registerId ?? '');
    if (registerId == null) return;
    try {
      final carts = await context.read<PosDocumentsRepository>().heldCarts(
        registerId: registerId,
      );
      if (!mounted) return;
      setState(() => _heldCount = carts.length);
    } catch (_) {
    } finally {
      _paykPollInFlight = false;
    }
  }

  Future<void> _hold() async {
    final language = context.read<LanguageCubit>();
    if (_lines.isEmpty || _registerId == null) {
      setState(() => _error = language.translate('cash_pos_empty_cart'));
      return;
    }
    final label = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('cash_pos_hold')),
        content: TextField(
          controller: label,
          decoration: InputDecoration(
            labelText: language.translate('cash_pos_held_label'),
          ),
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
    );
    if (ok != true || !mounted) {
      Future<void>.delayed(const Duration(milliseconds: 350), label.dispose);
      return;
    }
    final registerId = int.tryParse(_registerId ?? '');
    if (registerId == null) {
      Future<void>.delayed(const Duration(milliseconds: 350), label.dispose);
      return;
    }
    try {
      await context.read<PosDocumentsRepository>().holdCart(
        registerId: registerId,
        label: label.text,
        lines: _saleLines,
        receiptDiscountPercent: _receiptDiscountPercent,
      );
      if (!mounted) return;
      _paykDebounce?.cancel();
      _paykPoll?.dispose();
      _paykPoll = null;
      if (_paykPos != null && _paykPos!.preview.isOpen) {
        _loyaltyRepo?.cancelPreview(_paykPos!.preview.id).catchError((_) {});
      }
      _gotController.clear();
      _cashPartController.clear();
      _cashlessPartController.clear();
      setState(() {
        _lines.clear();
        _heldId = null;
        _receiptDiscountPercent = null;
        _paykPos = null;
        _paykSeen = null;
        _paykAcked = true;
        _paykPricedKey = null;
        _paykError = null;
        _error = null;
      });
      await _loadHeld();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('cash_pos_held_saved'))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = language.resolveMessage(error.toString()));
    }
    Future<void>.delayed(const Duration(milliseconds: 350), label.dispose);
  }

  Future<void> _openHeld() async {
    final language = context.read<LanguageCubit>();
    final registerId = int.tryParse(_registerId ?? '');
    if (registerId == null) return;
    List<HeldCart> carts = const [];
    try {
      carts = await context.read<PosDocumentsRepository>().heldCarts(
        registerId: registerId,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = language.resolveMessage(error.toString()));
      return;
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (sheet) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            language.translate('cash_pos_held'),
            style: context.textStyles.h2Sans,
          ),
          if (carts.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(language.translate('cash_pos_held_empty')),
            ),
          for (final cart in carts)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                cart.label?.isNotEmpty == true
                    ? cart.label!
                    : language.translate('cash_pos_held'),
              ),
              subtitle: Text(
                '${cart.lines.length} · ${formatLocalizedNumber(context, cart.total, minimumFractionDigits: 2, maximumFractionDigits: 2)}',
              ),
              trailing: IconButton(
                onPressed: () async {
                  String? pin;
                  if (_pinNeeded) {
                    pin = await _askSalePin(language);
                    if (pin == null || pin.isEmpty) return;
                  }
                  if (!mounted) return;
                  try {
                    await context.read<PosDocumentsRepository>().archiveHeld(
                      cart.id,
                      pin: pin,
                    );
                    if (sheet.mounted) Navigator.pop(sheet);
                    await _loadHeld();
                  } catch (error) {
                    if (!mounted) return;
                    setState(
                      () => _error = language.resolveMessage(error.toString()),
                    );
                  }
                },
                icon: const Icon(TablerIcons.trash),
              ),
              onTap: () async {
                try {
                  final restored = await context
                      .read<PosDocumentsRepository>()
                      .restoreHeld(cart.id);
                  if (!mounted) return;
                  _applyHeld(restored);
                  if (sheet.mounted) Navigator.pop(sheet);
                } catch (error) {
                  if (!mounted) return;
                  setState(
                    () => _error = language.resolveMessage(error.toString()),
                  );
                }
              },
            ),
        ],
      ),
    );
  }

  void _applyHeld(HeldCart cart) {
    final byId = {for (final product in cart.products) product.id: product};
    final lines = <_PosLine>[];
    for (final raw in cart.lines) {
      final product = byId['${raw['product_id']}'];
      if (product == null) continue;
      final discount = raw['discount'];
      double? percent;
      if (discount is Map && discount['percent'] != null) {
        percent = double.tryParse('${discount['percent']}');
      }
      lines.add(
        _PosLine(
          product: product,
          qty: double.tryParse('${raw['qty']}') ?? 1,
          price: double.tryParse('${raw['price']}') ?? product.price,
          discountPercent: percent,
        ),
      );
    }
    final receipt = cart.receiptDiscount;
    setState(() {
      _lines
        ..clear()
        ..addAll(lines);
      _heldId = cart.id;
      _receiptDiscountPercent = receipt == null
          ? null
          : double.tryParse('${receipt['percent']}');
      _error = null;
    });
    _loadHeld();
    _schedulePaykPrice();
  }

  Future<void> _askLineDiscount(_PosLine line) async {
    final language = context.read<LanguageCubit>();
    final controller = TextEditingController(
      text: line.discountPercent?.toString() ?? '',
    );
    final value = await showDialog<double?>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('cash_pos_discount')),
        content: TextField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: language.translate('cash_pos_discount'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, null),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () {
              final raw = controller.text.trim();
              final parsed = raw.isEmpty
                  ? 0.0
                  : double.tryParse(raw.replaceAll(',', '.'));
              Navigator.pop(dlg, parsed);
            },
            child: Text(language.translate('common_save')),
          ),
        ],
      ),
    );
    Future<void>.delayed(const Duration(milliseconds: 350), controller.dispose);
    if (!mounted || value == null) return;
    setState(() {
      line.discountPercent = value <= 0 || value > 100 ? null : value;
    });
    _schedulePaykPrice();
  }

  Future<void> _cashMove(String direction) async {
    final language = context.read<LanguageCubit>();
    if (_registerId == null) return;
    final amount = TextEditingController();
    final comment = TextEditingController();
    final pin = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(
          language.translate(
            direction == 'in' ? 'cash_pos_cash_in' : 'cash_pos_cash_out',
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: language.translate('amount'),
              ),
            ),
            TextField(
              controller: comment,
              decoration: InputDecoration(
                labelText: language.translate('cash_pos_move_comment'),
              ),
            ),
            if (_pinNeeded)
              TextField(
                controller: pin,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: language.translate('cash_pin_title'),
                ),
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
    );
    final sum = double.tryParse(amount.text.replaceAll(',', '.'));
    final note = comment.text.trim();
    final pinText = pin.text.trim();
    amount.dispose();
    comment.dispose();
    pin.dispose();
    if (ok != true || sum == null || sum <= 0 || note.length < 2 || !mounted) {
      return;
    }
    try {
      await context.read<PosDocumentsRepository>().cashMove(
        registerId: int.parse(_registerId!),
        direction: direction,
        amount: sum,
        comment: note,
        pin: pinText.isEmpty ? null : pinText,
        requestId: newDocumentKey(),
      );
      if (!mounted) return;
      context.read<CashBloc>().add(const LoadCashData());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('cash_pos_move_done'))),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = language.resolveMessage(error.toString()));
    }
  }

  Future<bool?> _confirmCashChange(LanguageCubit language, double dueCash) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    _gotController.text = dueCash.toStringAsFixed(2);
    return showDialog<bool>(
      context: context,
      builder: (dlg) {
        return Theme(
          data: LedgerButtons.modalOverlay(dlg),
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: Text(language.translate('cash_pos_change_title')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  formatLocalizedNumber(context, dueCash),
                  style: textStyles.displayMono.copyWith(fontSize: 22),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _gotController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: textStyles.bodyMono,
                  decoration: InputDecoration(
                    labelText: language.translate('cash_pos_change_got'),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dlg, false),
                child: Text(language.translate('common_cancel')),
              ),
              ElevatedButton(
                onPressed: () {
                  final got =
                      double.tryParse(
                        _gotController.text.replaceAll(',', '.'),
                      ) ??
                      dueCash;
                  final change = got - dueCash;
                  Navigator.pop(dlg, true);
                  if (change > 0 && mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${language.translate('cash_pos_change_due')}: ${formatLocalizedNumber(context, change)}',
                        ),
                        backgroundColor: colors.brand,
                      ),
                    );
                  }
                },
                child: Text(language.translate('cash_pos_checkout')),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPaymentChip(BuildContext context, PaymentMethod method) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.read<LanguageCubit>();
    final isSelected = _method == method;
    final selectedColor = switch (method) {
      PaymentMethod.alif => colors.accentGreen,
      PaymentMethod.dushanbeCity => const Color(0xFFFF6B22),
      _ => colors.brand,
    };

    final label = language.translate(method.labelKey);
    return Tooltip(
      message: label,
      child: ChoiceChip(
        label: paymentChipLabel(label, method),
        selected: isSelected,
        selectedColor: selectedColor,
        backgroundColor: colors.surface,
        checkmarkColor: colors.onBrand,
        labelStyle: textStyles.captionSans.copyWith(
          color: isSelected ? colors.onBrand : colors.textPrimary,
          fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
        ),
        side: BorderSide(color: isSelected ? selectedColor : colors.border),
        onSelected: (selected) {
          if (!selected) return;
          setState(() {
            _method = method;
            _bankId = _defaultBankIdFor(method, _banks);
          });
          _schedulePaykPrice();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final registers = widget.state.registers;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24 + kLiquidNavClearance),
      children: [
        if (_cashierNeedsShift)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.accentAmber.withValues(alpha: 0.5),
              ),
            ),
            child: Text(
              language.translate('cash_pos_no_shift'),
              style: textStyles.captionSans.copyWith(color: colors.accentAmber),
            ),
          ),
        if (registers.length > 1) ...[
          const SizedBox(height: 10),
          ExpansibleWidget<String>.selection(
            cardPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            title: Text(
              registers
                  .firstWhere(
                    (r) => r.id == _registerId,
                    orElse: () => registers.first,
                  )
                  .name,
              style: textStyles.bodySans,
            ),
            items: registers.map((r) => r.id).toList(),
            selectedValue: _registerId,
            itemLabelBuilder: (id) => registers
                .firstWhere((r) => r.id == id, orElse: () => registers.first)
                .name,
            onSelected: (id) {
              if (id == _registerId) return;
              _dropPayk(cancelServer: true);
              setState(() => _registerId = id);
              _loadHeld();
              _loadLoyaltyLink();
            },
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _scanController,
          focusNode: _scanFocus,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _handleScan(),
          decoration: InputDecoration(
            labelText: language.translate('cash_pos_scan_hint'),
            prefixIcon: Icon(
              TablerIcons.barcode,
              size: LedgerIconSize.lg,
              color: colors.brand,
            ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 96,
              minHeight: 48,
            ),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: language.translate('scan_barcode_title'),
                  onPressed: _scanning ? null : _openCamera,
                  icon: Icon(
                    TablerIcons.camera,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                ),
                IconButton(
                  onPressed: _scanning ? null : _handleScan,
                  icon: _scanning
                      ? SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: colors.brand,
                          ),
                        )
                      : Icon(
                          TablerIcons.search,
                          size: LedgerIconSize.lg,
                          color: colors.brand,
                        ),
                ),
              ],
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(
            _error!,
            style: textStyles.captionSans.copyWith(color: colors.accentRed),
          ),
        ],
        const SizedBox(height: 12),
        if (!_loadingProducts &&
            _products.any(
              (p) => (p.barcode == null || p.barcode!.isEmpty),
            )) ...[
          Text(
            language.translate('cash_quick_title'),
            style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            language.translate('cash_quick_hint'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in _products.where(
                (item) => item.barcode == null || item.barcode!.isEmpty,
              ))
                Material(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    onTap: () => _pickProduct(p),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      width: 148,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (p.imageUrl != null && p.imageUrl!.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.network(
                                  ApiClient().mediaUrl(p.imageUrl),
                                  height: 64,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  cacheWidth: thumbCacheExtent(context, 148),
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            ),
                          Text(
                            p.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: textStyles.captionSans.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            formatLocalizedNumber(context, p.price),
                            style: textStyles.bodyMono.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        if (_loadingProducts)
          const CashPosShimmer(catalogOnly: true)
        else
          ListenableBuilder(
            listenable: _scanController,
            builder: (context, _) {
              final query = _scanController.text.trim().toLowerCase();
              final filtered = query.isEmpty
                  ? _products.take(12).toList()
                  : _products
                        .where((p) {
                          return p.name.toLowerCase().contains(query) ||
                              (p.sku?.toLowerCase().contains(query) ?? false) ||
                              (p.barcode?.toLowerCase().contains(query) ??
                                  false);
                        })
                        .take(12)
                        .toList();
              return Column(
                children: [
                  for (final p in filtered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          onTap: () => _pickProduct(p),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colors.border),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        p.name,
                                        style: textStyles.bodySans.copyWith(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                        ),
                                      ),
                                      Text(
                                        '${formatLocalizedNumber(context, p.price)} • ${formatLocalizedNumber(context, p.stockQty)} ${p.unit}',
                                        style: textStyles.captionSans.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Icon(
                                  TablerIcons.plus,
                                  color: colors.brand,
                                  size: 18,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        const SizedBox(height: 8),
        Text(
          language.translate('cash_pos_cart'),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        if (_lines.isEmpty)
          LedgerCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
            child: Row(
              children: [
                Icon(
                  TablerIcons.shopping_cart,
                  size: LedgerIconSize.lg,
                  color: colors.textTooltip,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    language.translate('cash_pos_empty_cart'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.border),
            ),
            child: Column(
              children: [
                for (var i = 0; i < _lines.length; i++) ...[
                  Row(
                    children: [
                      if (_lines[i].product.imageUrl case final url?
                          when url.isNotEmpty) ...[
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            ApiClient().mediaUrl(url),
                            width: 44,
                            height: 44,
                            cacheWidth: thumbCacheExtent(context, 44),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const SizedBox.shrink(),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: Text(
                          _lines[i].product.name,
                          style: textStyles.bodySans.copyWith(fontSize: 14),
                        ),
                      ),
                      IconButton(
                        tooltip: language.translate('cash_pos_discount'),
                        onPressed: () => _askLineDiscount(_lines[i]),
                        icon: Icon(
                          TablerIcons.percentage,
                          size: 16,
                          color: _lines[i].discountPercent == null
                              ? colors.textSecondary
                              : colors.brand,
                        ),
                      ),
                      IconButton(
                        onPressed: () => _qtyDown(_lines[i]),
                        icon: Icon(
                          TablerIcons.minus,
                          size: 16,
                          color: colors.textSecondary,
                        ),
                      ),
                      Text(
                        formatLocalizedNumber(
                          context,
                          _lines[i].qty,
                          minimumFractionDigits: 0,
                          maximumFractionDigits: 3,
                        ),
                        style: textStyles.bodyMono.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      IconButton(
                        onPressed: _isWeighedUnit(_lines[i].product.unit)
                            ? null
                            : () {
                                setState(() => _lines[i].qty += 1);
                                _schedulePaykPrice();
                              },
                        icon: Icon(
                          TablerIcons.plus,
                          size: 16,
                          color: colors.brand,
                        ),
                      ),
                      SizedBox(
                        width: 72,
                        child: Text(
                          formatLocalizedNumber(context, _priced.lineAmount(i)),
                          style: textStyles.bodyMono.copyWith(fontSize: 13),
                          textAlign: TextAlign.end,
                        ),
                      ),
                    ],
                  ),
                ],
                const Divider(height: 16),
                Row(
                  children: [
                    Text(
                      language.translate('amount'),
                      style: textStyles.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      formatLocalizedNumber(context, _total),
                      style: textStyles.h1Mono.copyWith(fontSize: 20),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        TextField(
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: language.translate('cash_pos_receipt_discount'),
          ),
          onChanged: (value) {
            final parsed = double.tryParse(value.replaceAll(',', '.'));
            setState(() {
              _receiptDiscountPercent = parsed == null || parsed <= 0
                  ? null
                  : parsed.clamp(0, 100).toDouble();
            });
            _schedulePaykPrice();
          },
        ),
        const SizedBox(height: 12),
        Text(
          language.translate('cash_payment_method'),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final method in PaymentMethod.inputValues)
              _buildPaymentChip(context, method),
          ],
        ),
        if (_method == PaymentMethod.mixed) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _cashPartController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: textStyles.bodyMono,
                  decoration: InputDecoration(
                    labelText: language.translate('cash_mixed_cash'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _cashlessPartController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: textStyles.bodyMono,
                  onChanged: (_) => _schedulePaykPrice(),
                  decoration: InputDecoration(
                    labelText: language.translate('cash_mixed_cashless'),
                  ),
                ),
              ),
            ],
          ),
        ],
        if (_method != PaymentMethod.cash && _banks.isNotEmpty) ...[
          const SizedBox(height: 12),
          ExpansibleWidget<String>.selection(
            cardPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            title: _bankId == null
                ? Text(
                    language.translate('cash_bank_optional'),
                    style: textStyles.bodySans,
                  )
                : BankNameLabel(
                    name: _banks
                        .firstWhere(
                          (b) => b.id == _bankId,
                          orElse: () =>
                              BankAccount(id: _bankId!, bankName: _bankId!),
                        )
                        .bankName,
                    style: textStyles.bodySans,
                  ),
            items: _banks.map((b) => b.id).toList(),
            selectedValue: _bankId,
            itemLabelBuilder: (id) => _banks
                .firstWhere(
                  (b) => b.id == id,
                  orElse: () => BankAccount(id: id, bankName: id),
                )
                .bankName,
            itemLeadingBuilder: (id) {
              final name = _banks
                  .firstWhere(
                    (b) => b.id == id,
                    orElse: () => BankAccount(id: id, bankName: id),
                  )
                  .bankName;
              final logo = bankLogoKeyForName(name);
              if (logo == null) return null;
              return BankLogo(logo: logo, height: 18);
            },
            onSelected: (id) => setState(() => _bankId = id),
          ),
        ],
        if (_loyaltyLink?.terminalId != null) ...[
          const SizedBox(height: 12),
          _buildPaykCard(context, language),
        ],
        const SizedBox(height: 16),
        if (!widget.isViewer)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_canOfferCode(context))
                OutlinedButton.icon(
                  onPressed: _submitting
                      ? null
                      : () => showOfferCodeSheet(context),
                  icon: const Icon(TablerIcons.tag, size: LedgerIconSize.md),
                  label: Text(language.translate('loyalty_offer_code_btn')),
                ),
              OutlinedButton.icon(
                onPressed: _submitting ? null : _hold,
                icon: const Icon(TablerIcons.clock, size: LedgerIconSize.md),
                label: Text(language.translate('cash_pos_hold')),
              ),
              OutlinedButton.icon(
                onPressed: _submitting ? null : _openHeld,
                icon: const Icon(
                  TablerIcons.clock_hour_4,
                  size: LedgerIconSize.md,
                ),
                label: Text(
                  _heldCount == 0
                      ? language.translate('cash_pos_held')
                      : '${language.translate('cash_pos_held')} ($_heldCount)',
                ),
              ),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _cashMove('in'),
                icon: Icon(
                  TablerIcons.arrow_down_left,
                  size: LedgerIconSize.md,
                  color: colors.accentGreen,
                ),
                label: Text(language.translate('cash_pos_cash_in')),
              ),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _cashMove('out'),
                icon: Icon(
                  TablerIcons.arrow_up_right,
                  size: LedgerIconSize.md,
                  color: colors.accentRed,
                ),
                label: Text(language.translate('cash_pos_cash_out')),
              ),
            ],
          ),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: widget.isViewer || _submitting ? null : _checkout,
            child: _submitting
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.surface,
                    ),
                  )
                : Text(language.translate('cash_pos_checkout')),
          ),
        ),
        if (_isPosAdmin) ...[
          const SizedBox(height: 16),
          Container(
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
                    Icon(TablerIcons.key, size: 18, color: colors.brand),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        language.translate('cash_pin_setup_title'),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      language.translate(
                        _pinSet ? 'cash_pin_is_set' : 'cash_pin_not_set',
                      ),
                      style: textStyles.captionSans.copyWith(
                        color: _pinSet
                            ? colors.accentGreen
                            : colors.accentAmber,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  language.translate('cash_pin_setup_desc'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: _showPinSetup,
                  child: Text(language.translate('cash_pin_change')),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  bool _canOfferCode(BuildContext context) {
    final perms = context.read<PermissionsCubit>().state.data;
    if (perms != null) {
      return perms.isDirector || perms.can('loyalty', PermAction.create);
    }
    final auth = context.read<AuthBloc>().state;
    if (auth is! AuthAuthenticated) return false;
    return auth.role.canManage(AppCapability.loyalty) ||
        auth.role == UserRole.cashier;
  }

  Widget _buildPaykCard(BuildContext context, LanguageCubit language) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final link = _loyaltyLink;
    final pos = _paykPos;
    final preview = pos?.preview;
    final member = pos?.member;
    final parts = _payParts;

    String money(double v) => formatLocalizedNumber(
      context,
      v,
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(TablerIcons.award, size: 18, color: colors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  language.translate('cash_payk_title'),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (pos != null)
                TextButton(
                  onPressed: _submitting
                      ? null
                      : () => _dropPayk(cancelServer: true),
                  child: Text(language.translate('cash_payk_remove')),
                ),
            ],
          ),
          if (link?.programOff == true)
            Text(
              language.translate('loyalty_pos_off'),
              style: textStyles.captionSans.copyWith(color: colors.accentAmber),
            )
          else if (pos == null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _paykCodeController,
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: language.translate('loyalty_pos_code'),
                    ),
                    onSubmitted: _identifyPayk,
                  ),
                ),
                IconButton(
                  onPressed: _paykIdentifying ? null : _scanPaykClient,
                  icon: const Icon(TablerIcons.scan, size: LedgerIconSize.lg),
                ),
                ElevatedButton(
                  onPressed: _paykIdentifying
                      ? null
                      : () => _identifyPayk(_paykCodeController.text),
                  child: Text(language.translate('loyalty_pos_identify')),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 4),
            Text(
              '${member!.name} · ${member.phone} · ${loyaltyStatusLabel(language, member.status)}',
              style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              '${language.translate('loyalty_balance')}: ${money(member.balance)}',
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            ),
            if (_paykPricing)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: LinearProgressIndicator(),
              )
            else if (preview != null && preview.priced) ...[
              const SizedBox(height: 6),
              if (_couponCart.couponCents > 0)
                Text(
                  '${language.translate('loyalty_pos_coupon')}: −${money(_couponCart.coupon)}',
                  style: textStyles.captionSans.copyWith(
                    color: colors.accentGreen,
                  ),
                ),
              if (parts.paykCents > 0)
                Text(
                  '${language.translate('loyalty_pos_payk')}: −${money(parts.payk)}',
                  style: textStyles.captionSans.copyWith(color: colors.brand),
                ),
              Text(
                '${language.translate('cash_payk_money_due')}: ${money(parts.money)} · ${language.translate('loyalty_pos_earn')}: +${money(preview.earn)}',
                style: textStyles.bodyMono.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                language.translate(
                  preview.clientConfirmed
                      ? 'loyalty_pos_confirmed'
                      : 'loyalty_pos_wait',
                ),
                style: textStyles.captionSans.copyWith(
                  color: preview.clientConfirmed
                      ? colors.accentGreen
                      : colors.textSecondary,
                ),
              ),
              if (!_paykAcked) ...[
                const SizedBox(height: 6),
                Text(
                  language.translate('loyalty_pos_changed'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.accentAmber,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() {
                      _paykSeen = _seenOfPreview(preview);
                      _paykAcked = true;
                    }),
                    child: Text(language.translate('loyalty_pos_ack')),
                  ),
                ),
              ],
              if (preview.canSuggestRound)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton(
                    onPressed: preview.roundSuggested
                        ? null
                        : _suggestPaykRound,
                    child: Text(
                      preview.roundSuggested
                          ? language.translate('loyalty_pos_round_sent')
                          : language.translate(
                              'loyalty_pos_suggest_round',
                              params: {
                                'burn': money(preview.roundBurn!),
                                'cash': money(preview.roundCash!),
                              },
                            ),
                    ),
                  ),
                ),
            ],
          ],
          if (_paykError != null) ...[
            const SizedBox(height: 6),
            Text(
              language.resolveMessage(_paykError!),
              style: textStyles.captionSans.copyWith(color: colors.accentRed),
            ),
          ],
        ],
      ),
    );
  }
}
