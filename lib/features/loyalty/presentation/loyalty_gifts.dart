import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import 'loyalty_care_ui.dart';

/// Кассир отменяет свою выдачу торта сам в течение 30 минут.
const kGiftUndoWindow = Duration(minutes: 30);

/// Фото подарка — до 8 МБ.
const _kGiftPhotoMaxBytes = 8 * 1024 * 1024;

/// Подарок ко дню рождения на кассе: сумма — «Применить подарок»,
/// товар — «Выдать торт» (по заказу iiko).
class LoyaltyGiftPosBlock extends StatefulWidget {
  const LoyaltyGiftPosBlock({
    super.key,
    required this.preview,
    required this.posSystem,
    required this.onState,
    required this.onPreview,
  });

  final LoyaltyPreview preview;
  final String posSystem;

  /// Расчёт после «Применить» / «Убрать».
  final ValueChanged<LoyaltyPosState> onState;

  /// Расчёт после «Выдать торт»: подарка в нём больше нет.
  final ValueChanged<LoyaltyPreview> onPreview;

  @override
  State<LoyaltyGiftPosBlock> createState() => _LoyaltyGiftPosBlockState();
}

class _LoyaltyGiftPosBlockState extends State<LoyaltyGiftPosBlock> {
  late final LoyaltyCareRepository _repo = context
      .read<LoyaltyCareRepository>();
  final _orderSum = TextEditingController();
  final _checkNo = TextEditingController();
  var _busy = false;
  int? _givenId;
  String? _givenHint;
  DateTime? _givenAt;

  @override
  void dispose() {
    _orderSum.dispose();
    _checkNo.dispose();
    super.dispose();
  }

  void _fail(Object error) {
    if (!mounted) return;
    setState(() => _busy = false);
    careSnack(
      context,
      context.read<LanguageCubit>().resolveMessage(error.toString()),
    );
  }

  Future<void> _apply(bool on) async {
    setState(() => _busy = true);
    try {
      final next = await _repo.applyGift(widget.preview.id, apply: on);
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onState(next);
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _give() async {
    final sum = double.tryParse(_orderSum.text.trim().replaceAll(',', '.'));
    final check = _checkNo.text.trim();
    if (sum == null || sum <= 0 || check.isEmpty) return;
    final language = context.read<LanguageCubit>();
    setState(() => _busy = true);
    try {
      final res = await _repo.giveGiftItem(
        widget.preview.id,
        orderSum: sum,
        checkNo: check,
      );
      if (!mounted) return;
      _orderSum.clear();
      _checkNo.clear();
      setState(() {
        _busy = false;
        _givenId = res.giftId;
        _givenHint = res.hint;
        _givenAt = DateTime.now();
      });
      widget.onPreview(res.preview);
      careSnack(context, language.translate('loyalty_gift_given'));
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _undo() async {
    final id = _givenId;
    if (id == null) return;
    final language = context.read<LanguageCubit>();
    setState(() => _busy = true);
    try {
      await _repo.undoGiftItem(id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _givenId = null;
        _givenHint = null;
      });
      careSnack(context, language.translate('loyalty_gift_undone'));
    } catch (error) {
      _fail(error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;

    if (_givenId != null) {
      final canUndo =
          _givenAt != null &&
          DateTime.now().difference(_givenAt!) < kGiftUndoWindow;
      return CareNote(
        key: const ValueKey('loyalty-pos-gift-given'),
        tone: CareTone.ok,
        icon: TablerIcons.gift,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_givenHint ?? language.translate('loyalty_gift_given')),
            if (canUndo)
              TextButton.icon(
                onPressed: _busy ? null : _undo,
                icon: const Icon(TablerIcons.arrow_back_up, size: 18),
                label: Text(language.translate('loyalty_gift_undo')),
              ),
          ],
        ),
      );
    }

    final gift = widget.preview.gift;
    if (gift == null) return const SizedBox.shrink();
    final name = gift.name(language.state.languageCode);
    if (!gift.here) {
      return gift.note == null
          ? const SizedBox.shrink()
          : CareNote(tone: CareTone.muted, child: Text(gift.note!));
    }

    if (gift.isItem) {
      return CareNote(
        key: const ValueKey('loyalty-pos-gift-item'),
        icon: TablerIcons.gift,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              language.translate('loyalty_gift_title', params: {'name': name}),
              style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            Text(
              language.translate(
                'loyalty_gift_order_from',
                params: {'min': careMoney(context, gift.minBill)},
              ),
              style: text.smallSans,
            ),
            if (gift.photo != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.network(
                    ApiClient().mediaUrl(gift.photo),
                    height: 72,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox.shrink(),
                  ),
                ),
              ),
            TextField(
              controller: _orderSum,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: language.translate('loyalty_gift_order_sum'),
              ),
            ),
            TextField(
              controller: _checkNo,
              maxLength: 32,
              decoration: InputDecoration(
                labelText: language.translate(
                  widget.posSystem == 'iiko'
                      ? 'loyalty_gift_check_no_iiko'
                      : 'loyalty_gift_check_no',
                ),
              ),
            ),
            ElevatedButton(
              onPressed: _busy ? null : _give,
              child: Text(language.translate('loyalty_gift_give')),
            ),
          ],
        ),
      );
    }

    return CareNote(
      key: const ValueKey('loyalty-pos-gift'),
      icon: TablerIcons.gift,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            gift.applied
                ? language.translate(
                    'loyalty_gift_applied',
                    params: {'n': careMoney(context, gift.amount)},
                  )
                : language.translate(
                    'loyalty_gift_offer',
                    params: {
                      'name': name,
                      'n': careMoney(context, gift.amount),
                      'min': careMoney(context, gift.minBill),
                    },
                  ),
          ),
          if (gift.note != null)
            Text(
              gift.note!,
              style: text.smallSans.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: gift.code
                ? OutlinedButton(
                    onPressed: _busy ? null : () => _apply(false),
                    child: Text(language.translate('loyalty_gift_remove')),
                  )
                : ElevatedButton(
                    onPressed: _busy ? null : () => _apply(true),
                    child: Text(language.translate('loyalty_gift_apply')),
                  ),
          ),
        ],
      ),
    );
  }
}

/// Код 409 с причиной закрытия личного подарка (picked/cancelled/expired).
String? personalGiftClosedState(Object error) {
  if (error is! AppFailure) return null;
  final code = error.debugMessage;
  return code == 'picked' || code == 'cancelled' || code == 'expired'
      ? code
      : null;
}

/// Личный подарок на кассе: «Выдать» — деньги чека не меняются.
class PersonalGiftPosBlock extends StatefulWidget {
  const PersonalGiftPosBlock({
    super.key,
    required this.preview,
    required this.onPreview,
  });

  final LoyaltyPreview preview;
  final ValueChanged<LoyaltyPreview> onPreview;

  @override
  State<PersonalGiftPosBlock> createState() => _PersonalGiftPosBlockState();
}

class _PersonalGiftPosBlockState extends State<PersonalGiftPosBlock> {
  late final LoyaltyCareRepository _repo = context
      .read<LoyaltyCareRepository>();
  PosPersonalGift? _done;
  var _busy = false;

  Future<void> _pick(PosPersonalGift gift) async {
    final language = context.read<LanguageCubit>();
    setState(() => _busy = true);
    try {
      final res = await _repo.pickPersonalGift(widget.preview.id);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _done =
            res.preview.personalGift ??
            gift.copyWith(
              state: 'picked',
              text: language.translate('loyalty_pgift_pos_given'),
            );
      });
      widget.onPreview(res.preview);
      careSnack(context, language.translate('loyalty_pgift_pos_given'));
    } catch (error) {
      if (!mounted) return;
      final message = language.resolveMessage(error.toString());
      final closed = personalGiftClosedState(error);
      setState(() {
        _busy = false;
        if (closed != null) _done = gift.copyWith(state: closed, text: message);
      });
      careSnack(context, message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;
    final gift = _done ?? widget.preview.personalGift;
    if (gift == null) return const SizedBox.shrink();
    if (!gift.ready) {
      return CareNote(
        key: const ValueKey('loyalty-pos-personal-gift'),
        tone: gift.state == 'picked' ? CareTone.ok : CareTone.muted,
        icon: TablerIcons.gift,
        child: Text(gift.text),
      );
    }
    return CareNote(
      key: const ValueKey('loyalty-pos-personal-gift'),
      icon: TablerIcons.gift,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            gift.text,
            style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          Text(
            [
              if (gift.sentByName != null)
                language.translate(
                  'loyalty_pgift_pos_from',
                  params: {'who': gift.sentByName},
                ),
              language.translate(
                'loyalty_pgift_pos_until',
                params: {'d': careDate(gift.validTo)},
              ),
            ].join(' · '),
            style: text.smallSans,
          ),
          if (gift.note != null) Text(gift.note!, style: text.smallSans),
          if (gift.photo != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  ApiClient().mediaUrl(gift.photo),
                  height: 72,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerRight,
            child: ElevatedButton(
              onPressed: _busy ? null : () => _pick(gift),
              child: Text(language.translate('loyalty_pgift_pos_give')),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- отправка личного подарка

/// «Отправить личный подарок» из карточки клиента. true — отправлен.
Future<bool> showPersonalGiftSheet(
  BuildContext context, {
  required LoyaltyMember member,
}) async {
  final repo = context.read<LoyaltyCareRepository>();
  final language = context.read<LanguageCubit>();
  final ctrls = List.generate(4, (_) => TextEditingController());
  var sent = false;
  await LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_pgift_title'),
    disposables: ctrls,
    isDirty: () => !sent && ctrls.any((c) => c.text.trim().isNotEmpty),
    builder: (ctx, _) => _PersonalGiftForm(
      repo: repo,
      member: member,
      ctrls: ctrls,
      onSent: () => sent = true,
    ),
  );
  return sent;
}

class _PersonalGiftForm extends StatefulWidget {
  const _PersonalGiftForm({
    required this.repo,
    required this.member,
    required this.ctrls,
    required this.onSent,
  });

  final LoyaltyCareRepository repo;
  final LoyaltyMember member;
  final List<TextEditingController> ctrls;
  final VoidCallback onSent;

  @override
  State<_PersonalGiftForm> createState() => _PersonalGiftFormState();
}

class _PersonalGiftFormState extends State<_PersonalGiftForm> {
  Timer? _debounce;
  var _searchSeq = 0;
  List<LoyaltyProductHit> _hits = const [];
  String? _productKey;
  String? _photo;
  DateTime? _validTo;
  var _uploading = false;
  var _busy = false;
  String? _error;

  TextEditingController get _search => widget.ctrls[0];
  TextEditingController get _name => widget.ctrls[1];
  TextEditingController get _size => widget.ctrls[2];
  TextEditingController get _note => widget.ctrls[3];

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  void _onSearch(String q) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final seq = ++_searchSeq;
      try {
        final hits = await widget.repo.searchPersonalGiftProducts(q);
        if (mounted && seq == _searchSeq) setState(() => _hits = hits);
      } catch (_) {
        if (mounted && seq == _searchSeq) setState(() => _hits = const []);
      }
    });
  }

  Future<void> _pickPhoto() async {
    final language = context.read<LanguageCubit>();
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty || !mounted) return;
    final picked = result.files.first;
    var bytes = picked.bytes;
    if (bytes == null && picked.path != null) {
      bytes = await File(picked.path!).readAsBytes();
    }
    if (!mounted || bytes == null) return;
    if (bytes.length > _kGiftPhotoMaxBytes) {
      setState(() => _error = language.translate('loyalty_size_err_photo_big'));
      return;
    }
    setState(() => _uploading = true);
    try {
      final url = await widget.repo.uploadGiftPhoto(
        bytes: bytes,
        fileName: picked.name,
      );
      if (mounted) {
        setState(() {
          _photo = url;
          _uploading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _uploading = false;
          _error = error.toString();
        });
      }
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _validTo ?? now.add(const Duration(days: 14)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
    );
    if (picked != null && mounted) setState(() => _validTo = picked);
  }

  Future<void> _send() async {
    if (_name.text.trim().isEmpty || _uploading) return;
    final language = context.read<LanguageCubit>();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repo.sendPersonalGift(
        PersonalGiftInput(
          memberId: widget.member.id,
          name: _name.text,
          productKey: _productKey,
          size: _size.text,
          photo: _photo,
          note: _note.text,
          validTo: _validTo == null ? null : isoDay(_validTo!),
        ),
      );
      if (!mounted) return;
      widget.onSent();
      careSnack(context, language.translate('loyalty_pgift_sent'));
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = error.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final text = context.textStyles;
    final m = widget.member;
    final sizes = <String>[
      if (m.shoeSize != null)
        language.translate(
          'loyalty_pgift_size_shoe',
          params: {'v': m.shoeSize},
        ),
      if (m.pantsSize != null)
        language.translate(
          'loyalty_pgift_size_pants',
          params: {'v': m.pantsSize},
        ),
      if (m.topSize != null)
        language.translate('loyalty_pgift_size_top', params: {'v': m.topSize}),
    ];
    final sizeValues = <String>[?m.shoeSize, ?m.pantsSize, ?m.topSize];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          language.translate('loyalty_pgift_hint'),
          style: text.captionSans.copyWith(color: context.colors.textSecondary),
        ),
        TextField(
          controller: _search,
          onChanged: _onSearch,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_pgift_product'),
            helperText: language.translate('loyalty_pgift_product_hint'),
            prefixIcon: const Icon(TablerIcons.search),
          ),
        ),
        for (final hit in _hits.take(8))
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            selected: hit.key == _productKey,
            title: Text(hit.name),
            subtitle: hit.group == null ? null : Text(hit.group!),
            onTap: () => setState(() {
              _productKey = hit.key;
              _name.text = hit.name;
              _hits = const [];
            }),
          ),
        if (_search.text.trim().length >= 2 && _hits.isEmpty)
          Text(
            language.translate('loyalty_pgift_no_products'),
            style: text.smallSans,
          ),
        TextField(
          controller: _name,
          maxLength: 120,
          onChanged: (_) => _productKey = null,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_pgift_name'),
            hintText: language.translate('loyalty_pgift_name_ph'),
          ),
        ),
        if (sizes.isNotEmpty)
          Wrap(
            spacing: 6,
            children: [
              for (var i = 0; i < sizes.length; i++)
                ActionChip(
                  label: Text(sizes[i]),
                  onPressed: () => setState(() => _size.text = sizeValues[i]),
                ),
            ],
          ),
        TextField(
          controller: _size,
          maxLength: 20,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_pgift_size'),
          ),
        ),
        Row(
          children: [
            if (_photo != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  ApiClient().mediaUrl(_photo),
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const Icon(TablerIcons.photo),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _photo = null),
                child: Text(language.translate('loyalty_pgift_photo_remove')),
              ),
            ] else
              OutlinedButton.icon(
                onPressed: _uploading ? null : _pickPhoto,
                icon: const Icon(TablerIcons.photo_plus, size: 18),
                label: Text(language.translate('loyalty_pgift_photo_add')),
              ),
          ],
        ),
        TextField(
          controller: _note,
          minLines: 2,
          maxLines: 4,
          maxLength: 500,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_pgift_note'),
            hintText: language.translate('loyalty_pgift_note_ph'),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(language.translate('loyalty_pgift_valid_to')),
          subtitle: Text(
            _validTo == null
                ? language.translate('loyalty_pgift_valid_hint')
                : careDate(isoDay(_validTo!)),
          ),
          trailing: const Icon(TablerIcons.calendar),
          onTap: _pickDate,
        ),
        if (_error != null) CareError(error: _error!),
        ElevatedButton(
          onPressed: _busy || _uploading ? null : _send,
          child: Text(language.translate('loyalty_pgift_send')),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- отчёт «Личные подарки»

CareTone personalGiftTone(String status) => switch (status) {
  'picked' => CareTone.ok,
  'expired' => CareTone.warn,
  'cancelled' => CareTone.muted,
  _ => CareTone.info,
};

class PersonalGiftsReportSection extends StatefulWidget {
  const PersonalGiftsReportSection({super.key, this.canCancel = true});

  final bool canCancel;

  @override
  State<PersonalGiftsReportSection> createState() =>
      _PersonalGiftsReportSectionState();
}

class _PersonalGiftsReportSectionState
    extends State<PersonalGiftsReportSection> {
  late final LoyaltyCareRepository _repo = context
      .read<LoyaltyCareRepository>();
  var _days = 30;
  String? _status;
  var _seq = 0;
  PersonalGiftsReport? _report;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() => _error = null);
    final to = DateTime.now();
    try {
      final report = await _repo.personalGifts(
        from: isoDay(to.subtract(Duration(days: _days))),
        to: isoDay(to),
        status: _status,
      );
      if (mounted && seq == _seq) setState(() => _report = report);
    } catch (error) {
      if (mounted && seq == _seq) setState(() => _error = error.toString());
    }
  }

  Future<void> _cancel(PersonalGiftView gift) async {
    final language = context.read<LanguageCubit>();
    final ok = await showConfirmDialog(
      context,
      title: language.translate('loyalty_pgift_cancel_title'),
      message: language.translate(
        'loyalty_pgift_cancel_text',
        params: {'name': gift.name},
      ),
      confirmLabel: language.translate('loyalty_pgift_cancel'),
    );
    if (!ok || !mounted) return;
    try {
      await _repo.cancelPersonalGift(gift.id);
      if (!mounted) return;
      careSnack(context, language.translate('loyalty_pgift_cancelled'));
      await _load();
    } catch (error) {
      if (mounted) careSnack(context, language.resolveMessage('$error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final report = _report;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final d in const [7, 30, 90])
              ChoiceChip(
                label: Text(
                  language.translate('loyalty_days', params: {'n': d}),
                ),
                selected: _days == d,
                onSelected: (_) {
                  setState(() => _days = d);
                  _load();
                },
              ),
          ],
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            ChoiceChip(
              label: Text(language.translate('loyalty_pgift_all_statuses')),
              selected: _status == null,
              onSelected: (_) {
                setState(() => _status = null);
                _load();
              },
            ),
            for (final s in kPersonalGiftStatuses)
              ChoiceChip(
                label: Text(language.translate('loyalty_pgift_status_$s')),
                selected: _status == s,
                onSelected: (_) {
                  setState(() => _status = s);
                  _load();
                },
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_error != null)
          CareError(error: _error!, onRetry: _load)
        else if (report == null)
          const CareLoading()
        else ...[
          Text(
            language.translate(
              'loyalty_pgift_summary',
              params: {
                for (final s in kPersonalGiftStatuses) s: report.counts[s] ?? 0,
              },
            ),
            style: text.captionSans.copyWith(color: colors.textSecondary),
          ),
          if (report.truncated)
            CareNote(
              tone: CareTone.warn,
              child: Text(language.translate('loyalty_pgift_truncated')),
            ),
          if (report.items.isEmpty)
            CareEmpty(
              title: language.translate('loyalty_pgift_empty'),
              hint: language.translate('loyalty_pgift_empty_hint'),
            )
          else
            for (final g in report.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${g.name}${g.size != null ? ' · ${g.size}' : ''}'),
                subtitle: Text(
                  [
                    '${g.memberName} · ${g.memberPhone}',
                    '${careDate(g.sentAt, withTime: true)}${g.sentByName != null ? ' · ${g.sentByName}' : ''}',
                    '${language.translate('loyalty_pgift_valid_to')}: ${careDate(g.validTo)}',
                    if (g.pickedAt != null)
                      '${careDate(g.pickedAt, withTime: true)} · ${g.pickedByName ?? ''}${g.terminalName != null ? ' · ${g.terminalName}' : ''}',
                    if (g.cancelledAt != null)
                      '${careDate(g.cancelledAt, withTime: true)} · ${g.cancelledByName ?? ''}',
                  ].join('\n'),
                ),
                isThreeLine: true,
                trailing: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    CarePill(
                      language.translate('loyalty_pgift_status_${g.status}'),
                      tone: personalGiftTone(g.status),
                    ),
                    if (widget.canCancel && g.canCancel)
                      InkWell(
                        onTap: () => _cancel(g),
                        child: Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            language.translate('loyalty_pgift_cancel'),
                            style: text.smallSans.copyWith(
                              color: colors.accentRed,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
        ],
      ],
    );
  }
}
