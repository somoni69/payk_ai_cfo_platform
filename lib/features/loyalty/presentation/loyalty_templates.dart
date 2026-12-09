import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_format.dart';

/// Редактор и просмотр текстов сообщений программы «ПАЙК» (включая {items}, {e_rs}, {c_rs}, {min_bill_rs}).
class LoyaltyTemplatesSection extends StatefulWidget {
  const LoyaltyTemplatesSection({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<LoyaltyTemplatesSection> createState() =>
      _LoyaltyTemplatesSectionState();
}

class _LoyaltyTemplatesSectionState extends State<LoyaltyTemplatesSection> {
  var _loading = true;
  String? _error;
  List<LoyaltyTemplate> _items = const [];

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
      final list = await context.read<LoyaltyRepository>().messageTemplates();
      if (!mounted) return;
      setState(() {
        _items = list;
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

  Future<void> _openEditor(LoyaltyTemplate template) async {
    final updated = await showModalBottomSheet<LoyaltyTemplate>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) =>
          _TemplateEditorSheet(template: template, canEdit: widget.canEdit),
    );
    if (updated != null && mounted) {
      setState(() {
        _items = [
          for (final item in _items)
            if (item.kind == updated.kind) updated else item,
        ];
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;

    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Text(
        language.resolveMessage(_error!),
        style: TextStyle(color: colors.accentRed),
      );
    }
    if (_items.isEmpty) {
      return Text(language.translate('loyalty_messages_empty'));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final tpl in _items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(loyaltyMessageKindLabel(language, tpl.kind)),
            subtitle: Text(
              tpl
                  .ofLocale(language.state.languageCode == 'ru' ? 'ru' : 'tj')
                  .preview,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: (!tpl.tj.isDefault || !tpl.ru.isDefault)
                ? Icon(TablerIcons.pencil, size: 16, color: colors.brand)
                : const Icon(TablerIcons.chevron_right, size: 16),
            onTap: () => _openEditor(tpl),
          ),
      ],
    );
  }
}

class _TemplateEditorSheet extends StatefulWidget {
  const _TemplateEditorSheet({required this.template, required this.canEdit});

  final LoyaltyTemplate template;
  final bool canEdit;

  @override
  State<_TemplateEditorSheet> createState() => _TemplateEditorSheetState();
}

class _TemplateEditorSheetState extends State<_TemplateEditorSheet> {
  late LoyaltyTemplate _template;
  String _locale = 'ru';
  final _body = TextEditingController();
  final _note = TextEditingController();
  Timer? _debounce;
  String _preview = '';
  String? _previewError;
  String? _error;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _template = widget.template;
    _locale = context.read<LanguageCubit>().state.languageCode == 'ru'
        ? 'ru'
        : 'tj';
    _syncLocale();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _body.dispose();
    _note.dispose();
    super.dispose();
  }

  void _syncLocale() {
    _debounce?.cancel();
    final cur = _template.ofLocale(_locale);
    _body.text = cur.body;
    _preview = cur.preview;
    _previewError = null;
    _error = null;
  }

  void _onBodyChanged(String value) {
    _debounce?.cancel();
    final cur = _template.ofLocale(_locale);
    if (value == cur.body) {
      setState(() {
        _preview = cur.preview;
        _previewError = null;
      });
      return;
    }
    setState(() {});
    final requestedLocale = _locale;
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final text = await context
            .read<LoyaltyRepository>()
            .previewMessageTemplate(
              kind: _template.kind,
              locale: requestedLocale,
              body: value,
            );
        if (!mounted || _locale != requestedLocale || _body.text != value) {
          return;
        }
        setState(() {
          _preview = text;
          _previewError = null;
        });
      } catch (error) {
        if (!mounted || _locale != requestedLocale || _body.text != value) {
          return;
        }
        setState(() => _previewError = error.toString());
      }
    });
  }

  void _insertVar(String name) {
    if (!widget.canEdit) return;
    final token = '{$name}';
    final sel = _body.selection;
    final text = _body.text;
    final start = sel.isValid && sel.start >= 0 ? sel.start : text.length;
    final end = sel.isValid && sel.end >= 0 ? sel.end : text.length;
    final next = text.replaceRange(start, end, token);
    _body.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + token.length),
    );
    _onBodyChanged(next);
  }

  Future<void> _save() async {
    final trimmed = _body.text.trim();
    if (trimmed.isEmpty || _previewError != null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final updated = await context
          .read<LoyaltyRepository>()
          .saveMessageTemplate(
            kind: _template.kind,
            locale: _locale,
            body: trimmed,
            note: _note.text,
          );
      if (!mounted) return;
      final language = context.read<LanguageCubit>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('loyalty_saved'))),
      );
      Navigator.pop(context, updated);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _saving = false;
      });
    }
  }

  Future<void> _openHistory() async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _TemplateVersionsSheet(
        kind: _template.kind,
        locale: _locale,
        canEdit: widget.canEdit,
      ),
    );
    if (picked != null && mounted && widget.canEdit) {
      _body.text = picked;
      _onBodyChanged(picked);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final cur = _template.ofLocale(_locale);
    final defBody = _template.defaultOf(_locale);
    final changed = _body.text.trim() != cur.body.trim();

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
          Row(
            children: [
              Expanded(
                child: Text(
                  loyaltyMessageKindLabel(language, _template.kind),
                  style: text.h2Sans,
                ),
              ),
              IconButton(
                tooltip: language.translate('loyalty_tpl_history'),
                onPressed: _openHistory,
                icon: const Icon(TablerIcons.history, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            children: [
              for (final loc in const ['tj', 'ru'])
                ChoiceChip(
                  label: Text(loc == 'ru' ? 'Русский' : 'Тоҷикӣ'),
                  selected: _locale == loc,
                  onSelected: (_) {
                    if (_locale == loc) return;
                    setState(() {
                      _locale = loc;
                      _syncLocale();
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _body,
            readOnly: !widget.canEdit,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_tpl_body'),
              errorText: _previewError != null
                  ? language.resolveMessage(_previewError!)
                  : null,
            ),
            onChanged: _onBodyChanged,
          ),
          if (_template.vars.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              language.translate('loyalty_tpl_vars'),
              style: text.captionSans.copyWith(color: colors.textSecondary),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final v in _template.vars)
                  ActionChip(
                    label: Text('{$v}'),
                    tooltip: loyaltyTemplateVarHint(language, v),
                    onPressed: widget.canEdit ? () => _insertVar(v) : null,
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (final v in _template.vars)
              Text(
                '{$v} — ${loyaltyTemplateVarHint(language, v)}',
                style: text.captionSans.copyWith(color: colors.textSecondary),
              ),
          ],
          const SizedBox(height: 10),
          Text(
            language.translate('loyalty_tpl_preview'),
            style: text.captionSans.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.border),
            ),
            child: Text(_preview),
          ),
          if (widget.canEdit) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              maxLength: 255,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_cfg_note'),
              ),
            ),
            Row(
              children: [
                TextButton(
                  onPressed: _body.text.trim() == defBody.trim()
                      ? null
                      : () {
                          _body.text = defBody;
                          _onBodyChanged(defBody);
                          setState(() {});
                        },
                  child: Text(language.translate('loyalty_tpl_reset')),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: _saving || !changed || _previewError != null
                      ? null
                      : _save,
                  child: Text(language.translate('common_save')),
                ),
              ],
            ),
          ],
          if (_error != null)
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(language.translate('common_cancel')),
          ),
        ],
      ),
    );
  }
}

class _TemplateVersionsSheet extends StatefulWidget {
  const _TemplateVersionsSheet({
    required this.kind,
    required this.locale,
    required this.canEdit,
  });

  final String kind;
  final String locale;
  final bool canEdit;

  @override
  State<_TemplateVersionsSheet> createState() => _TemplateVersionsSheetState();
}

class _TemplateVersionsSheetState extends State<_TemplateVersionsSheet> {
  var _loading = true;
  String? _error;
  List<LoyaltyTemplateVersion> _versions = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await context
          .read<LoyaltyRepository>()
          .messageTemplateVersions(kind: widget.kind, locale: widget.locale);
      if (!mounted) return;
      setState(() {
        _versions = list;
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text(
            language.translate('loyalty_tpl_history'),
            style: context.textStyles.h2Sans,
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Text(language.resolveMessage(_error!))
          else
            for (var i = 0; i < _versions.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  _versions[i].version == 0
                      ? language.translate('loyalty_tpl_default')
                      : 'v${_versions[i].version}'
                            '${_versions[i].author != null ? ' · ${_versions[i].author}' : ''}',
                ),
                subtitle: Text(_versions[i].body),
                trailing: widget.canEdit && i > 0
                    ? TextButton(
                        onPressed: () =>
                            Navigator.pop(context, _versions[i].body),
                        child: Text(language.translate('loyalty_cfg_rollback')),
                      )
                    : null,
              ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(language.translate('common_cancel')),
          ),
        ],
      ),
    );
  }
}
