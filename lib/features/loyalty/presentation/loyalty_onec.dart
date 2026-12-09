import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_format.dart';

// ---------------------------------------------------------------- подключения баз 1С по форматам (SM / CL)

class LoyaltyOnecConnectionsSection extends StatefulWidget {
  const LoyaltyOnecConnectionsSection({super.key, required this.canEdit});

  final bool canEdit;

  @override
  State<LoyaltyOnecConnectionsSection> createState() =>
      _LoyaltyOnecConnectionsSectionState();
}

class _LoyaltyOnecConnectionsSectionState
    extends State<LoyaltyOnecConnectionsSection> {
  var _loading = true;
  var _busy = false;
  String? _error;
  Map<String, OnecConnection> _conns = const {};
  final _checks = <String, String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<LoyaltyRepository>().onecConnections();
      if (!mounted) return;
      setState(() {
        _conns = data;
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

  Future<void> _edit(String fmt) async {
    final language = context.read<LanguageCubit>();
    final cur = _conns[fmt];
    final url = TextEditingController(text: cur?.url ?? '');
    final login = TextEditingController(text: cur?.login ?? '');
    final pass = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(
          '${language.translate('loyalty_onec_conn_title')} · ${loyaltyFormatLabel(language, fmt)}',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: url,
              decoration: const InputDecoration(labelText: 'URL 1С'),
            ),
            TextField(
              controller: login,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_onec_login'),
              ),
            ),
            TextField(
              controller: pass,
              obscureText: true,
              decoration: InputDecoration(
                labelText: language.translate('loyalty_onec_password'),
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
    final urlText = url.text.trim();
    final loginText = login.text.trim();
    final passText = pass.text;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      url.dispose();
      login.dispose();
      pass.dispose();
    });
    if (ok != true || !mounted || _busy) return;
    _busy = true;
    try {
      await context.read<LoyaltyRepository>().saveOnecConnection(
        fmt,
        url: urlText,
        login: loginText,
        password: passText.isEmpty ? null : passText,
      );
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _busy = false;
    }
  }

  Future<void> _check(String fmt) async {
    final language = context.read<LanguageCubit>();
    setState(() => _checks[fmt] = '...');
    try {
      final res = await context.read<LoyaltyRepository>().checkOnecConnection(
        fmt,
      );
      if (!mounted) return;
      setState(() {
        _checks[fmt] = res.ok
            ? '${language.translate('loyalty_onec_check_ok')} (${res.rows ?? 0})'
            : (res.error ?? language.translate('loyalty_onec_check_fail'));
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _checks[fmt] = language.resolveMessage(error.toString()));
    }
  }

  Future<void> _reset(String fmt) async {
    if (_busy) return;
    final language = context.read<LanguageCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_onec_reset')),
        content: Text(loyaltyFormatLabel(language, fmt)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: Text(language.translate('common_cancel')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(language.translate('common_delete')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || _busy) return;
    _busy = true;
    try {
      await context.read<LoyaltyRepository>().resetOnecConnection(fmt);
      if (!mounted) return;
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _busy = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          language.translate('loyalty_onec_conn_title'),
          style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else ...[
          for (final fmt in kLoyaltyFormats)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(loyaltyFormatLabel(language, fmt)),
              subtitle: Text(
                [
                  _conns[fmt]?.source ?? 'none',
                  if ((_conns[fmt]?.url ?? '').isNotEmpty) _conns[fmt]!.url,
                  if (_checks[fmt] != null) _checks[fmt]!,
                ].join(' · '),
              ),
              trailing: widget.canEdit
                  ? Wrap(
                      spacing: 4,
                      children: [
                        IconButton(
                          tooltip: language.translate('loyalty_onec_check'),
                          onPressed: () => _check(fmt),
                          icon: const Icon(
                            TablerIcons.plug_connected,
                            size: 18,
                          ),
                        ),
                        IconButton(
                          tooltip: language.translate('loyalty_raffle_edit'),
                          onPressed: () => _edit(fmt),
                          icon: const Icon(TablerIcons.edit, size: 18),
                        ),
                        if (_conns[fmt]?.source == 'own')
                          IconButton(
                            tooltip: language.translate('loyalty_onec_reset'),
                            onPressed: () => _reset(fmt),
                            icon: const Icon(TablerIcons.trash, size: 18),
                          ),
                      ],
                    )
                  : null,
            ),
        ],
        if (_error != null)
          Text(
            language.resolveMessage(_error!),
            style: TextStyle(color: colors.accentRed),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------- API для кассы 1С + журнал обмена

class LoyaltyOnecApiSection extends StatefulWidget {
  const LoyaltyOnecApiSection({
    super.key,
    required this.terminals,
    required this.canEdit,
  });

  final List<LoyaltyTerminal> terminals;
  final bool canEdit;

  @override
  State<LoyaltyOnecApiSection> createState() => _LoyaltyOnecApiSectionState();
}

class _LoyaltyOnecApiSectionState extends State<LoyaltyOnecApiSection> {
  var _loading = true;
  String? _error;
  OnecApiState? _state;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final state = await context.read<LoyaltyRepository>().onecApi();
      if (!mounted) return;
      setState(() {
        _state = state;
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

  Future<void> _createKey() async {
    final language = context.read<LanguageCubit>();
    final name = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_onec_api_new_key')),
        content: TextField(
          controller: name,
          decoration: InputDecoration(
            labelText: language.translate('loyalty_onec_api_key_name'),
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
    final label = name.text.trim();
    name.dispose();
    if (ok != true || label.isEmpty || !mounted) return;
    try {
      final created = await context.read<LoyaltyRepository>().createOnecApiKey(
        label,
      );
      if (!mounted) return;
      await _load();
      if (!mounted) return;
      if (created.secretKey != null) {
        await showDialog<void>(
          context: context,
          builder: (dlg) => AlertDialog(
            title: Text(language.translate('loyalty_onec_api_key_once_title')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(language.translate('loyalty_onec_api_key_once_hint')),
                const SizedBox(height: 8),
                SelectableText(
                  created.secretKey!,
                  style: context.textStyles.bodyMono,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: created.secretKey!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(language.translate('leads_link_copied')),
                    ),
                  );
                },
                child: Text(language.translate('loyalty_onec_api_copy')),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(dlg),
                child: Text(language.translate('common_save')),
              ),
            ],
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _revokeKey(OnecApiKey key) async {
    final language = context.read<LanguageCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        title: Text(language.translate('loyalty_onec_api_revoke')),
        content: Text('${key.name} (${key.prefix}…)'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dlg, false),
            child: Text(language.translate('common_cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dlg, true),
            child: Text(language.translate('loyalty_onec_api_revoke')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<LoyaltyRepository>().revokeOnecApiKey(key.id);
      await _load();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _addPoint() async {
    final language = context.read<LanguageCubit>();
    final org = TextEditingController();
    final shop = TextEditingController();
    int? terminalId = widget.terminals.firstOrNull?.id;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dlg) => StatefulBuilder(
        builder: (dlg, setDialog) => AlertDialog(
          title: Text(language.translate('loyalty_onec_api_add_point')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: org,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_onec_api_org'),
                ),
              ),
              TextField(
                controller: shop,
                decoration: InputDecoration(
                  labelText: language.translate('loyalty_onec_api_shop'),
                ),
              ),
              DropdownButton<int?>(
                isExpanded: true,
                value: terminalId,
                items: [
                  DropdownMenuItem<int?>(
                    value: null,
                    child: Text(language.translate('loyalty_onec_api_unbound')),
                  ),
                  for (final t in widget.terminals)
                    DropdownMenuItem<int?>(
                      value: t.id,
                      child: Text(
                        '${t.name} · ${loyaltyFormatLabel(language, t.formatCode)}',
                      ),
                    ),
                ],
                onChanged: (v) => setDialog(() => terminalId = v),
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
    final orgText = org.text.trim();
    final shopText = shop.text.trim();
    org.dispose();
    shop.dispose();
    if (ok != true || orgText.isEmpty || shopText.isEmpty || !mounted) return;
    try {
      final next = await context.read<LoyaltyRepository>().addOnecApiPoint(
        organization: orgText,
        shop: shopText,
        terminalId: terminalId,
      );
      if (mounted) setState(() => _state = next);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  Future<void> _openLog() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _OnecLogSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final state = _state;
    final fullUrl = state == null
        ? ''
        : '${ApiClient().dio.options.baseUrl.replaceFirst(RegExp(r'/api/?$'), '')}${state.basePath}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                language.translate('loyalty_onec_api_title'),
                style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              onPressed: _openLog,
              icon: const Icon(TablerIcons.list_details, size: 16),
              label: Text(language.translate('loyalty_onec_log_title')),
            ),
          ],
        ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: LinearProgressIndicator(),
          )
        else if (state != null) ...[
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  fullUrl,
                  style: text.captionSans.copyWith(color: colors.textSecondary),
                ),
              ),
              IconButton(
                tooltip: language.translate('loyalty_onec_api_copy'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: fullUrl));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(language.translate('leads_link_copied')),
                    ),
                  );
                },
                icon: const Icon(TablerIcons.copy, size: 18),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  language.translate('loyalty_onec_api_keys'),
                  style: text.captionSans.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.canEdit)
                TextButton(
                  onPressed: _createKey,
                  child: Text(language.translate('loyalty_onec_api_new_key')),
                ),
            ],
          ),
          for (final key in state.keys)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${key.name} · ${key.prefix}…'),
              subtitle: Text(
                key.revoked
                    ? language.translate('loyalty_onec_api_revoked')
                    : (key.lastUsedAt ?? key.createdAt),
              ),
              trailing: widget.canEdit && !key.revoked
                  ? TextButton(
                      onPressed: () => _revokeKey(key),
                      child: Text(
                        language.translate('loyalty_onec_api_revoke'),
                        style: TextStyle(color: colors.accentRed),
                      ),
                    )
                  : null,
            ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  language.translate('loyalty_onec_api_points'),
                  style: text.captionSans.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (widget.canEdit)
                TextButton(
                  onPressed: _addPoint,
                  child: Text(language.translate('loyalty_onec_api_add_point')),
                ),
            ],
          ),
          for (final p in state.points)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text('${p.organization} / ${p.shop}'),
              subtitle: widget.canEdit
                  ? DropdownButton<int?>(
                      isExpanded: true,
                      value: widget.terminals.any((t) => t.id == p.terminalId)
                          ? p.terminalId
                          : null,
                      items: [
                        DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            language.translate('loyalty_onec_api_unbound'),
                          ),
                        ),
                        for (final t in widget.terminals)
                          DropdownMenuItem<int?>(
                            value: t.id,
                            child: Text(
                              '${t.name} · ${loyaltyFormatLabel(language, t.formatCode)}',
                            ),
                          ),
                      ],
                      onChanged: (nextId) async {
                        try {
                          final updated = await context
                              .read<LoyaltyRepository>()
                              .bindOnecApiPoint(p.id, nextId);
                          if (mounted) setState(() => _state = updated);
                        } catch (error) {
                          if (mounted) {
                            setState(() => _error = error.toString());
                          }
                        }
                      },
                    )
                  : Text(
                      p.terminalName ??
                          language.translate('loyalty_onec_api_unbound'),
                    ),
              trailing: widget.canEdit
                  ? IconButton(
                      onPressed: () async {
                        try {
                          final updated = await context
                              .read<LoyaltyRepository>()
                              .deleteOnecApiPoint(p.id);
                          if (mounted) setState(() => _state = updated);
                        } catch (error) {
                          if (mounted) {
                            setState(() => _error = error.toString());
                          }
                        }
                      },
                      icon: const Icon(TablerIcons.trash, size: 18),
                    )
                  : null,
            ),
        ],
        if (_error != null)
          Text(
            language.resolveMessage(_error!),
            style: TextStyle(color: colors.accentRed),
          ),
      ],
    );
  }
}

class _OnecLogSheet extends StatefulWidget {
  const _OnecLogSheet();

  @override
  State<_OnecLogSheet> createState() => _OnecLogSheetState();
}

class _OnecLogSheetState extends State<_OnecLogSheet> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _method = '';
  var _errorsOnly = false;
  var _loading = true;
  String? _error;
  List<OnecLogEntry> _items = const [];
  var _more = false;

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

  Future<void> _load({bool append = false}) async {
    if (!append) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final before = append && _items.isNotEmpty ? _items.last.id : null;
      final page = await context.read<LoyaltyRepository>().onecLog(
        q: _search.text,
        method: _method.isEmpty ? null : _method,
        errors: _errorsOnly,
        beforeId: before,
      );
      if (!mounted) return;
      setState(() {
        _items = append ? [..._items, ...page.items] : page.items;
        _more = page.more;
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

  Future<void> _inspect(OnecLogEntry entry) async {
    final language = context.read<LanguageCubit>();
    try {
      final full = await context.read<LoyaltyRepository>().onecLogEntry(
        entry.id,
      );
      if (!mounted) return;
      const enc = JsonEncoder.withIndent('  ');
      await showDialog<void>(
        context: context,
        builder: (dlg) => AlertDialog(
          title: Text(
            '${loyaltyOnecMethodLabel(language, entry.method)}'
            '${entry.clientShort != null ? ' · ${entry.clientShort}' : ''}'
            ' · HTTP ${entry.status}',
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (full.entry.client != null) ...[
                  Text(
                    'X-Payk-Client: ${full.entry.client}',
                    style: context.textStyles.captionSans.copyWith(
                      color: context.colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  language.translate('loyalty_onec_log_request'),
                  style: context.textStyles.captionSans.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SelectableText(
                  enc.convert(full.request),
                  style: context.textStyles.smallMono,
                ),
                const SizedBox(height: 10),
                Text(
                  language.translate('loyalty_onec_log_response'),
                  style: context.textStyles.captionSans.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SelectableText(
                  enc.convert(full.response),
                  style: context.textStyles.smallMono,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dlg),
              child: Text(language.translate('common_cancel')),
            ),
          ],
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;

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
            language.translate('loyalty_onec_log_title'),
            style: context.textStyles.h2Sans,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _search,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_onec_log_search'),
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), _load);
            },
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final m in const [
                '',
                'find',
                'release',
                'purchase',
                'cancel',
                'ping',
                'other',
              ])
                ChoiceChip(
                  label: Text(
                    m.isEmpty
                        ? language.translate('cash_receipt_all')
                        : loyaltyOnecMethodLabel(language, m),
                  ),
                  selected: _method == m,
                  onSelected: (_) {
                    setState(() => _method = m);
                    _load();
                  },
                ),
              FilterChip(
                label: Text(language.translate('loyalty_onec_log_errors')),
                selected: _errorsOnly,
                onSelected: (v) {
                  setState(() => _errorsOnly = v);
                  _load();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Text(
              language.resolveMessage(_error!),
              style: TextStyle(color: colors.accentRed),
            )
          else if (_items.isEmpty)
            Text(language.translate('loyalty_onec_log_empty'))
          else ...[
            for (final item in _items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${loyaltyOnecMethodLabel(language, item.method)}'
                  '${item.clientShort != null ? ' [${item.clientShort}]' : ''}'
                  ' · ${item.status} · ${item.durationMs}ms'
                  '${item.number != null ? ' · №${item.number}' : ''}',
                  style: TextStyle(
                    color: item.ok ? null : colors.accentRed,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  [
                    item.at,
                    if (item.amount != null)
                      formatLocalizedNumber(
                        context,
                        item.amount!,
                        minimumFractionDigits: 2,
                        maximumFractionDigits: 2,
                      ),
                    if (item.customer != null) item.customer!,
                    if (item.shop != null) item.shop!,
                    if (item.errorMessage != null) item.errorMessage!,
                  ].join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => _inspect(item),
              ),
            if (_more)
              TextButton(
                onPressed: () => _load(append: true),
                child: Text(language.translate('loyalty_more')),
              ),
          ],
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(language.translate('common_cancel')),
          ),
        ],
      ),
    );
  }
}
