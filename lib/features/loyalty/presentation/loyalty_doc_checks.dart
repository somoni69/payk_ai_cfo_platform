import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import 'loyalty_care_ui.dart';

/// Срок ответа по проверке: «Ответить за 1 ч 5 мин» / «Просрочено на …».
String docCheckSla(LanguageCubit language, String? due, {DateTime? now}) {
  final at = DateTime.tryParse(due ?? '');
  if (at == null) return '';
  final diff = at.difference(now ?? DateTime.now());
  final minutes = diff.inMinutes.abs();
  final span = minutes < 60
      ? language.translate('loyalty_doc_sla_min', params: {'m': minutes})
      : language.translate(
          'loyalty_doc_sla_hours',
          params: {'h': minutes ~/ 60, 'm': minutes % 60},
        );
  return language.translate(
    diff.isNegative ? 'loyalty_doc_sla_overdue' : 'loyalty_doc_sla_left',
    params: {'t': span},
  );
}

CareTone _statusTone(String status) => switch (status) {
  'verified' => CareTone.ok,
  'foreign' || 'duplicate' || 'rejected' || 'revoked' => CareTone.bad,
  'bad_photo' || 'date_wrong' => CareTone.warn,
  'queued' => CareTone.muted,
  _ => CareTone.info,
};

/// «Лояльность → Проверка документов»: паспорт к подарку на день рождения.
class LoyaltyDocChecksTab extends StatefulWidget {
  const LoyaltyDocChecksTab({super.key, this.onOpenCountChanged});

  final ValueChanged<int>? onOpenCountChanged;

  @override
  State<LoyaltyDocChecksTab> createState() => _LoyaltyDocChecksTabState();
}

class _LoyaltyDocChecksTabState extends State<LoyaltyDocChecksTab> {
  late final LoyaltyCareRepository _repo = context
      .read<LoyaltyCareRepository>();
  var _filter = 'waiting';
  var _seq = 0;
  var _loading = true;
  String? _error;
  DocCheckList? _list;
  DocCheckAccess? _access;

  @override
  void initState() {
    super.initState();
    _repo
        .docCheckAccess()
        .then((a) {
          if (mounted) setState(() => _access = a);
        })
        .catchError((Object _) {});
    _load();
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _loading = _list == null;
      _error = null;
    });
    try {
      final list = await _repo.docChecks(_filter);
      if (!mounted || seq != _seq) return;
      widget.onOpenCountChanged?.call(list.counts.open);
      setState(() {
        _list = list;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _open(DocCheckRow row) async {
    final changed = await showDocCheckSheet(context, _repo, row.id);
    if (changed && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final list = _list;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final f in kDocCheckFilters)
                ChoiceChip(
                  label: Text(
                    [
                      language.translate('loyalty_doc_filter_$f'),
                      if (list != null && list.counts.of(f) > 0)
                        '${list.counts.of(f)}',
                    ].join(' · '),
                  ),
                  selected: _filter == f,
                  onSelected: (_) {
                    setState(() {
                      _filter = f;
                      _list = null;
                    });
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const CareLoading()
          else if (_error != null)
            CareError(error: _error!, onRetry: _load)
          else if (list == null || list.items.isEmpty)
            CareEmpty(
              title: language.translate('loyalty_doc_empty_$_filter'),
              hint: language.translate('loyalty_doc_empty_hint'),
            )
          else
            for (final row in list.items)
              ListTile(
                key: ValueKey('doccheck-${row.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(row.memberName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        CarePill(
                          language.translate(
                            'loyalty_doc_status_${row.status}',
                          ),
                          tone: _statusTone(row.status),
                        ),
                        if (row.disputed)
                          CarePill(
                            language.translate('loyalty_doc_disputed'),
                            tone: CareTone.bad,
                          ),
                        if (row.attempt > 1)
                          CarePill(
                            language.translate(
                              'loyalty_doc_attempt',
                              params: {'n': row.attempt},
                            ),
                            tone: CareTone.muted,
                          ),
                      ],
                    ),
                    Text(
                      [
                        careDate(row.createdAt, withTime: true),
                        if (!row.decided && row.slaDueAt != null)
                          docCheckSla(language, row.slaDueAt),
                        ?row.reason,
                      ].join(' · '),
                      style: text.smallSans.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
                trailing: const Icon(TablerIcons.chevron_right),
                onTap: () => _open(row),
              ),
          if (_access?.isDirector == true) ...[
            const Divider(height: 32),
            DocCheckersSection(repo: _repo),
          ],
        ],
      ),
    );
  }
}

/// Карточка проверки. Возвращает true, если решение принято.
Future<bool> showDocCheckSheet(
  BuildContext context,
  LoyaltyCareRepository repo,
  int id,
) async {
  final language = context.read<LanguageCubit>();
  final dateCtrl = TextEditingController();
  final reasonCtrl = TextEditingController();
  var changed = false;
  await LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('loyalty_doc_title', params: {'id': id}),
    disposables: [dateCtrl, reasonCtrl],
    builder: (ctx, _) => _DocCheckBody(
      repo: repo,
      id: id,
      dateCtrl: dateCtrl,
      reasonCtrl: reasonCtrl,
      onDecided: () => changed = true,
    ),
  );
  return changed;
}

class _DocCheckBody extends StatefulWidget {
  const _DocCheckBody({
    required this.repo,
    required this.id,
    required this.dateCtrl,
    required this.reasonCtrl,
    required this.onDecided,
  });

  final LoyaltyCareRepository repo;
  final int id;
  final TextEditingController dateCtrl;
  final TextEditingController reasonCtrl;
  final VoidCallback onDecided;

  @override
  State<_DocCheckBody> createState() => _DocCheckBodyState();
}

class _DocCheckBodyState extends State<_DocCheckBody> {
  DocCheckView? _view;
  Uint8List? _photo;
  DocPhotoError? _photoError;
  var _photoLoading = false;
  String? _error;
  String? _action;
  var _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final view = await widget.repo.docCheck(widget.id);
      if (!mounted) return;
      setState(() => _view = view);
      widget.dateCtrl.text = view.dobFromDoc ?? view.ai?.birthDate ?? '';
      if (view.photo && _photo == null) _loadPhoto();
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _loadPhoto() async {
    setState(() {
      _photoLoading = true;
      _photoError = null;
    });
    try {
      final bytes = await widget.repo.docCheckPhoto(widget.id);
      if (mounted) {
        setState(() {
          _photo = Uint8List.fromList(bytes);
          _photoLoading = false;
        });
      }
    } on DocPhotoException catch (e) {
      if (mounted) {
        setState(() {
          _photoError = e.kind;
          _photoLoading = false;
        });
      }
    }
  }

  Future<void> _decide(String action) async {
    final language = context.read<LanguageCubit>();
    final reason = widget.reasonCtrl.text.trim();
    final date = widget.dateCtrl.text.trim();
    if (action == 'confirm' && !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
      setState(() => _error = language.translate('loyalty_doc_date_required'));
      return;
    }
    if ((action == 'reject' || action == 'revoke') && reason.isEmpty) {
      setState(
        () => _error = language.translate('loyalty_doc_reason_required'),
      );
      return;
    }
    if (action == 'reject' || action == 'revoke') {
      final ok = await showConfirmDialog(
        context,
        title: language.translate('loyalty_doc_${action}_title'),
        message: language.translate('loyalty_doc_${action}_msg'),
        confirmLabel: language.translate('loyalty_doc_action_$action'),
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final view = await widget.repo.decideDocCheck(
        widget.id,
        action: action,
        birthDate: action == 'confirm' ? date : null,
        reason: reason.isEmpty ? null : reason,
      );
      if (!mounted) return;
      widget.onDecided();
      setState(() {
        _view = view;
        _busy = false;
        _action = null;
      });
      careSnack(
        context,
        language.translate(
          view.status == 'date_wrong'
              ? 'loyalty_doc_date_wrong'
              : 'loyalty_doc_done_$action',
        ),
      );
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
    final colors = context.colors;
    final text = context.textStyles;
    final view = _view;
    if (view == null) {
      return _error != null
          ? CareError(error: _error!, onRetry: _load)
          : const CareLoading(rows: 3);
    }
    final ai = view.ai;
    Widget row(String label, String? value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: text.captionSans.copyWith(color: colors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(value ?? '—', style: TextStyle(color: color)),
          ),
        ],
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 6,
          children: [
            CarePill(
              language.translate('loyalty_doc_status_${view.status}'),
              tone: _statusTone(view.status),
            ),
            if (view.disputed)
              CarePill(
                language.translate('loyalty_doc_disputed'),
                tone: CareTone.bad,
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          language.translate('loyalty_doc_photo'),
          style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        if (!view.photo || _photoError == DocPhotoError.purged)
          Text(language.translate('loyalty_doc_photo_purged'))
        else if (_photoLoading)
          const CareLoading(rows: 1)
        else if (_photoError != null)
          Text(
            language.translate(
              _photoError == DocPhotoError.noKey
                  ? 'loyalty_doc_photo_no_key'
                  : 'loyalty_doc_photo_error',
            ),
            style: TextStyle(color: colors.accentRed),
          )
        else if (_photo != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: InteractiveViewer(
              child: Image.memory(_photo!, fit: BoxFit.contain, height: 260),
            ),
          ),
        Text(
          language.translate('loyalty_doc_photo_note'),
          style: text.smallSans.copyWith(color: colors.textSecondary),
        ),
        const Divider(height: 20),
        Text(
          language.translate('loyalty_doc_ai'),
          style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        if (ai == null)
          Text(language.translate('loyalty_doc_no_ai'))
        else ...[
          row(
            language.translate('loyalty_doc_doc_type'),
            ai.docType == null
                ? null
                : language.translate('loyalty_doc_type_${ai.docType}'),
          ),
          row(language.translate('loyalty_doc_surname'), ai.surname),
          row(language.translate('loyalty_doc_given'), ai.givenNames),
          row(language.translate('loyalty_doc_birth'), careDate(ai.birthDate)),
          row(
            'MRZ',
            language.translate(switch (ai.mrzOk) {
              true => 'loyalty_doc_mrz_ok',
              false => 'loyalty_doc_mrz_bad',
              null => 'loyalty_doc_mrz_none',
            }),
            color: ai.mrzOk == false ? colors.accentRed : null,
          ),
          if (ai.confidence != null)
            row(
              language.translate('loyalty_doc_confidence'),
              '${((ai.confidence! <= 1 ? ai.confidence! * 100 : ai.confidence!)).round()}%',
            ),
          if (ai.qualityIssues.isNotEmpty)
            row(
              language.translate('loyalty_doc_issues'),
              ai.qualityIssues.join(', '),
            ),
          if (ai.tampering == true)
            CareNote(
              tone: CareTone.bad,
              child: Text(language.translate('loyalty_doc_tampering')),
            ),
          if (ai.screenPhoto == true)
            CareNote(
              tone: CareTone.warn,
              child: Text(language.translate('loyalty_doc_screen')),
            ),
        ],
        const Divider(height: 20),
        Text(
          language.translate('loyalty_doc_profile'),
          style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        row(language.translate('loyalty_doc_name'), view.profileName),
        row(
          language.translate('loyalty_doc_birth'),
          '${careDate(view.profileBirthDate)} · ${language.translate(view.profileDobVerified ? 'loyalty_doc_dob_verified' : 'loyalty_doc_dob_not_verified')}',
        ),
        if (view.nameMatch != null)
          Text(
            language.translate('loyalty_doc_name_match_${view.nameMatch}'),
            style: TextStyle(
              color: view.nameMatch == 'full'
                  ? colors.accentGreen
                  : view.nameMatch == 'none'
                  ? colors.accentRed
                  : colors.accentAmber,
            ),
          ),
        if (view.reason != null)
          row(language.translate('loyalty_doc_reason_why'), view.reason),
        if (view.attempts.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(language.translate('loyalty_doc_attempts')),
          for (final a in view.attempts)
            Text(
              '${language.translate('loyalty_doc_attempt', params: {'n': a.attempt})} · '
              '${language.translate('loyalty_doc_status_${a.status}')} · ${careDate(a.createdAt, withTime: true)}',
              style: text.smallSans,
            ),
        ],
        if (view.decidedAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              view.decidedBy == null
                  ? language.translate(
                      'loyalty_doc_decided_auto',
                      params: {'at': careDate(view.decidedAt, withTime: true)},
                    )
                  : language.translate(
                      'loyalty_doc_decided_by',
                      params: {
                        'who': view.decidedBy,
                        'at': careDate(view.decidedAt, withTime: true),
                      },
                    ),
              style: text.captionSans.copyWith(color: colors.textSecondary),
            ),
          ),
        const Divider(height: 20),
        if (view.actions.isEmpty)
          Text(language.translate('loyalty_doc_no_actions'))
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final a in view.actions)
                ChoiceChip(
                  label: Text(language.translate('loyalty_doc_action_$a')),
                  selected: _action == a,
                  onSelected: (_) => setState(() {
                    _action = a;
                    _error = null;
                  }),
                ),
            ],
          ),
          if (_action == 'confirm') ...[
            TextField(
              controller: widget.dateCtrl,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_doc_confirm_date'),
                hintText: '2000-01-31',
                helperText: language.translate('loyalty_doc_confirm_hint'),
                helperMaxLines: 3,
              ),
            ),
          ],
          if (_action != null && _action != 'confirm' && _action != 'spot_ok')
            TextField(
              controller: widget.reasonCtrl,
              maxLength: 300,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_doc_reason'),
                hintText: language.translate('loyalty_doc_reason_ph'),
              ),
            ),
          if (_error != null) CareError(error: _error!),
          if (_action != null)
            ElevatedButton(
              onPressed: _busy ? null : () => _decide(_action!),
              child: Text(language.translate('loyalty_doc_action_$_action')),
            ),
        ],
      ],
    );
  }
}

/// Кто проверяет фото паспорта (видит директор).
class DocCheckersSection extends StatefulWidget {
  const DocCheckersSection({super.key, required this.repo});

  final LoyaltyCareRepository repo;

  @override
  State<DocCheckersSection> createState() => _DocCheckersSectionState();
}

class _DocCheckersSectionState extends State<DocCheckersSection> {
  List<DocChecker>? _items;
  final _checked = <int>{};
  var _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.repo.docCheckers();
      if (!mounted) return;
      setState(() {
        _items = items;
        _checked
          ..clear()
          ..addAll(items.where((c) => c.checked).map((c) => c.userId));
      });
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final items = await widget.repo.saveDocCheckers(_checked.toList());
      if (!mounted) return;
      setState(() {
        _items = items;
        _busy = false;
      });
      careSnack(
        context,
        context.read<LanguageCubit>().translate('loyalty_doc_checkers_saved'),
      );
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
    final items = _items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          language.translate('loyalty_doc_checkers_title'),
          style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          language.translate('loyalty_doc_checkers_text'),
          style: text.captionSans.copyWith(color: context.colors.textSecondary),
        ),
        if (_error != null) CareError(error: _error!),
        if (items == null && _error == null)
          const CareLoading(rows: 2)
        else if (items != null && items.isEmpty)
          Text(language.translate('loyalty_doc_checkers_empty'))
        else if (items != null) ...[
          for (final c in items)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _checked.contains(c.userId),
              title: Text(c.name),
              subtitle: Text(c.role),
              onChanged: (v) => setState(() {
                if (v == true) {
                  _checked.add(c.userId);
                } else {
                  _checked.remove(c.userId);
                }
              }),
            ),
          Text(
            language.translate(
              'loyalty_doc_checkers_count',
              params: {'n': _checked.length},
            ),
          ),
          const SizedBox(height: 4),
          ElevatedButton(
            onPressed: _busy ? null : _save,
            child: Text(language.translate('loyalty_doc_checkers_save')),
          ),
        ],
      ],
    );
  }
}
