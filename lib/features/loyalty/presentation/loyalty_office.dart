import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_birthdays_calendar.dart';
import 'loyalty_care_sections.dart';
import 'loyalty_format.dart';
import 'loyalty_gifts.dart';
import 'loyalty_member_sheet.dart';
import 'loyalty_onec.dart';
import 'loyalty_settings_config.dart';
import 'loyalty_templates.dart';

class LoyaltyMembersTab extends StatefulWidget {
  const LoyaltyMembersTab({
    super.key,
    required this.canManage,
    this.canEdit = false,
    this.canEditSizes = false,
    this.canPurchases = false,
  });

  final bool canManage;
  final bool canEdit;
  final bool canEditSizes;
  final bool canPurchases;

  @override
  State<LoyaltyMembersTab> createState() => _LoyaltyMembersTabState();
}

class _LoyaltyMembersTabState extends State<LoyaltyMembersTab> {
  final _search = TextEditingController();
  Timer? _debounce;
  var _loading = true;
  String? _error;
  LoyaltyMembersPage? _page;
  int? _status;
  String? _segment;
  int _window = 30;
  String? _format;
  String? _wholesale;
  bool? _regular;
  PurchaseCond? _purchase;
  int? _noVisitDays;
  var _pageNo = 1;
  var _loadSeq = 0;
  var _loadingMore = false;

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

  MemberQuery get _query => MemberQuery(
    q: _search.text,
    status: _status,
    segment: _segment,
    window: _window,
    format: _format,
    wholesale: _wholesale,
    regular: _regular,
    purchase: _purchase,
    noVisitDays: _noVisitDays,
    page: _pageNo,
  );

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = _page == null;
      _error = null;
    });
    try {
      final page = await context.read<LoyaltyRepository>().members(_query);
      if (!mounted || seq != _loadSeq) return;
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

  Future<void> _pickPurchaseFilter() async {
    final res =
        await showModalBottomSheet<({PurchaseCond? cond, int? noVisit})>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => _PurchaseFilterSheet(
            initial: _purchase,
            initialNoVisitDays: _noVisitDays,
          ),
        );
    if (res == null || !mounted) return;
    setState(() {
      _purchase = res.cond;
      _noVisitDays = res.noVisit;
      _pageNo = 1;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final page = _page;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          TextField(
            controller: _search,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_members_search'),
            ),
            onChanged: (_) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 350), () {
                _pageNo = 1;
                _load();
              });
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final w in const [30, 90])
                ChoiceChip(
                  label: Text(
                    language.translate('loyalty_days', params: {'n': w}),
                  ),
                  selected: _window == w,
                  onSelected: (_) {
                    if (_window == w) return;
                    setState(() => _window = w);
                    _pageNo = 1;
                    _load();
                  },
                ),
              for (final fmt in kLoyaltyFormats)
                FilterChip(
                  label: Text(loyaltyFormatLabel(language, fmt)),
                  selected: _format == fmt,
                  onSelected: (selected) {
                    setState(() => _format = selected ? fmt : null);
                    _pageNo = 1;
                    _load();
                  },
                ),
              for (var level = 1; level <= 5; level++)
                FilterChip(
                  label: Text(loyaltyStatusLabel(language, level)),
                  selected: _status == level,
                  onSelected: (selected) {
                    setState(() => _status = selected ? level : null);
                    _pageNo = 1;
                    _load();
                  },
                ),
              FilterChip(
                label: Text(language.translate('loyalty_wholesale_pending')),
                selected: _wholesale == 'pending',
                onSelected: (selected) {
                  setState(() => _wholesale = selected ? 'pending' : null);
                  _pageNo = 1;
                  _load();
                },
              ),
              FilterChip(
                label: Text(language.translate('loyalty_regular')),
                selected: _regular == true,
                onSelected: (selected) {
                  setState(() => _regular = selected ? true : null);
                  _pageNo = 1;
                  _load();
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final code in const [
                'AA',
                'AB',
                'AC',
                'BA',
                'BB',
                'BC',
                'CA',
                'CB',
                'CC',
              ])
                ChoiceChip(
                  label: Text(code),
                  selected: _segment == code,
                  onSelected: (selected) {
                    setState(() => _segment = selected ? code : null);
                    _pageNo = 1;
                    _load();
                  },
                ),
            ],
          ),
          Wrap(
            spacing: 8,
            children: [
              if (widget.canPurchases)
                TextButton.icon(
                  onPressed: _pickPurchaseFilter,
                  icon: const Icon(TablerIcons.filter, size: 16),
                  label: Text(
                    _purchase != null || _noVisitDays != null
                        ? '${language.translate('loyalty_pf_btn')} •'
                        : language.translate('loyalty_pf_btn'),
                  ),
                ),
              if (widget.canManage)
                TextButton(
                  onPressed: _broadcast,
                  child: Text(language.translate('loyalty_broadcast')),
                ),
            ],
          ),
          if (_purchase != null || _noVisitDays != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                [
                  if (_purchase != null)
                    '${_purchase!.label ?? _purchase!.ref} (${loyaltyPurchaseCondLabel(language, _purchase!.cond)}, ${_purchase!.window}d)',
                  if (_noVisitDays != null)
                    language.translate(
                      'loyalty_pf_no_visit_badge',
                      params: {'n': _noVisitDays!},
                    ),
                ].join(' · '),
                style: context.textStyles.captionSans.copyWith(
                  color: context.colors.brand,
                ),
              ),
            ),
          if (_error != null && page != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                language.resolveMessage(_error!),
                style: TextStyle(color: context.colors.accentRed),
              ),
            ),
          if (_loading && page == null)
            const Padding(
              padding: EdgeInsets.only(top: 32),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_error != null && page == null)
            Text(language.resolveMessage(_error!))
          else if (page == null || page.items.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: Text(language.translate('loyalty_members_empty')),
            )
          else ...[
            Text('${page.total}'),
            for (final member in page.items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(member.name),
                subtitle: Text(
                  [
                    member.phone,
                    loyaltyStatusLabel(language, member.status),
                    if (member.segment != null) member.segment!,
                    if (member.isRegular) language.translate('loyalty_regular'),
                    if (member.wholesaleFlag != null)
                      loyaltyWholesaleLabel(language, member.wholesaleFlag),
                  ].join(' · '),
                ),
                trailing: Text(
                  formatLocalizedNumber(
                    context,
                    member.balance,
                    minimumFractionDigits: 2,
                    maximumFractionDigits: 2,
                  ),
                  style: context.textStyles.bodyMono,
                ),
                onTap: () => _open(member.id),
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

  Future<void> _loadMore() async {
    if (_loadingMore) return;
    final seq = _loadSeq;
    final nextPage = _pageNo + 1;
    setState(() => _loadingMore = true);
    try {
      final query = MemberQuery(
        q: _search.text,
        status: _status,
        segment: _segment,
        window: _window,
        format: _format,
        wholesale: _wholesale,
        regular: _regular,
        purchase: _purchase,
        noVisitDays: _noVisitDays,
        page: nextPage,
      );
      final next = await context.read<LoyaltyRepository>().members(query);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _pageNo = nextPage;
        final current = _page?.items ?? const <LoyaltyMember>[];
        _page = LoyaltyMembersPage(
          items: [...current, ...next.items],
          total: next.total,
          byStatus: next.byStatus,
        );
        _loadingMore = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loadingMore = false;
      });
    }
  }

  Future<void> _open(int id) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => LoyaltyMemberSheet(
        id: id,
        canManage: widget.canManage,
        canEdit: widget.canEdit,
        canEditSizes: widget.canEditSizes,
        canPurchases: widget.canPurchases,
      ),
    );
    if (changed == true && mounted) _load();
  }

  Future<void> _broadcast() async {
    final language = context.read<LanguageCubit>();
    final repo = context.read<LoyaltyRepository>();
    final tj = TextEditingController();
    final ru = TextEditingController();
    final key = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    BroadcastPreview? preview;
    String? error;
    var busy = false;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialog) {
          return AlertDialog(
            title: Text(language.translate('loyalty_broadcast')),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: tj,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_broadcast_tj'),
                  ),
                ),
                TextField(
                  controller: ru,
                  minLines: 2,
                  maxLines: 4,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_broadcast_ru'),
                  ),
                ),
                if (preview != null)
                  Text(
                    language.translate(
                      'loyalty_broadcast_preview',
                      params: {'n': preview!.recipients},
                    ),
                  ),
                if (error != null) Text(language.resolveMessage(error!)),
              ],
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.pop(dialogContext),
                child: Text(language.translate('common_cancel')),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () async {
                        setDialog(() {
                          busy = true;
                          error = null;
                        });
                        try {
                          final filters = _query.broadcastFilters();
                          if (preview == null) {
                            final next = await repo.previewBroadcast(
                              filters: filters,
                              textTj: tj.text,
                              textRu: ru.text,
                            );
                            if (!dialogContext.mounted) return;
                            setDialog(() {
                              preview = next;
                              error = null;
                              busy = false;
                            });
                          } else {
                            await repo.sendBroadcast(
                              filters: filters,
                              textTj: tj.text,
                              textRu: ru.text,
                              clientKey: key,
                            );
                            if (dialogContext.mounted) {
                              Navigator.pop(dialogContext);
                            }
                            if (!mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  language.translate('loyalty_broadcast_sent'),
                                ),
                              ),
                            );
                          }
                        } catch (caught) {
                          if (!dialogContext.mounted) return;
                          setDialog(() {
                            error = caught.toString();
                            busy = false;
                          });
                        }
                      },
                child: Text(
                  language.translate(
                    preview == null ? 'loyalty_pos_calc' : 'loyalty_broadcast',
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      tj.dispose();
      ru.dispose();
    });
  }
}

class _PurchaseFilterSheet extends StatefulWidget {
  const _PurchaseFilterSheet({this.initial, this.initialNoVisitDays});

  final PurchaseCond? initial;
  final int? initialNoVisitDays;

  @override
  State<_PurchaseFilterSheet> createState() => _PurchaseFilterSheetState();
}

class _PurchaseFilterSheetState extends State<_PurchaseFilterSheet> {
  String _target = 'group';
  String _cond = 'bought';
  int _window = 90;
  String? _fmt;
  String? _ref;
  String? _label;
  final _prodQuery = TextEditingController();
  final _noVisit = TextEditingController();
  List<LoyaltyProductGroup> _groups = const [];
  List<LoyaltyProductHit> _products = const [];

  @override
  void initState() {
    super.initState();
    final init = widget.initial;
    if (init != null) {
      _target = init.target;
      _cond = init.cond;
      _window = init.window;
      _fmt = init.fmt;
      _ref = init.ref;
      _label = init.label;
    }
    if (widget.initialNoVisitDays != null) {
      _noVisit.text = '${widget.initialNoVisitDays}';
    }
    _loadGroups();
  }

  @override
  void dispose() {
    _prodQuery.dispose();
    _noVisit.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    try {
      final groups = await context.read<LoyaltyRepository>().productGroups();
      if (mounted) setState(() => _groups = groups);
    } catch (_) {}
  }

  Future<void> _searchProducts() async {
    final q = _prodQuery.text.trim();
    if (q.length < 2) return;
    try {
      final hits = await context.read<LoyaltyRepository>().searchProducts(q);
      if (mounted) setState(() => _products = hits);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();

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
            language.translate('loyalty_pf_btn'),
            style: context.textStyles.h2Sans,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              ChoiceChip(
                label: Text(language.translate('loyalty_abc_by_group')),
                selected: _target == 'group',
                onSelected: (_) => setState(() {
                  _target = 'group';
                  _ref = null;
                }),
              ),
              ChoiceChip(
                label: Text(language.translate('loyalty_abc_by_prod')),
                selected: _target == 'product',
                onSelected: (_) => setState(() {
                  _target = 'product';
                  _ref = null;
                }),
              ),
            ],
          ),
          if (_target == 'group')
            DropdownButton<String>(
              isExpanded: true,
              value: _groups.any((g) => g.ref == _ref) ? _ref : null,
              hint: Text(language.translate('loyalty_abc_by_group')),
              items: [
                for (final g in _groups)
                  DropdownMenuItem(value: g.ref, child: Text(g.name)),
              ],
              onChanged: (v) {
                if (v == null) return;
                final g = _groups.firstWhere((e) => e.ref == v);
                setState(() {
                  _ref = g.ref;
                  _label = g.name;
                });
              },
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _prodQuery,
                    decoration: InputDecoration(
                      labelText: language.translate('loyalty_abc_by_prod'),
                    ),
                    onSubmitted: (_) => _searchProducts(),
                  ),
                ),
                IconButton(
                  onPressed: _searchProducts,
                  icon: const Icon(TablerIcons.search),
                ),
              ],
            ),
            for (final hit in _products.take(8))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                selected: _ref == hit.key,
                title: Text(hit.name),
                onTap: () => setState(() {
                  _ref = hit.key;
                  _label = hit.name;
                }),
              ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            children: [
              for (final c in const [
                'bought',
                'not_bought',
                'class_a',
                'regular',
              ])
                ChoiceChip(
                  label: Text(loyaltyPurchaseCondLabel(language, c)),
                  selected: _cond == c,
                  onSelected: (_) => setState(() => _cond = c),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            children: [
              for (final w in const [30, 90, 365])
                ChoiceChip(
                  label: Text(
                    language.translate('loyalty_days', params: {'n': w}),
                  ),
                  selected: _window == w,
                  onSelected: (_) => setState(() => _window = w),
                ),
              for (final f in kLoyaltyFormats)
                FilterChip(
                  label: Text(loyaltyFormatLabel(language, f)),
                  selected: _fmt == f,
                  onSelected: (v) => setState(() => _fmt = v ? f : null),
                ),
            ],
          ),
          TextField(
            controller: _noVisit,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_pf_no_visit'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(context, (cond: null, noVisit: null)),
                child: Text(language.translate('loyalty_pf_clear')),
              ),
              const Spacer(),
              ElevatedButton(
                onPressed: () {
                  final noVisit = int.tryParse(_noVisit.text.trim());
                  final cond = _ref == null
                      ? null
                      : PurchaseCond(
                          target: _target,
                          ref: _ref!,
                          cond: _cond,
                          window: _window,
                          fmt: _fmt,
                          label: _label,
                        );
                  Navigator.pop(context, (
                    cond: cond,
                    noVisit: noVisit != null && noVisit > 0 ? noVisit : null,
                  ));
                },
                child: Text(language.translate('common_save')),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class LoyaltyBirthdaysTab extends StatefulWidget {
  const LoyaltyBirthdaysTab({super.key});

  @override
  State<LoyaltyBirthdaysTab> createState() => _LoyaltyBirthdaysTabState();
}

class _LoyaltyBirthdaysTabState extends State<LoyaltyBirthdaysTab> {
  var _view = 'list';
  var _days = 30;
  String? _format;
  var _loading = true;
  String? _error;
  List<LoyaltyBirthday> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final rows = await context.read<LoyaltyRepository>().birthdays(
        days: _days,
        fmt: _format,
      );
      if (!mounted) return;
      setState(() {
        _rows = rows;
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

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final v in const ['list', 'calendar', 'gifts'])
              ChoiceChip(
                label: Text(language.translate('loyalty_bd_view_$v')),
                selected: _view == v,
                onSelected: (_) => setState(() => _view = v),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_view == 'gifts')
          const PersonalGiftsReportSection()
        else ...[
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (_view == 'list')
                for (final days in const [7, 14, 30])
                  ChoiceChip(
                    label: Text(
                      language.translate('loyalty_days', params: {'n': days}),
                    ),
                    selected: _days == days,
                    onSelected: (_) {
                      setState(() => _days = days);
                      _load();
                    },
                  ),
              for (final fmt in kLoyaltyFormats)
                FilterChip(
                  label: Text(loyaltyFormatLabel(language, fmt)),
                  selected: _format == fmt,
                  onSelected: (selected) {
                    setState(() => _format = selected ? fmt : null);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_view == 'calendar')
            BirthdaysCalendarSection(format: _format)
          else if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Text(language.resolveMessage(_error!))
          else if (_rows.isEmpty)
            Text(language.translate('loyalty_birthdays_empty'))
          else
            for (final row in _rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(row.name),
                subtitle: Text(
                  [
                    '${row.dayMonth} · ${row.phone} · ${loyaltyStatusLabel(language, row.status)}',
                    if (row.favGroups.isNotEmpty) row.favGroups.join(', '),
                  ].join('\n'),
                ),
                trailing: Text(_when(language, row.daysUntil)),
              ),
        ],
      ],
    );
  }

  String _when(LanguageCubit language, int days) {
    if (days <= 0) return language.translate('loyalty_birthdays_today');
    if (days == 1) return language.translate('loyalty_birthdays_tomorrow');
    return language.translate('loyalty_birthdays_in', params: {'n': days});
  }
}

class LoyaltyMessagesTab extends StatefulWidget {
  const LoyaltyMessagesTab({super.key, this.canEdit = false});

  final bool canEdit;

  @override
  State<LoyaltyMessagesTab> createState() => _LoyaltyMessagesTabState();
}

class _LoyaltyMessagesTabState extends State<LoyaltyMessagesTab> {
  var _view = 'messages';
  var _loading = true;
  String? _error;
  LoyaltyMessageSummary? _summary;
  List<LoyaltyMessageRow> _rows = const [];
  List<LoyaltyBroadcastRow> _broadcasts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final repo = context.read<LoyaltyRepository>();
      final results = await Future.wait<Object>([
        repo.messageSummary(),
        repo.messages(),
        repo.broadcasts().catchError(
          (Object _) => const <LoyaltyBroadcastRow>[],
        ),
      ]);
      if (!mounted) return;
      setState(() {
        _summary = results[0] as LoyaltyMessageSummary;
        _rows = results[1] as List<LoyaltyMessageRow>;
        _broadcasts = results[2] as List<LoyaltyBroadcastRow>;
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

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final summary = _summary;
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && summary == null) {
      return Center(child: Text(language.resolveMessage(_error!)));
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          if (summary != null) ...[
            Text(
              '${language.translate('loyalty_msg_fcm')} ${summary.fcm} · ${language.translate('loyalty_msg_telegram')} ${summary.telegram} · ${language.translate('loyalty_msg_sms')} ${summary.smsUsed}/${summary.smsLimit} · ${language.translate('loyalty_msg_app')} ${summary.app}',
            ),
            if (summary.lastRuns.isNotEmpty)
              Text(
                summary.lastRuns.entries
                    .map((e) => '${e.key}: ${e.value}')
                    .join(' · '),
                style: context.textStyles.captionSans.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: Text(language.translate('loyalty_tab_messages')),
                selected: _view == 'messages',
                onSelected: (_) => setState(() => _view = 'messages'),
              ),
              ChoiceChip(
                label: Text(
                  '${language.translate('loyalty_broadcast')} (${_broadcasts.length})',
                ),
                selected: _view == 'broadcasts',
                onSelected: (_) => setState(() => _view = 'broadcasts'),
              ),
              ChoiceChip(
                label: Text(language.translate('loyalty_tpl_tab')),
                selected: _view == 'templates',
                onSelected: (_) => setState(() => _view = 'templates'),
              ),
              ChoiceChip(
                label: Text(language.translate('loyalty_forecast_tab')),
                selected: _view == 'forecast',
                onSelected: (_) => setState(() => _view = 'forecast'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_view == 'forecast')
            const LoyaltyForecastSection()
          else if (_view == 'templates')
            LoyaltyTemplatesSection(canEdit: widget.canEdit)
          else if (_view == 'broadcasts') ...[
            if (_broadcasts.isEmpty)
              Text(language.translate('loyalty_messages_empty'))
            else
              for (final b in _broadcasts)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${b.recipients} · ${b.createdAt}${b.author != null ? ' · ${b.author}' : ''}',
                  ),
                  subtitle: Text(
                    b.textRu ?? b.textTj ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
          ] else if (_rows.isEmpty)
            Text(language.translate('loyalty_messages_empty'))
          else
            for (final row in _rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  row.memberName.isEmpty
                      ? loyaltyMessageKindLabel(language, row.kind)
                      : row.memberName,
                ),
                subtitle: Text(
                  '${loyaltyMessageKindLabel(language, row.kind)} · ${row.channel} · ${row.state}\n${row.text}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
        ],
      ),
    );
  }
}

class LoyaltyReportsTab extends StatefulWidget {
  const LoyaltyReportsTab({super.key, this.canPurchases = false});

  final bool canPurchases;

  @override
  State<LoyaltyReportsTab> createState() => _LoyaltyReportsTabState();
}

class _LoyaltyReportsTabState extends State<LoyaltyReportsTab> {
  String _section = 'overview';
  var _loading = true;
  var _syncing = false;
  String? _error;
  LoyaltyDashboard? _dashboard;
  List<IdentifiedSlice> _identified = const [];
  LoyaltyGiftsReport? _gifts;
  ProductsReport? _products;
  List<PairRow> _pairs = const [];
  ItemsQuality? _itemsQuality;
  LoyaltyCostReport? _cost;
  LoyaltyDebtsReport? _debts;
  LoyaltySuspiciousReport? _suspicious;
  LoyaltyOnecChecksReport? _onecChecks;
  String _productsBy = 'product';
  String? _productsFmt;
  late String _onecDay;
  var _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _onecDay = DateTime.now().toIso8601String().substring(0, 10);
    _load();
  }

  String get _dFrom => DateTime.now()
      .subtract(const Duration(days: 30))
      .toIso8601String()
      .substring(0, 10);
  String get _dTo => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> _load() async {
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<LoyaltyRepository>();
      switch (_section) {
        case 'overview':
          final results = await Future.wait<Object>([
            repo.dashboard(),
            repo.identified().catchError(
              (Object _) => const <IdentifiedSlice>[],
            ),
          ]);
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _dashboard = results[0] as LoyaltyDashboard;
            _identified = results[1] as List<IdentifiedSlice>;
            _loading = false;
          });
        case 'gifts':
          final g = await repo.giftsReport();
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _gifts = g;
            _loading = false;
          });
        case 'products':
          final results = await Future.wait<Object?>([
            repo.productsReport(
              dFrom: _dFrom,
              dTo: _dTo,
              by: _productsBy,
              fmt: _productsFmt,
            ),
            repo
                .pairsReport(dFrom: _dFrom, dTo: _dTo, fmt: _productsFmt)
                .catchError((Object _) => const <PairRow>[]),
            repo
                .itemsQualityReport(from: _dFrom, to: _dTo)
                .then<ItemsQuality?>((v) => v)
                .catchError((Object _) => null),
          ]);
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _products = results[0] as ProductsReport;
            _pairs = results[1] as List<PairRow>;
            _itemsQuality = results[2] as ItemsQuality?;
            _loading = false;
          });
        case 'cost':
          final c = await repo.costReport();
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _cost = c;
            _loading = false;
          });
        case 'debts':
          final d = await repo.debtsReport();
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _debts = d;
            _loading = false;
          });
        case 'suspicious':
          final s = await repo.suspiciousReport();
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _suspicious = s;
            _loading = false;
          });
        case 'onec_checks':
          final oc = await repo.onecChecksReport(_onecDay);
          if (!mounted || seq != _loadSeq) return;
          setState(() {
            _onecChecks = oc;
            _loading = false;
          });
      }
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _syncOnecChecks() async {
    setState(() => _syncing = true);
    try {
      final oc = await context.read<LoyaltyRepository>().syncOnecChecks(
        _onecDay,
      );
      if (!mounted) return;
      setState(() {
        _onecChecks = oc;
        _syncing = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _syncing = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;

    String money(double value) => formatLocalizedNumber(
      context,
      value,
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    );
    String pct(double? v) =>
        v == null ? '—' : '${(v * 100).toStringAsFixed(1)}%';

    final sections = <(String, String)>[
      ('overview', language.translate('loyalty_rep_overview')),
      ('gifts', language.translate('loyalty_rep_gifts')),
      if (widget.canPurchases)
        ('products', language.translate('loyalty_rep_products')),
      ('cost', language.translate('loyalty_rep_cost')),
      ('debts', language.translate('loyalty_debt')),
      ('suspicious', language.translate('loyalty_rep_suspicious')),
      ('onec_checks', language.translate('loyalty_rep_onec_checks')),
    ];

    Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(k)),
          Text(v, style: text.bodyMono),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final s in sections)
                ChoiceChip(
                  label: Text(s.$2),
                  selected: _section == s.$1,
                  onSelected: (_) {
                    if (_section == s.$1) return;
                    setState(() => _section = s.$1);
                    _load();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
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
          else if (_section == 'overview' && _dashboard != null) ...[
            kv(
              language.translate('loyalty_stat_members'),
              '${_dashboard!.membersTotal}',
            ),
            kv(
              language.translate('loyalty_reports_new'),
              '${_dashboard!.membersNew}',
            ),
            kv(
              language.translate('loyalty_reports_bills'),
              '${_dashboard!.billsCount}',
            ),
            kv(
              language.translate('loyalty_reports_amount'),
              money(_dashboard!.billsAmount),
            ),
            kv(
              language.translate('loyalty_reports_average'),
              money(_dashboard!.billsAverage),
            ),
            kv(
              language.translate('loyalty_reports_accrued'),
              money(_dashboard!.accrued),
            ),
            kv(
              language.translate('loyalty_reports_burned'),
              money(_dashboard!.burned),
            ),
            kv(
              language.translate('loyalty_reports_liability'),
              money(_dashboard!.balance),
            ),
            if (_dashboard!.onHold > 0)
              kv(
                language.translate('loyalty_on_hold'),
                money(_dashboard!.onHold),
              ),
            kv(language.translate('loyalty_debt'), money(_dashboard!.debt)),
            kv(
              language.translate('loyalty_pos_coupon'),
              money(_dashboard!.couponUsed),
            ),
            kv(
              language.translate('loyalty_reports_dob'),
              money(_dashboard!.dobBonus),
            ),
            if (_dashboard!.welcomeBonusCount > 0 ||
                _dashboard!.welcomeBonusAmount > 0)
              kv(
                language.translate('loyalty_welcome_gift'),
                '${money(_dashboard!.welcomeBonusAmount)} (${_dashboard!.welcomeBonusCount})',
              ),
            if (_dashboard!.segments.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                language.translate('loyalty_reports_segments'),
                style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final code in const [
                    'AA',
                    'AB',
                    'AC',
                    'BA',
                    'BB',
                    'BC',
                    'CA',
                    'CB',
                    'CC',
                  ])
                    if (_dashboard!.segments.containsKey(code))
                      Chip(label: Text('$code ${_dashboard!.segments[code]}')),
                ],
              ),
            ],
            if (_identified.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                language.translate('loyalty_reports_identified'),
                style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
              ),
              for (final slice in _identified)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(loyaltyFormatLabel(language, slice.name)),
                  subtitle: Text(
                    '${language.translate('loyalty_reports_bills')}: ${slice.bills}',
                  ),
                  trailing: Text(pct(slice.shareAmount)),
                ),
            ],
          ] else if (_section == 'gifts' && _gifts != null) ...[
            kv(
              language.translate('loyalty_pos_coupon'),
              '${_gifts!.couponsUsed}/${_gifts!.couponsIssued} · ${money(_gifts!.couponsUsedAmount)}',
            ),
            kv(
              language.translate('loyalty_reports_dob'),
              '${_gifts!.dobCount} · ${money(_gifts!.dobAmount)}',
            ),
            kv(
              language.translate('loyalty_welcome_gift'),
              '${_gifts!.welcomeCount} · ${money(_gifts!.welcomeAmount)}',
            ),
            if (_gifts!.avgWithCoupon != null)
              kv(
                language.translate('loyalty_rep_avg_coupon'),
                money(_gifts!.avgWithCoupon!),
              ),
            if (_gifts!.avgWithoutCoupon != null)
              kv(
                language.translate('loyalty_rep_avg_no_coupon'),
                money(_gifts!.avgWithoutCoupon!),
              ),
            if (_gifts!.birthdayMembers > 0)
              kv(
                language.translate('loyalty_rep_bd_returned'),
                '${_gifts!.birthdayReturned}/${_gifts!.birthdayMembers} (${pct(_gifts!.birthdayShare)})',
              ),
          ] else if (_section == 'products' && _products != null) ...[
            Wrap(
              spacing: 6,
              children: [
                ChoiceChip(
                  label: Text(language.translate('loyalty_abc_by_prod')),
                  selected: _productsBy == 'product',
                  onSelected: (_) {
                    setState(() => _productsBy = 'product');
                    _load();
                  },
                ),
                ChoiceChip(
                  label: Text(language.translate('loyalty_abc_by_group')),
                  selected: _productsBy == 'group',
                  onSelected: (_) {
                    setState(() => _productsBy = 'group');
                    _load();
                  },
                ),
                for (final fmt in kLoyaltyFormats)
                  FilterChip(
                    label: Text(loyaltyFormatLabel(language, fmt)),
                    selected: _productsFmt == fmt,
                    onSelected: (selected) {
                      setState(() => _productsFmt = selected ? fmt : null);
                      _load();
                    },
                  ),
              ],
            ),
            if (_itemsQuality != null) ...[
              const SizedBox(height: 8),
              kv(
                language.translate('loyalty_rep_items_coverage'),
                '${pct(_itemsQuality!.shareWithItems)} (${_itemsQuality!.ok}/${_itemsQuality!.bills})',
              ),
            ],
            const SizedBox(height: 8),
            for (final r in _products!.rows.take(30))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text(r.abcClass)),
                title: Text(r.name),
                subtitle: Text('${pct(r.share)} · ${r.bills} · ${r.clients}'),
                trailing: Text(money(r.amount), style: text.bodyMono),
              ),
            if (_pairs.isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                language.translate('loyalty_rep_pairs'),
                style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
              ),
              for (final p in _pairs.take(15))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${p.aName} + ${p.bName}'),
                  trailing: Text('${p.bills} · ${pct(p.support)}'),
                ),
            ],
          ] else if (_section == 'cost' && _cost != null) ...[
            kv('MTD', '${money(_cost!.mtdCost)} · ${pct(_cost!.mtdPct)}'),
            kv('30d', '${money(_cost!.r30Cost)} · ${pct(_cost!.r30Pct)}'),
            kv(
              language.translate('loyalty_cfg_cost_guard'),
              pct(_cost!.threshold),
            ),
          ] else if (_section == 'debts' && _debts != null) ...[
            kv(
              language.translate('loyalty_debt'),
              '${money(_debts!.total)} (${_debts!.count})',
            ),
            for (final d in _debts!.items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(d.name),
                subtitle: Text(d.phone),
                trailing: Text(money(d.debt), style: text.bodyMono),
              ),
          ] else if (_section == 'suspicious' && _suspicious != null) ...[
            if (_suspicious!.items.isEmpty)
              Text(language.translate('loyalty_rep_empty'))
            else
              for (final s in _suspicious!.items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${s.kind} · ${s.name}'),
                  subtitle: Text('${s.day} · ${s.phone}'),
                  trailing: s.amount != null ? Text(money(s.amount!)) : null,
                ),
          ] else if (_section == 'onec_checks' && _onecChecks != null) ...[
            Row(
              children: [
                Expanded(child: Text(_onecChecks!.day, style: text.bodyMono)),
                ElevatedButton(
                  onPressed: _syncing ? null : _syncOnecChecks,
                  child: Text(language.translate('loyalty_rep_onec_sync')),
                ),
              ],
            ),
            const SizedBox(height: 8),
            kv(
              '1С',
              '${_onecChecks!.onecChecks} / ${_onecChecks!.onecReturns}',
            ),
            kv(
              language.translate('loyalty_rep_matched'),
              '${_onecChecks!.matched}',
            ),
            kv(
              language.translate('loyalty_rep_mismatch'),
              '${_onecChecks!.amountMismatch}',
            ),
            kv(
              language.translate('loyalty_rep_missing'),
              '${_onecChecks!.missingInOnec}',
            ),
            if (_onecChecks!.syncError != null)
              Text(
                _onecChecks!.syncError!,
                style: TextStyle(color: colors.accentRed),
              ),
          ],
        ],
      ),
    );
  }
}

class LoyaltySettingsTab extends StatefulWidget {
  const LoyaltySettingsTab({
    super.key,
    required this.state,
    required this.canEdit,
    required this.onChanged,
  });

  final LoyaltyProgramState state;
  final bool canEdit;
  final VoidCallback onChanged;

  @override
  State<LoyaltySettingsTab> createState() => _LoyaltySettingsTabState();
}

class _LoyaltySettingsTabState extends State<LoyaltySettingsTab> {
  final _title = TextEditingController();
  final _slug = TextEditingController();
  var _busy = false;
  String? _error;
  List<String> _onecRegisters = const [];
  List<PosRegisterLite> _posRegisters = const [];

  @override
  void initState() {
    super.initState();
    _title.text = widget.state.program?.title ?? 'ПАЙК';
    _loadRegisters();
  }

  @override
  void didUpdateWidget(covariant LoyaltySettingsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldTitle = oldWidget.state.program?.title;
    final newTitle = widget.state.program?.title;
    if (newTitle != null && newTitle != oldTitle && _title.text == oldTitle) {
      _title.text = newTitle;
    }
  }

  Future<void> _loadRegisters() async {
    final repo = context.read<LoyaltyRepository>();
    final results = await Future.wait<Object>([
      repo.posRegisters().catchError((Object _) => const <PosRegisterLite>[]),
      repo.onecRegisters().catchError((Object _) => const <String>[]),
    ]);
    if (!mounted) return;
    setState(() {
      _posRegisters = results[0] as List<PosRegisterLite>;
      _onecRegisters = results[1] as List<String>;
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _slug.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      widget.onChanged();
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
    final program = widget.state.program;
    final colors = context.colors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        if (program == null) ...[
          Text(language.translate('loyalty_no_program')),
          const SizedBox(height: 8),
          TextField(
            controller: _title,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_program_title'),
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _slug,
            decoration: InputDecoration(
              labelText: language.translate('loyalty_program_slug'),
              helperText: language.translate('loyalty_slug_hint'),
            ),
          ),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: !widget.canEdit || _busy
                ? null
                : () => _run(() async {
                    await context.read<LoyaltyRepository>().createProgram(
                      title: _title.text,
                      slug: _slug.text,
                    );
                  }),
            child: Text(language.translate('loyalty_create')),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _title,
                  enabled: widget.canEdit,
                  decoration: InputDecoration(
                    labelText: language.translate('loyalty_program_title'),
                  ),
                ),
              ),
              if (widget.canEdit) ...[
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _busy
                      ? null
                      : () {
                          final trimmed = _title.text.trim();
                          if (trimmed.isEmpty || trimmed == program.title) {
                            return;
                          }
                          _run(() async {
                            await context
                                .read<LoyaltyRepository>()
                                .updateProgram(title: trimmed);
                          });
                        },
                  child: Text(language.translate('common_save')),
                ),
              ],
            ],
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              language.translate(
                program.enabled ? 'loyalty_enabled' : 'loyalty_disabled',
              ),
            ),
            value: program.enabled,
            activeTrackColor: colors.brand,
            onChanged: !widget.canEdit || _busy
                ? null
                : (value) => _run(() async {
                    await context.read<LoyaltyRepository>().updateProgram(
                      enabled: value,
                      title: _title.text.trim() == program.title
                          ? null
                          : _title.text,
                    );
                  }),
          ),
          if (widget.state.appLink != null)
            SelectableText(widget.state.appLink!),
          const SizedBox(height: 12),
          Text(
            language.translate('loyalty_stat_terminals'),
            style: context.textStyles.bodySans.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final terminal in widget.state.terminals)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(terminal.name),
              subtitle: Text(
                [
                  loyaltyFormatLabel(language, terminal.formatCode),
                  if (terminal.posSystem != '1c')
                    loyaltyPosSystemLabel(language, terminal.posSystem),
                  if (terminal.coinEnabled)
                    language.translate('loyalty_pos_coin'),
                  if (terminal.posRegisterId != null)
                    'PAYK #${terminal.posRegisterId}',
                  if (terminal.onecRegister != null &&
                      terminal.onecRegister!.isNotEmpty)
                    '1С: ${terminal.onecRegister}',
                ].join(' · '),
              ),
              trailing: widget.canEdit
                  ? Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          onPressed: _busy
                              ? null
                              : () async {
                                  final changed =
                                      await showEditLoyaltyTerminalDialog(
                                        context,
                                        terminal: terminal,
                                        onecRegisters: _onecRegisters,
                                        posRegisters: _posRegisters,
                                      );
                                  if (changed) widget.onChanged();
                                },
                          icon: const Icon(TablerIcons.edit, size: 18),
                        ),
                        Switch.adaptive(
                          value: terminal.isActive,
                          activeTrackColor: colors.brand,
                          onChanged: _busy
                              ? null
                              : (value) => _run(() async {
                                  await context
                                      .read<LoyaltyRepository>()
                                      .updateTerminal(
                                        terminal.id,
                                        isActive: value,
                                      );
                                }),
                        ),
                      ],
                    )
                  : Text(
                      language.translate(
                        terminal.isActive
                            ? 'loyalty_terminal_active'
                            : 'loyalty_disabled',
                      ),
                    ),
            ),
          if (widget.canEdit)
            TextButton(
              onPressed: _busy ? null : _addTerminal,
              child: Text(language.translate('loyalty_terminal_add')),
            ),
          const Divider(height: 24),
          LoyaltyConfigEditorSection(
            state: widget.state,
            canEdit: widget.canEdit,
            onSaved: widget.onChanged,
          ),
          const Divider(height: 24),
          LoyaltyOnecConnectionsSection(canEdit: widget.canEdit),
          const Divider(height: 24),
          LoyaltyOnecApiSection(
            terminals: widget.state.terminals,
            canEdit: widget.canEdit,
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

  Future<void> _addTerminal() async {
    final language = context.read<LanguageCubit>();
    final name = TextEditingController();
    var format = 'SM';
    var posSystem = '1c';
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: Text(language.translate('loyalty_terminal_add')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                  onChanged: (value) {
                    if (value != null) setDialog(() => format = value);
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
                  onChanged: (value) {
                    if (value != null) setDialog(() => posSystem = value);
                  },
                ),
              ],
            ),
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
      ),
    );
    final title = name.text.trim();
    WidgetsBinding.instance.addPostFrameCallback((_) => name.dispose());
    if (ok != true || title.isEmpty || !mounted) return;
    await _run(() async {
      await context.read<LoyaltyRepository>().createTerminal(
        name: title,
        formatCode: format,
        posSystem: posSystem,
      );
    });
  }
}
