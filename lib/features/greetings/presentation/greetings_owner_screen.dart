import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/routing/payk_back.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../jobs/presentation/jobs_widgets.dart';
import '../domain/greetings_models.dart';
import '../domain/greetings_repository.dart';

/// «Поздравления» владельца сети: чат клиентов с магазином, поздравления с ДР,
/// тестовые номера и спорные проверки паспорта (web `views/greetings-owner`).
class GreetingsOwnerScreen extends StatefulWidget {
  const GreetingsOwnerScreen({super.key});

  @override
  State<GreetingsOwnerScreen> createState() => _GreetingsOwnerScreenState();
}

class _GreetingsOwnerScreenState extends State<GreetingsOwnerScreen> {
  final _phone = TextEditingController();
  var _loading = true;
  String? _error;
  BdaySwitch? _data;
  var _saving = false;
  String? _phoneError;

  GreetingsRepository get _repo => context.read<GreetingsRepository>();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final data = await _repo.birthday();
      if (!mounted) return;
      setState(() {
        _data = data;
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

  String _t(String key, [Map<String, Object?> p = const {}]) =>
      context.read<LanguageCubit>().translate(key, params: p);

  /// Сохранить; ошибку отдаёт [onError] (или тостом).
  Future<BdaySwitch?> _save(
    Map<String, dynamic> body, {
    String? okKey,
    void Function(String message)? onError,
  }) async {
    if (_saving) return null;
    setState(() => _saving = true);
    try {
      final res = await _repo.saveBirthday(
        chatLive: body['chat_live'] as bool,
        bdayLive: body['bday_live'] as bool,
        testPhones: List<String>.from(body['test_phones'] as List),
      );
      if (!mounted) return res;
      setState(() => _data = res);
      if (okKey != null) jobsToast(context, okKey);
      return res;
    } catch (error) {
      if (!mounted) return null;
      final message = error.toString();
      if (onError != null) {
        onError(message);
      } else {
        jobsToast(context, message);
      }
      return null;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _toggleChat(bool next) async {
    final data = _data;
    if (data == null) return;
    final both = !next && data.bdayLive;
    final key = next
        ? 'greetings_chat_on'
        : both
        ? 'greetings_chat_offBoth'
        : 'greetings_chat_off';
    final ok = await showConfirmDialog(
      context,
      title: _t('${key}Title'),
      message: _t('${key}Msg'),
      confirmLabel: _t(next ? 'greetings_on' : 'greetings_off'),
      destructive: !next,
    );
    if (!ok || !mounted) return;
    await _save(
      data.toInput(chatLive: next, bdayLive: next ? data.bdayLive : false),
      okKey: next ? 'greetings_chat_toastOn' : 'greetings_chat_toastOff',
    );
  }

  Future<void> _toggleBday(bool next) async {
    final data = _data;
    if (data == null || !data.chatLive) return;
    final ok = await showConfirmDialog(
      context,
      title: _t(next ? 'greetings_bday_onTitle' : 'greetings_bday_offTitle'),
      message: _t(next ? 'greetings_bday_onMsg' : 'greetings_bday_offMsg'),
      confirmLabel: _t(next ? 'greetings_on' : 'greetings_off'),
      destructive: !next,
    );
    if (!ok || !mounted) return;
    await _save(
      data.toInput(chatLive: true, bdayLive: next),
      okKey: next ? 'greetings_bday_toastOn' : 'greetings_bday_toastOff',
    );
  }

  Future<void> _addPhone() async {
    final data = _data;
    final value = _phone.text.trim();
    if (data == null || value.isEmpty) return;
    setState(() => _phoneError = null);
    final before = data.testPhones.length;
    final res = await _save(
      data.toInput(testPhones: [...data.testPhones, value]),
      onError: (message) => setState(
        () => _phoneError = message == 'greetings_phones_bad_short'
            ? _t('greetings_phones_bad', {'v': value})
            : message,
      ),
    );
    if (res == null || !mounted) return;
    _phone.clear();
    if (res.testPhones.length == before) {
      jobsToast(context, 'greetings_phones_duplicate');
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final data = _data;
    String t(String key, [Map<String, Object?> p = const {}]) =>
        language.translate(key, params: p);

    return PaykBackScope(
      nested: true,
      fallback: '/network',
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          title: Text(t('greetings_title')),
        ),
        body: JobsAsync(
          loading: _loading,
          error: data == null ? _error : null,
          onRetry: _load,
          child: data == null
              ? const SizedBox.shrink()
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      Text(
                        t('greetings_subtitle'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (data.docKeyReady == false) ...[
                        JobsBanner(
                          t('doccheck_owner_keyMissing'),
                          tone: JobsTone.bad,
                        ),
                        const SizedBox(height: 12),
                      ],
                      JobsCard(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _switchRow(
                              key: 'greet-chat-live',
                              title: t('greetings_chat_title'),
                              text: t('greetings_chat_text'),
                              value: data.chatLive,
                              onChanged: _saving ? null : _toggleChat,
                            ),
                            Divider(color: colors.border),
                            _switchRow(
                              key: 'greet-bday-live',
                              title: t('greetings_bday_title'),
                              text: t(
                                data.chatLive
                                    ? 'greetings_bday_text'
                                    : 'greetings_bday_needsChat',
                              ),
                              value: data.bdayLive,
                              onChanged: _saving || !data.chatLive
                                  ? null
                                  : _toggleBday,
                            ),
                            const SizedBox(height: 8),
                            JobsBanner(
                              t('greetings_warning'),
                              tone: JobsTone.brand,
                            ),
                            if (data.liveAt != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: Text(
                                  t('greetings_liveAt', {
                                    'at': jobsDate(
                                      context,
                                      data.liveAt,
                                      style: LocalizedDateTimeStyle.dateTime,
                                    ),
                                  }),
                                  style: textStyles.captionSans.copyWith(
                                    color: colors.textTooltip,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _phonesCard(data),
                      const SizedBox(height: 12),
                      const DisputedChecksCard(),
                    ],
                  ),
                ),
        ),
      ),
    );
  }

  Widget _switchRow({
    required String key,
    required String title,
    required String text,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    final colors = context.colors;
    return SwitchListTile(
      key: ValueKey(key),
      contentPadding: EdgeInsets.zero,
      title: Text(
        title,
        style: context.textStyles.bodySans.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          const SizedBox(height: 2),
          Text(
            _t(value ? 'greetings_stateOn' : 'greetings_stateOff'),
            style: context.textStyles.captionSans.copyWith(
              color: value ? colors.accentGreen : colors.textTooltip,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
      value: value,
      onChanged: onChanged,
    );
  }

  Widget _phonesCard(BdaySwitch data) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final full = data.testPhones.length >= kGreetingsPhonesMax;
    return JobsCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _t('greetings_phones_title'),
            style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            _t('greetings_phones_text'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('greet-phone-input'),
                  controller: _phone,
                  keyboardType: TextInputType.phone,
                  maxLength: 32,
                  onChanged: (_) {
                    if (_phoneError != null) {
                      setState(() => _phoneError = null);
                    }
                  },
                  onSubmitted: (_) => _addPhone(),
                  decoration: InputDecoration(
                    counterText: '',
                    prefixIcon: const Icon(TablerIcons.phone, size: 18),
                    hintText: _t('greetings_phones_placeholder'),
                    errorText: _phoneError,
                    errorMaxLines: 3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                key: const ValueKey('greet-phone-add'),
                tooltip: _t('greetings_phones_add'),
                onPressed: _saving || full ? null : _addPhone,
                icon: const Icon(TablerIcons.plus),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (data.testPhones.isEmpty)
            Text(
              _t('greetings_phones_empty'),
              style: textStyles.captionSans.copyWith(color: colors.textTooltip),
            )
          else ...[
            for (final p in data.testPhones)
              Row(
                key: ValueKey('greet-phone-$p'),
                children: [
                  Expanded(
                    child: Text(
                      p,
                      style: textStyles.bodyMono.copyWith(
                        fontSize: 14,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: _t('common_delete'),
                    onPressed: _saving
                        ? null
                        : () => _save(
                            data.toInput(
                              testPhones: data.testPhones
                                  .where((x) => x != p)
                                  .toList(),
                            ),
                          ),
                    icon: Icon(
                      TablerIcons.trash,
                      size: 18,
                      color: colors.accentRed,
                    ),
                  ),
                ],
              ),
            Text(
              _t('greetings_phones_count', {
                'n': data.testPhones.length,
                'max': kGreetingsPhonesMax,
              }),
              style: textStyles.captionSans.copyWith(color: colors.textTooltip),
            ),
          ],
        ],
      ),
    );
  }
}

/// Спорные проверки паспорта всех магазинов (web `DisputedChecks`).
class DisputedChecksCard extends StatefulWidget {
  const DisputedChecksCard({super.key});

  @override
  State<DisputedChecksCard> createState() => _DisputedChecksCardState();
}

class _DisputedChecksCardState extends State<DisputedChecksCard> {
  var _filter = 'disputed';
  var _loading = true;
  String? _error;
  DocCheckList? _list;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await context.read<GreetingsRepository>().docChecks(_filter);
      if (!mounted) return;
      setState(() {
        _list = list;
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

  Future<void> _open(DocCheckRow row) async {
    final repo = context.read<GreetingsRepository>();
    final changed = await showDocCheckSheet(context, repo: repo, id: row.id);
    if (changed == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    String t(String key) => language.translate(key);
    final items = _list?.items ?? const <DocCheckRow>[];
    final disputed = _list?.counts.disputed ?? 0;
    return JobsCard(
      key: const ValueKey('greet-disputed'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('doccheck_owner_title'),
            style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            t('doccheck_owner_text'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final f in kNetworkDocCheckFilters)
                ChoiceChip(
                  key: ValueKey('greet-filter-$f'),
                  label: Text(
                    f == 'disputed' && disputed > 0
                        ? '${t('doccheck_filter_disputed')} · $disputed'
                        : t('doccheck_filter_$f'),
                  ),
                  selected: _filter == f,
                  onSelected: (_) {
                    if (_filter == f) return;
                    setState(() => _filter = f);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null)
            TextButton(onPressed: _load, child: Text(t('common_retry')))
          else if (items.isEmpty)
            Text(
              t(
                _filter == 'disputed'
                    ? 'doccheck_owner_empty'
                    : 'doccheck_empty_all',
              ),
              style: textStyles.captionSans.copyWith(color: colors.textTooltip),
            )
          else
            for (final r in items)
              ListTile(
                key: ValueKey('greet-check-${r.id}'),
                contentPadding: EdgeInsets.zero,
                onTap: () => _open(r),
                title: Text(r.memberName.isEmpty ? '#${r.id}' : r.memberName),
                subtitle: Text(
                  [
                    r.storeName,
                    language.translate(
                      'doccheck_attempt',
                      params: {'n': r.attempt},
                    ),
                    jobsDate(
                      context,
                      r.createdAt,
                      style: LocalizedDateTimeStyle.dayMonthTime,
                    ),
                  ].join(' · '),
                ),
                trailing: JobsBadge(
                  t('doccheck_status_${r.status}'),
                  tone: docStatusTone(r.status),
                ),
              ),
        ],
      ),
    );
  }
}

JobsTone docStatusTone(String status) => switch (status) {
  'verified' => JobsTone.good,
  'rejected' || 'revoked' || 'foreign' || 'duplicate' => JobsTone.bad,
  'manual' || 'date_wrong' || 'bad_photo' => JobsTone.warn,
  'queued' || 'spot' => JobsTone.brand,
  _ => JobsTone.neutral,
};

/// Карточка проверки: фото, что прочитал ИИ, профиль, попытки и действия.
/// Возвращает true, если решение принято.
Future<bool?> showDocCheckSheet(
  BuildContext context, {
  required GreetingsRepository repo,
  required int id,
}) {
  final language = context.read<LanguageCubit>();
  final reason = TextEditingController();
  final date = TextEditingController();
  DocCheckView? view;
  Object? loadError;
  Uint8List? photo;
  DocPhotoProblem? photoProblem;
  var started = false;
  var busy = false;
  var changed = false;
  String? fieldError;

  return LedgerBottomSheet.show<bool>(
    context: context,
    title: language.translate('doccheck_panel_title', params: {'id': id}),
    disposables: [reason, date],
    builder: (ctx, setSheetState) {
      String t(String key, [Map<String, Object?> p = const {}]) =>
          language.translate(key, params: p);
      final colors = ctx.colors;
      final textStyles = ctx.textStyles;

      Future<void> load() async {
        try {
          final v = await repo.docCheck(id);
          view = v;
          loadError = null;
          if (date.text.isEmpty) {
            date.text = v.dobFromDoc ?? v.ai?.birthDate ?? '';
          }
          if (v.photo) {
            try {
              photo = await repo.docCheckPhoto(id);
            } on DocPhotoException catch (e) {
              photoProblem = e.problem;
            }
          } else {
            photoProblem = DocPhotoProblem.purged;
          }
        } catch (e) {
          loadError = e;
        }
        if (ctx.mounted) setSheetState(() {});
      }

      if (!started) {
        started = true;
        load();
      }

      Future<void> decide(String action) async {
        final current = view;
        if (current == null || busy) return;
        fieldError = null;
        String? birthDate;
        String? why;
        if (action == 'confirm') {
          birthDate = date.text.trim();
          if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(birthDate)) {
            setSheetState(() => fieldError = t('doccheck_dateRequired'));
            return;
          }
        }
        if (action == 'reject' || action == 'revoke') {
          why = reason.text.trim();
          if (why.isEmpty) {
            setSheetState(() => fieldError = t('doccheck_reasonRequired'));
            return;
          }
          final ok = await showConfirmDialog(
            ctx,
            title: t(
              action == 'revoke'
                  ? 'doccheck_revokeTitle'
                  : 'doccheck_rejectTitle',
            ),
            message: t(
              action == 'revoke' ? 'doccheck_revokeMsg' : 'doccheck_rejectMsg',
            ),
            confirmLabel: t('doccheck_action_$action'),
          );
          if (!ok) return;
        }
        setSheetState(() => busy = true);
        try {
          final res = await repo.decideDocCheck(
            current.id,
            action: action,
            birthDate: birthDate,
            reason: why,
          );
          view = res;
          changed = true;
          if (ctx.mounted) {
            jobsToast(
              ctx,
              action == 'confirm' && res.status == 'date_wrong'
                  ? 'doccheck_dateWrong'
                  : 'doccheck_done_$action',
            );
          }
        } catch (e) {
          fieldError = language.resolveMessage(e.toString());
        } finally {
          busy = false;
          if (ctx.mounted) setSheetState(() {});
        }
      }

      final v = view;
      if (v == null) {
        return Padding(
          padding: const EdgeInsets.all(24),
          child: Center(
            child: loadError == null
                ? const CircularProgressIndicator()
                : Text(language.resolveMessage(loadError.toString())),
          ),
        );
      }
      Widget row(String label, String value, {Color? color}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 130,
              child: Text(
                label,
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: textStyles.captionSans.copyWith(color: color),
              ),
            ),
          ],
        ),
      );
      Widget header(String key) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(
          t(key),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
      );
      final ai = v.ai;
      final has = v.actions.contains;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                v.profileName.isEmpty ? '—' : v.profileName,
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              JobsBadge(
                t('doccheck_status_${v.status}'),
                tone: docStatusTone(v.status),
              ),
              if (v.disputed && v.decidedAt == null)
                JobsBadge(t('doccheck_disputed'), tone: JobsTone.brand),
            ],
          ),
          if (v.reason != null) ...[
            const SizedBox(height: 6),
            JobsBanner('${t('doccheck_panel_reason')}: ${v.reason}'),
          ],
          header('doccheck_panel_photo'),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              constraints: const BoxConstraints(minHeight: 120),
              color: colors.surfaceNested,
              alignment: Alignment.center,
              child: photo != null
                  ? InteractiveViewer(
                      child: Image.memory(photo!, fit: BoxFit.contain),
                    )
                  : photoProblem != null
                  ? Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        t(switch (photoProblem!) {
                          DocPhotoProblem.purged =>
                            'doccheck_panel_photoPurged',
                          DocPhotoProblem.noKey => 'doccheck_panel_photoNoKey',
                          DocPhotoProblem.failed => 'doccheck_panel_photoError',
                        }),
                        textAlign: TextAlign.center,
                      ),
                    )
                  : const CircularProgressIndicator(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              t('doccheck_panel_photoNote'),
              style: textStyles.captionSans.copyWith(color: colors.textTooltip),
            ),
          ),
          header('doccheck_panel_ai'),
          if (ai == null)
            Text(t('doccheck_panel_noAi'))
          else ...[
            row(
              t('doccheck_panel_docType'),
              ai.docType == null ? '—' : t('doccheck_docType_${ai.docType}'),
            ),
            row(
              t('doccheck_panel_birthDate'),
              ai.birthDate ?? '—',
              color: ai.birthDate != null && ai.birthDate != v.profileBirthDate
                  ? colors.accentRed
                  : null,
            ),
            row(t('doccheck_panel_surname'), ai.surname ?? '—'),
            row(t('doccheck_panel_givenNames'), ai.givenNames ?? '—'),
            row(
              t('doccheck_panel_mrz'),
              t(switch (ai.mrzOk) {
                true => 'doccheck_panel_mrzOk',
                false => 'doccheck_panel_mrzBad',
                null => 'doccheck_panel_mrzNone',
              }),
              color: ai.mrzOk == false ? colors.accentRed : null,
            ),
            row(
              t('doccheck_panel_confidence'),
              ai.confidence == null
                  ? '—'
                  : '${(ai.confidence! * 100).round()} %',
            ),
            if (ai.tampering)
              Text(
                '• ${t('doccheck_panel_tampering')}',
                style: TextStyle(color: colors.accentRed),
              ),
            if (ai.screenPhoto)
              Text(
                '• ${t('doccheck_panel_screen')}',
                style: TextStyle(color: colors.accentRed),
              ),
            if (ai.qualityIssues.isNotEmpty)
              Text(
                '• ${t('doccheck_panel_issues')}: ${ai.qualityIssues.join(', ')}',
                style: TextStyle(color: colors.accentRed),
              ),
          ],
          header('doccheck_panel_profile'),
          row(
            t('doccheck_panel_name'),
            [
              v.profileName.isEmpty ? '—' : v.profileName,
              if (v.nameMatch != null)
                t('doccheck_panel_nameMatch_${v.nameMatch}'),
            ].join(' · '),
          ),
          row(
            t('doccheck_panel_dob'),
            '${v.profileBirthDate ?? '—'} · ${t(v.dobVerified ? 'doccheck_panel_dobVerified' : 'doccheck_panel_dobNotVerified')}',
          ),
          header('doccheck_panel_attempts'),
          if (v.attempts.isEmpty)
            Text(t('doccheck_panel_noAttempts'))
          else
            for (final a in v.attempts)
              row(
                t('doccheck_attempt', {'n': a.attempt}),
                t('doccheck_status_${a.status}'),
              ),
          const SizedBox(height: 12),
          if (v.actions.isEmpty)
            JobsBanner(
              v.decidedAt == null
                  ? t('doccheck_panel_noActions')
                  : v.decidedBy != null
                  ? t('doccheck_panel_decidedBy', {
                      'who': v.decidedBy,
                      'at': jobsDate(
                        ctx,
                        v.decidedAt,
                        style: LocalizedDateTimeStyle.dateTime,
                      ),
                    })
                  : t('doccheck_panel_decidedAuto', {
                      'at': jobsDate(
                        ctx,
                        v.decidedAt,
                        style: LocalizedDateTimeStyle.dateTime,
                      ),
                    }),
              tone: JobsTone.neutral,
            )
          else ...[
            if (has('confirm')) ...[
              TextField(
                key: const ValueKey('doccheck-date'),
                controller: date,
                keyboardType: TextInputType.datetime,
                decoration: InputDecoration(
                  labelText: t('doccheck_confirmDate'),
                  hintText: t('doccheck_date_format'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, bottom: 8),
                child: Text(
                  t('doccheck_confirmHint'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textTooltip,
                  ),
                ),
              ),
            ],
            if (has('reject') || has('revoke'))
              TextField(
                key: const ValueKey('doccheck-reason'),
                controller: reason,
                maxLength: 300,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: t('doccheck_reasonLabel'),
                  hintText: t('doccheck_reasonPlaceholder'),
                ),
              ),
            if (fieldError != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  fieldError!,
                  style: textStyles.captionSans.copyWith(
                    color: colors.accentRed,
                  ),
                ),
              ),
            for (final action in const [
              'confirm',
              'spot_ok',
              'reshoot',
              'reject',
              'revoke',
            ])
              if (has(action))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(
                    height: kLedgerModalButtonHeight,
                    child: OutlinedButton(
                      key: ValueKey('doccheck-$action'),
                      onPressed: busy ? null : () => decide(action),
                      style: action == 'reject' || action == 'revoke'
                          ? OutlinedButton.styleFrom(
                              foregroundColor: colors.accentRed,
                            )
                          : null,
                      child: Text(t('doccheck_action_$action')),
                    ),
                  ),
                ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(ctx, changed),
            child: Text(t('common_close')),
          ),
        ],
      );
    },
  );
}
