import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/network/api_client.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import 'loyalty_care_ui.dart';
import 'loyalty_format.dart';

/// «2026-12».
String monthKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// Ячейки сетки месяца с понедельника: null — пустая клетка до 1-го числа.
List<int?> monthGrid(int year, int month) {
  final first = DateTime(year, month);
  final days = DateTime(year, month + 1, 0).day;
  final lead = first.weekday - 1;
  return [
    for (var i = 0; i < lead; i++) null,
    for (var d = 1; d <= days; d++) d,
  ];
}

/// Календарь именинников: число людей по дням месяца; день — список.
class BirthdaysCalendarSection extends StatefulWidget {
  const BirthdaysCalendarSection({super.key, this.format, this.status});

  final String? format;
  final int? status;

  @override
  State<BirthdaysCalendarSection> createState() =>
      _BirthdaysCalendarSectionState();
}

class _BirthdaysCalendarSectionState extends State<BirthdaysCalendarSection> {
  late final LoyaltyCareRepository _repo = context
      .read<LoyaltyCareRepository>();
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  var _seq = 0;
  BirthdayCalendar? _cal;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant BirthdaysCalendarSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.format != widget.format ||
        oldWidget.status != widget.status) {
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_seq;
    setState(() {
      _cal = null;
      _error = null;
    });
    try {
      final cal = await _repo.birthdayCalendar(
        month: monthKey(_month),
        status: widget.status,
        fmt: widget.format,
      );
      if (mounted && seq == _seq) setState(() => _cal = cal);
    } catch (error) {
      if (mounted && seq == _seq) setState(() => _error = error.toString());
    }
  }

  void _shift(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
    _load();
  }

  Future<void> _openDay(int day) {
    final date = DateTime(_month.year, _month.month, day);
    return showBirthdayDaySheet(
      context,
      repo: _repo,
      date: date,
      format: widget.format,
      status: widget.status,
    );
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final cal = _cal;
    final now = DateTime.now();
    final monthIn = language.translate('loyalty_bd_month_in_${_month.month}');
    final grid = monthGrid(_month.year, _month.month);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: language.translate('loyalty_bd_prev'),
              onPressed: () => _shift(-1),
              icon: const Icon(TablerIcons.chevron_left),
            ),
            Expanded(
              child: Text(
                '${language.translate('loyalty_bd_month_${_month.month}')} ${_month.year}',
                textAlign: TextAlign.center,
                style: text.bodySans.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: language.translate('loyalty_bd_next'),
              onPressed: () => _shift(1),
              icon: const Icon(TablerIcons.chevron_right),
            ),
          ],
        ),
        if (_error != null)
          CareError(error: _error!, onRetry: _load)
        else if (cal == null)
          const CareLoading(rows: 4)
        else ...[
          Text(
            cal.total == 0
                ? language.translate(
                    'loyalty_bd_none',
                    params: {'month': monthIn},
                  )
                : language.translate(
                    'loyalty_bd_total',
                    params: {'month': monthIn, 'n': cal.total},
                  ),
            style: text.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var w = 1; w <= 7; w++)
                Expanded(
                  child: Text(
                    language.translate('loyalty_bd_wd_$w'),
                    textAlign: TextAlign.center,
                    style: text.smallSans.copyWith(color: colors.textSecondary),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (final day in grid)
                if (day == null)
                  const SizedBox.shrink()
                else
                  _DayCell(
                    day: day,
                    count: cal.countOn(day),
                    max: cal.max,
                    today:
                        now.year == _month.year &&
                        now.month == _month.month &&
                        now.day == day,
                    onTap: () => _openDay(day),
                  ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            language.translate('loyalty_bd_hint'),
            style: text.smallSans.copyWith(color: colors.textSecondary),
          ),
        ],
      ],
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.count,
    required this.max,
    required this.today,
    required this.onTap,
  });

  final int day;
  final int count;
  final int max;
  final bool today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = context.textStyles;
    final share = max <= 0 ? 0.0 : (count / max).clamp(0.0, 1.0);
    final bg = count == 0
        ? colors.surface
        : colors.brand.withValues(alpha: 0.12 + 0.5 * share);
    return Semantics(
      button: true,
      label: '$day: $count',
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: today ? colors.brand : colors.border,
              width: today ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$day', style: text.smallSans),
              if (count > 0)
                Text(
                  '$count',
                  style: text.smallSans.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showBirthdayDaySheet(
  BuildContext context, {
  required LoyaltyCareRepository repo,
  required DateTime date,
  String? format,
  int? status,
}) {
  final language = context.read<LanguageCubit>();
  return LedgerBottomSheet.show<void>(
    context: context,
    title:
        '${date.day} ${language.translate('loyalty_bd_month_of_${date.month}')}',
    builder: (ctx, _) => _DayBody(
      repo: repo,
      date: isoDay(date),
      format: format,
      status: status,
    ),
  );
}

class _DayBody extends StatefulWidget {
  const _DayBody({
    required this.repo,
    required this.date,
    this.format,
    this.status,
  });

  final LoyaltyCareRepository repo;
  final String date;
  final String? format;
  final int? status;

  @override
  State<_DayBody> createState() => _DayBodyState();
}

class _DayBodyState extends State<_DayBody> {
  BirthdayDay? _day;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final day = await widget.repo.birthdayDay(
        date: widget.date,
        status: widget.status,
        fmt: widget.format,
      );
      if (mounted) setState(() => _day = day);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final text = context.textStyles;
    final day = _day;
    if (_error != null) return CareError(error: _error!, onRetry: _load);
    if (day == null) return const CareLoading();
    if (day.items.isEmpty) {
      return CareEmpty(
        title: language.translate('loyalty_bd_day_empty'),
        hint: language.translate('loyalty_bd_day_empty_hint'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          language.translate('loyalty_bd_day_count', params: {'n': day.count}),
          style: text.captionSans.copyWith(color: colors.textSecondary),
        ),
        for (final r in day.items)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundImage: r.avatarUrl == null
                  ? null
                  : NetworkImage(ApiClient().mediaUrl(r.avatarUrl)),
              child: r.avatarUrl == null
                  ? Text(r.name.isEmpty ? '?' : r.name.characters.first)
                  : null,
            ),
            title: Text(
              r.age == null
                  ? r.name
                  : '${r.name} · ${language.translate('loyalty_bd_turns', params: {'n': r.age})}',
            ),
            subtitle: Text(
              [
                [
                  loyaltyStatusLabel(language, r.status),
                  ?r.segment,
                  if (r.formats.isNotEmpty)
                    r.formats
                        .map((f) => loyaltyFormatLabel(language, f))
                        .join(', '),
                ].join(' · '),
                if (r.lastPurchase != null)
                  '${language.translate('loyalty_bd_last')}: ${careDate(r.lastPurchase!.date)} · ${careMoney(context, r.lastPurchase!.amount)}',
                '${language.translate('loyalty_bd_gift')}: ${language.translate('loyalty_bd_coupon_${r.giftState}')}'
                    '${r.giftAmount != null ? ' · ${careMoney(context, r.giftAmount!)}' : ''}'
                    '${r.giftValidTo != null ? ' · ${careDate(r.giftValidTo)}' : ''}',
                [
                  if (r.shoe != null)
                    language.translate(
                      'loyalty_pgift_size_shoe',
                      params: {'v': r.shoe},
                    ),
                  if (r.pants != null)
                    language.translate(
                      'loyalty_pgift_size_pants',
                      params: {'v': r.pants},
                    ),
                  if (r.top != null)
                    language.translate(
                      'loyalty_pgift_size_top',
                      params: {'v': r.top},
                    ),
                ].join(' · '),
              ].where((s) => s.isNotEmpty).join('\n'),
            ),
            isThreeLine: true,
          ),
      ],
    );
  }
}
