import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_care_sections.dart';
import 'loyalty_format.dart';

/// Редактор параметров программы «ПАЙК» (включая welcome_bonus, keep_cashback,
/// round_step, referral.first_purchase_bonus/min, ставки, пороги, code_digits,
/// день рождения и историю версий с откатом).
class LoyaltyConfigEditorSection extends StatefulWidget {
  const LoyaltyConfigEditorSection({
    super.key,
    required this.state,
    required this.canEdit,
    required this.onSaved,
  });

  final LoyaltyProgramState state;
  final bool canEdit;
  final VoidCallback onSaved;

  @override
  State<LoyaltyConfigEditorSection> createState() =>
      _LoyaltyConfigEditorSectionState();
}

class _LoyaltyConfigEditorSectionState
    extends State<LoyaltyConfigEditorSection> {
  final _welcomeBonus = TextEditingController();
  final _roundStep = TextEditingController();
  final _burnMin = TextEditingController();
  final _refFirstBonus = TextEditingController();
  final _refFirstMin = TextEditingController();
  final _refMonths = TextEditingController();
  final _codeDigits = TextEditingController();
  final _qrTtl = TextEditingController();
  final _holdDays = TextEditingController();
  final _expiryMonths = TextEditingController();
  final _returnDays = TextEditingController();
  final _wholesaleThreshold = TextEditingController();
  final _lateDays = TextEditingController();
  final _costGuardPct = TextEditingController();
  final _dobBonus = TextEditingController();
  final _note = TextEditingController();
  late List<TextEditingController> _thresholds;
  late List<TextEditingController> _earnSm;
  late List<TextEditingController> _earnCl;
  late List<TextEditingController> _earnRs;
  late List<TextEditingController> _burnCapSm;
  late List<TextEditingController> _burnCapCl;
  late List<TextEditingController> _burnCapRs;
  late Map<String, TextEditingController> _margin;
  late Map<String, TextEditingController> _birthdayMin;

  var _keepCashback = true;
  var _coinEnabled = true;
  var _birthdayEnabled = true;
  var _busy = false;
  String? _error;

  static const _defaultEarnRs = ['0.07', '0.10', '0.15', '0.20', '0.25'];
  static const _defaultBurnCapRs = ['0.10', '0.15', '0.20', '0.25', '0.30'];
  static const _defaultMargin = {'SM': '0.17', 'CL': '0.37', 'RS': '0.60'};
  static const _defaultBirthdayMin = {'SM': '10', 'CL': '5', 'RS': '5'};

  @override
  void initState() {
    super.initState();
    _thresholds = List.generate(4, (_) => TextEditingController());
    _earnSm = List.generate(5, (_) => TextEditingController());
    _earnCl = List.generate(5, (_) => TextEditingController());
    _earnRs = List.generate(5, (_) => TextEditingController());
    _burnCapSm = List.generate(5, (_) => TextEditingController());
    _burnCapCl = List.generate(5, (_) => TextEditingController());
    _burnCapRs = List.generate(5, (_) => TextEditingController());
    _margin = {for (final f in kLoyaltyFormats) f: TextEditingController()};
    _birthdayMin = {
      for (final f in kLoyaltyFormats) f: TextEditingController(),
    };
    _syncFromConfig(widget.state.config);
  }

  @override
  void didUpdateWidget(covariant LoyaltyConfigEditorSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.configVersionId != widget.state.configVersionId) {
      _syncFromConfig(widget.state.config);
    }
  }

  void _syncFromConfig(Map<String, dynamic> cfg) {
    final burn = jsonMap(cfg['burn']);
    final ref = jsonMap(cfg['referral']);
    final coin = jsonMap(cfg['coin_rounding']);
    final bd = jsonMap(cfg['birthday']);
    final bdMin = jsonMap(bd['min_bill_x']);
    final margin = jsonMap(cfg['margin']);
    final rates = jsonMap(cfg['rates']);
    final earn = jsonMap(rates['earn']);
    final burnCap = jsonMap(rates['burn_cap']);

    _welcomeBonus.text = '${cfg['welcome_bonus'] ?? '100'}';
    _keepCashback = burn['keep_cashback'] != false;
    _roundStep.text = '${burn['round_step'] ?? '10'}';
    _burnMin.text = '${burn['min'] ?? '5'}';
    _refFirstBonus.text = '${ref['first_purchase_bonus'] ?? '0'}';
    _refFirstMin.text = '${ref['first_purchase_min'] ?? '0'}';
    _refMonths.text = '${ref['months'] ?? 12}';
    _codeDigits.text = '${cfg['code_digits'] ?? 6}';
    _qrTtl.text = '${cfg['qr_ttl_seconds'] ?? 300}';
    _holdDays.text = '${cfg['hold_days'] ?? 14}';
    _expiryMonths.text = '${cfg['expiry_months'] ?? 6}';
    _returnDays.text = '${cfg['return_window_days'] ?? 14}';
    _wholesaleThreshold.text = '${cfg['wholesale_threshold'] ?? '0'}';
    _lateDays.text = '${cfg['late_accrual_days'] ?? 3}';
    _costGuardPct.text = '${cfg['cost_guard_pct'] ?? '0.08'}';
    _coinEnabled = coin['enabled'] != false;
    _birthdayEnabled = bd['enabled'] != false;
    _dobBonus.text = '${bd['dob_bonus'] ?? '0'}';

    void fill(
      List<TextEditingController> ctrls,
      dynamic raw, {
      List<String> fallback = const [],
    }) {
      final list = raw is List && raw.isNotEmpty ? raw : fallback;
      for (var i = 0; i < ctrls.length; i++) {
        ctrls[i].text = i < list.length ? '${list[i]}' : '0';
      }
    }

    fill(_thresholds, cfg['thresholds']);
    fill(_earnSm, earn['SM']);
    fill(_earnCl, earn['CL']);
    fill(_earnRs, earn['RS'], fallback: _defaultEarnRs);
    fill(_burnCapSm, burnCap['SM']);
    fill(_burnCapCl, burnCap['CL']);
    fill(_burnCapRs, burnCap['RS'], fallback: _defaultBurnCapRs);
    for (final f in kLoyaltyFormats) {
      _margin[f]!.text = '${margin[f] ?? _defaultMargin[f] ?? '0'}';
      _birthdayMin[f]!.text = '${bdMin[f] ?? _defaultBirthdayMin[f] ?? '5'}';
    }
  }

  @override
  void dispose() {
    for (final c in [
      _welcomeBonus,
      _roundStep,
      _burnMin,
      _refFirstBonus,
      _refFirstMin,
      _refMonths,
      _codeDigits,
      _qrTtl,
      _holdDays,
      _expiryMonths,
      _returnDays,
      _wholesaleThreshold,
      _lateDays,
      _costGuardPct,
      _dobBonus,
      _note,
      ..._thresholds,
      ..._earnSm,
      ..._earnCl,
      ..._earnRs,
      ..._burnCapSm,
      ..._burnCapCl,
      ..._burnCapRs,
      ..._margin.values,
      ..._birthdayMin.values,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String _cleanNum(TextEditingController c, String fallback) {
    final v = c.text.trim().replaceAll(',', '.');
    return v.isEmpty ? fallback : v;
  }

  Future<void> _save() async {
    final language = context.read<LanguageCubit>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final base = Map<String, dynamic>.from(widget.state.config);
      final burn = jsonMap(base['burn']);
      final ref = jsonMap(base['referral']);
      final coin = jsonMap(base['coin_rounding']);
      final bd = jsonMap(base['birthday']);
      final rates = jsonMap(base['rates']);
      final earn = jsonMap(rates['earn']);
      final burnCap = jsonMap(rates['burn_cap']);

      base['welcome_bonus'] = _cleanNum(_welcomeBonus, '0');
      base['burn'] = {
        ...burn,
        'min': _cleanNum(_burnMin, '5'),
        'keep_cashback': _keepCashback,
        'round_step': _cleanNum(_roundStep, '10'),
      };
      base['referral'] = {
        ...ref,
        'months': int.tryParse(_refMonths.text.trim()) ?? 12,
        'first_purchase_bonus': _cleanNum(_refFirstBonus, '0'),
        'first_purchase_min': _cleanNum(_refFirstMin, '0'),
      };
      base['code_digits'] = int.tryParse(_codeDigits.text.trim()) ?? 6;
      base['qr_ttl_seconds'] = int.tryParse(_qrTtl.text.trim()) ?? 300;
      base['hold_days'] = int.tryParse(_holdDays.text.trim()) ?? 14;
      base['expiry_months'] = int.tryParse(_expiryMonths.text.trim()) ?? 6;
      base['return_window_days'] = int.tryParse(_returnDays.text.trim()) ?? 14;
      base['wholesale_threshold'] = _cleanNum(_wholesaleThreshold, '0');
      base['late_accrual_days'] = int.tryParse(_lateDays.text.trim()) ?? 3;
      base['cost_guard_pct'] = _cleanNum(_costGuardPct, '0.08');
      base['margin'] = {
        ...jsonMap(base['margin']),
        for (final f in kLoyaltyFormats)
          f: _cleanNum(_margin[f]!, _defaultMargin[f] ?? '0'),
      };
      base['coin_rounding'] = {...coin, 'enabled': _coinEnabled};
      base['birthday'] = {
        ...bd,
        'enabled': _birthdayEnabled,
        'dob_bonus': _cleanNum(_dobBonus, '0'),
        'min_bill_x': {
          ...jsonMap(bd['min_bill_x']),
          for (final f in kLoyaltyFormats)
            f: _cleanNum(_birthdayMin[f]!, _defaultBirthdayMin[f] ?? '5'),
        },
      };
      base['thresholds'] = [for (final c in _thresholds) _cleanNum(c, '0')];
      base['rates'] = {
        ...rates,
        'earn': {
          ...earn,
          'SM': [for (final c in _earnSm) _cleanNum(c, '0')],
          'CL': [for (final c in _earnCl) _cleanNum(c, '0')],
          'RS': [for (final c in _earnRs) _cleanNum(c, '0')],
        },
        'burn_cap': {
          ...burnCap,
          'SM': [for (final c in _burnCapSm) _cleanNum(c, '0')],
          'CL': [for (final c in _burnCapCl) _cleanNum(c, '0')],
          'RS': [for (final c in _burnCapRs) _cleanNum(c, '0')],
        },
      };

      await context.read<LoyaltyRepository>().saveConfig(
        payload: base,
        note: _note.text,
      );
      if (!mounted) return;
      _note.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('loyalty_saved'))),
      );
      widget.onSaved();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _rollback(LoyaltyConfigVersion version) async {
    final language = context.read<LanguageCubit>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.read<LoyaltyRepository>().rollbackConfig(version.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('loyalty_saved'))),
      );
      widget.onSaved();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    Widget numField(TextEditingController c, String labelKey) {
      return TextField(
        controller: c,
        enabled: widget.canEdit,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: language.translate(labelKey)),
      );
    }

    Widget rateRow(String title, List<TextEditingController> ctrls) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          Text(
            title,
            style: text.captionSans.copyWith(color: colors.textSecondary),
          ),
          Row(
            children: [
              for (var i = 0; i < ctrls.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                Expanded(
                  child: TextField(
                    controller: ctrls[i],
                    enabled: widget.canEdit,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      isDense: true,
                      labelText: 'S${i + 1}',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(
            language.translate('loyalty_cfg_title'),
            style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          children: [
            numField(_welcomeBonus, 'loyalty_cfg_welcome_bonus'),
            if (widget.state.welcomePending > 0)
              Text(
                language.translate(
                  'loyalty_cfg_welcome_pending',
                  params: {'n': widget.state.welcomePending},
                ),
                style: text.captionSans.copyWith(color: colors.textSecondary),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(language.translate('loyalty_cfg_keep_cashback')),
              value: _keepCashback,
              activeTrackColor: colors.brand,
              onChanged: widget.canEdit
                  ? (v) => setState(() => _keepCashback = v)
                  : null,
            ),
            numField(_roundStep, 'loyalty_cfg_round_step'),
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 4),
              child: Text(
                language.translate('loyalty_cfg_round_step_hint'),
                style: text.captionSans.copyWith(color: colors.textSecondary),
              ),
            ),
            numField(_burnMin, 'loyalty_cfg_burn_min'),
            numField(_refFirstBonus, 'loyalty_cfg_ref_first_bonus'),
            numField(_refFirstMin, 'loyalty_cfg_ref_first_min'),
            numField(_refMonths, 'loyalty_cfg_ref_months'),
            numField(_codeDigits, 'loyalty_cfg_code_digits'),
            numField(_qrTtl, 'loyalty_cfg_qr_ttl'),
            numField(_holdDays, 'loyalty_cfg_hold_days'),
            numField(_expiryMonths, 'loyalty_cfg_expiry_months'),
            numField(_returnDays, 'loyalty_cfg_return_days'),
            numField(_wholesaleThreshold, 'loyalty_cfg_wholesale'),
            numField(_lateDays, 'loyalty_cfg_late_days'),
            numField(_costGuardPct, 'loyalty_cfg_cost_guard'),
            for (final f in kLoyaltyFormats)
              TextField(
                controller: _margin[f],
                enabled: widget.canEdit,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: language.translate(
                    'loyalty_cfg_margin_fmt',
                    params: {'format': loyaltyFormatLabel(language, f)},
                  ),
                ),
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(language.translate('loyalty_cfg_coin_enabled')),
              value: _coinEnabled,
              activeTrackColor: colors.brand,
              onChanged: widget.canEdit
                  ? (v) => setState(() => _coinEnabled = v)
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(language.translate('loyalty_cfg_birthday_enabled')),
              value: _birthdayEnabled,
              activeTrackColor: colors.brand,
              onChanged: widget.canEdit
                  ? (v) => setState(() => _birthdayEnabled = v)
                  : null,
            ),
            numField(_dobBonus, 'loyalty_reports_dob'),
            for (final f in kLoyaltyFormats)
              TextField(
                controller: _birthdayMin[f],
                enabled: widget.canEdit,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: language.translate(
                    'loyalty_cfg_bd_min_fmt',
                    params: {'format': loyaltyFormatLabel(language, f)},
                  ),
                ),
              ),
            rateRow(language.translate('loyalty_cfg_thresholds'), _thresholds),
            rateRow(
              '${language.translate('loyalty_cfg_earn')} · ${loyaltyFormatLabel(language, 'SM')}',
              _earnSm,
            ),
            rateRow(
              '${language.translate('loyalty_cfg_earn')} · ${loyaltyFormatLabel(language, 'CL')}',
              _earnCl,
            ),
            rateRow(
              '${language.translate('loyalty_cfg_earn')} · ${loyaltyFormatLabel(language, 'RS')}',
              _earnRs,
            ),
            rateRow(
              '${language.translate('loyalty_cfg_burn_cap')} · ${loyaltyFormatLabel(language, 'SM')}',
              _burnCapSm,
            ),
            rateRow(
              '${language.translate('loyalty_cfg_burn_cap')} · ${loyaltyFormatLabel(language, 'CL')}',
              _burnCapCl,
            ),
            rateRow(
              '${language.translate('loyalty_cfg_burn_cap')} · ${loyaltyFormatLabel(language, 'RS')}',
              _burnCapRs,
            ),
            if (widget.canEdit) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _note,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_cfg_note'),
                ),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                onPressed: _busy ? null : _save,
                child: Text(language.translate('common_save')),
              ),
            ],
            if (_error != null)
              Text(
                language.resolveMessage(_error!),
                style: TextStyle(color: colors.accentRed),
              ),
          ],
        ),
        if (widget.state.versions.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              '${language.translate('loyalty_cfg_versions')} (${widget.state.versions.length})',
              style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            children: [
              for (final v in widget.state.versions.take(10))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  onTap: () => showConfigDiffSheet(context, versionId: v.id),
                  title: Text(
                    '#${v.id} · ${v.effectiveFrom}${v.current ? ' ★' : ''}',
                  ),
                  subtitle: Text(
                    [
                      if (v.author != null) v.author!,
                      if (v.note != null) v.note!,
                      if (v.changed.isNotEmpty) v.changed.join(', '),
                    ].join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: widget.canEdit && !v.current
                      ? TextButton(
                          onPressed: _busy ? null : () => _rollback(v),
                          child: Text(
                            language.translate('loyalty_cfg_rollback'),
                          ),
                        )
                      : null,
                ),
            ],
          ),
      ],
    );
  }
}

Future<bool> showEditLoyaltyTerminalDialog(
  BuildContext context, {
  required LoyaltyTerminal terminal,
  required List<String> onecRegisters,
  required List<PosRegisterLite> posRegisters,
}) async {
  final language = context.read<LanguageCubit>();
  final name = TextEditingController(text: terminal.name);
  var format = kLoyaltyFormats.contains(terminal.formatCode)
      ? terminal.formatCode
      : 'SM';
  var posSystem = normalizePosSystem(terminal.posSystem);
  var active = terminal.isActive;
  var coin = terminal.coinEnabled;
  var onecReg = terminal.onecRegister ?? '';
  int posRegId = terminal.posRegisterId ?? 0;

  final ok = await showDialog<bool>(
    context: context,
    builder: (dlg) => StatefulBuilder(
      builder: (dlg, setDialog) => AlertDialog(
        title: Text(terminal.name),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: name,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_terminal_name'),
                ),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: format,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_terminal_format'),
                ),
                items: [
                  for (final f in kLoyaltyFormats)
                    DropdownMenuItem(
                      value: f,
                      child: Text(loyaltyFormatLabel(language, f)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setDialog(() => format = v);
                },
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: posSystem,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_pos_sys_label'),
                  helperText: language.translate('loyalty_pos_sys_hint'),
                  helperMaxLines: 3,
                ),
                items: [
                  for (final p in kLoyaltyPosSystems)
                    DropdownMenuItem(
                      value: p,
                      child: Text(loyaltyPosSystemLabel(language, p)),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setDialog(() => posSystem = v);
                },
              ),
              const SizedBox(height: 8),
              DropdownButton<int>(
                isExpanded: true,
                value: posRegisters.any((r) => r.id == posRegId) ? posRegId : 0,
                items: [
                  DropdownMenuItem(
                    value: 0,
                    child: Text(
                      language.translate('loyalty_terminal_pos_none'),
                    ),
                  ),
                  for (final r in posRegisters)
                    DropdownMenuItem(
                      value: r.id,
                      child: Text('PAYK: ${r.name}'),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setDialog(() => posRegId = v);
                },
              ),
              if (onecRegisters.isNotEmpty)
                DropdownButton<String>(
                  isExpanded: true,
                  value: onecRegisters.contains(onecReg) ? onecReg : '',
                  items: [
                    DropdownMenuItem(
                      value: '',
                      child: Text(
                        language.translate('loyalty_terminal_onec_none'),
                      ),
                    ),
                    for (final r in onecRegisters)
                      DropdownMenuItem(value: r, child: Text('1С: $r')),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialog(() => onecReg = v);
                  },
                ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(language.translate('loyalty_terminal_active')),
                value: active,
                onChanged: (v) => setDialog(() => active = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(language.translate('loyalty_terminal_coin')),
                value: coin,
                onChanged: (v) => setDialog(() => coin = v),
              ),
            ],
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
    ),
  );
  final title = name.text.trim();
  WidgetsBinding.instance.addPostFrameCallback((_) => name.dispose());
  if (ok != true || title.isEmpty || !context.mounted) return false;
  try {
    await context.read<LoyaltyRepository>().updateTerminal(
      terminal.id,
      name: title,
      formatCode: format,
      isActive: active,
      coinEnabled: coin,
      onecRegister: onecReg,
      posRegisterId: posRegId,
      posSystem: posSystem,
    );
    return true;
  } catch (error) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.resolveMessage(error.toString()))),
      );
    }
    return false;
  }
}
