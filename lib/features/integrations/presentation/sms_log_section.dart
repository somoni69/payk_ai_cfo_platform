import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/lifecycle/foreground_ticker.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/network/user_facing_error.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';
import '../domain/integrations_models.dart';
import '../domain/integrations_repository.dart';

/// Журнал SMS через payom.tj: сводка за 24 ч, пробная SMS, поиск по номеру,
/// фильтр недоставленных, пагинация и автообновление каждые 30 секунд.
class SmsLogSection extends StatefulWidget {
  const SmsLogSection({super.key, this.refreshToken = 0});

  /// Изменение токена инициирует перезагрузку первой страницы журнала.
  final int refreshToken;

  @override
  State<SmsLogSection> createState() => _SmsLogSectionState();
}

class _SmsLogSectionState extends State<SmsLogSection>
    with AutomaticKeepAliveClientMixin {
  static const _autoRefreshInterval = Duration(seconds: 30);
  static const _searchDebounceDelay = Duration(milliseconds: 400);

  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _testPhoneController = TextEditingController();

  List<SmsLogEntry> _items = const [];
  SmsLogSummary? _summary;
  bool _more = false;
  int _keepDays = 90;
  int _pagesLoaded = 0;

  bool _loading = true;
  bool _refreshing = false;
  bool _loadingMore = false;
  bool _sendingTest = false;
  String? _error;

  bool _failedOnly = false;
  String _debouncedDigits = '';

  Timer? _searchDebounce;
  ForegroundTicker? _autoRefresh;
  int _requestSeq = 0;
  // Captured in build: a hidden tab (TickerMode off) must not poll.
  bool _tickersEnabled = true;

  // Keeps the loaded log (and scroll position) when the section scrolls out
  // of a lazy list, instead of refetching it every time it comes back.
  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _loadFirstPage(silent: false);
    // Pauses in background and refreshes at once on return to foreground.
    _autoRefresh = ForegroundTicker(_autoRefreshInterval, _onAutoRefreshTick);
  }

  void _onAutoRefreshTick() {
    // Автообновление только пока открыта одна страница, чтобы «Показать ещё»
    // не сбрасывало прокрутку и не плодило цепочку запросов. Скрытая вкладка
    // (TickerMode off) тоже не опрашивает сервер.
    if (!mounted ||
        !_tickersEnabled ||
        _pagesLoaded > 1 ||
        _loading ||
        _refreshing ||
        _loadingMore) {
      return;
    }
    _loadFirstPage(silent: true);
  }

  @override
  void didUpdateWidget(covariant SmsLogSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) {
      _loadFirstPage(silent: _items.isNotEmpty);
    }
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _autoRefresh?.dispose();
    _searchController.dispose();
    _testPhoneController.dispose();
    super.dispose();
  }

  Future<void> _loadFirstPage({required bool silent}) async {
    final seq = ++_requestSeq;
    if (mounted) {
      setState(() {
        // A first-page reload supersedes any "load more" in flight.
        _loadingMore = false;
        if (silent) {
          _refreshing = true;
        } else {
          _loading = true;
          _error = null;
        }
      });
    }

    try {
      final page = await context.read<IntegrationsRepository>().getSmsLog(
        q: _debouncedDigits,
        failedOnly: _failedOnly,
      );
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _items = page.items;
        _summary = page.summary;
        _more = page.more;
        _keepDays = page.keepDays;
        _pagesLoaded = 1;
        _loading = false;
        _refreshing = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        // Always surface the error: with rows on screen a compact banner
        // shows them as stale (e.g. a filter change that failed).
        _error = userFacingError(e, fallback: ErrorKeys.loadFailed);
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_more || _items.isEmpty) return;
    final seq = _requestSeq;
    final beforeId = _items.last.id;
    setState(() => _loadingMore = true);
    try {
      final page = await context.read<IntegrationsRepository>().getSmsLog(
        q: _debouncedDigits,
        failedOnly: _failedOnly,
        beforeId: beforeId,
      );
      if (!mounted || seq != _requestSeq) return;
      final existingIds = {for (final item in _items) item.id};
      final appended = [
        ..._items,
        for (final item in page.items)
          if (!existingIds.contains(item.id)) item,
      ];
      setState(() {
        _items = appended;
        _more = page.more;
        _pagesLoaded = _pagesLoaded + 1;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || seq != _requestSeq) return;
      final locale = context.read<LanguageCubit>();
      final colors = context.colors;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            locale.resolveMessage(
              userFacingError(e, fallback: ErrorKeys.loadFailed),
            ),
          ),
          backgroundColor: colors.accentRed,
        ),
      );
    } finally {
      // Never leave the button spinning (stale request, error, superseded).
      if (mounted && _loadingMore) setState(() => _loadingMore = false);
    }
  }

  void _onSearchChanged(String raw) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(_searchDebounceDelay, () {
      if (!mounted) return;
      final digits = raw.replaceAll(RegExp(r'\D'), '');
      if (digits == _debouncedDigits) return;
      setState(() => _debouncedDigits = digits);
      _loadFirstPage(silent: false);
    });
  }

  void _clearSearch() {
    _searchController.clear();
    _searchDebounce?.cancel();
    if (_debouncedDigits.isNotEmpty) {
      setState(() => _debouncedDigits = '');
      _loadFirstPage(silent: false);
    }
  }

  void _toggleFailedOnly(bool selected) {
    if (_failedOnly == selected) return;
    setState(() => _failedOnly = selected);
    _loadFirstPage(silent: false);
  }

  Future<void> _sendTestSms() async {
    final normalized = normalizeSmsTestPhone(_testPhoneController.text);
    if (normalized == null || _sendingTest) return;

    setState(() => _sendingTest = true);
    final locale = context.read<LanguageCubit>();
    final colors = context.colors;

    // Only a request the server processed adds a row to the log; a network
    // error or "not configured" must not trigger a pointless reload.
    var reloadLog = false;
    try {
      final result = await context.read<IntegrationsRepository>().testSms(
        normalized,
      );
      if (!mounted) return;
      reloadLog = result.ok || result.reason != 'not_configured';
      if (result.ok) {
        _testPhoneController.clear();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(locale.translate('integrations_sms_test_sent')),
            backgroundColor: colors.accentGreen,
          ),
        );
      } else {
        final message = result.reason == 'not_configured'
            ? locale.translate('integrations_sms_not_configured')
            : _rejectedMessage(locale, result);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: colors.accentRed),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            locale.resolveMessage(
              userFacingError(e, fallback: 'integrations_sms_test_failed'),
            ),
          ),
          backgroundColor: colors.accentRed,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _sendingTest = false);
        if (reloadLog) _loadFirstPage(silent: _items.isNotEmpty);
      }
    }
  }

  String _rejectedMessage(LanguageCubit locale, SmsTestResult result) {
    final base = locale.translate('integrations_sms_test_rejected');
    final extra = (result.detail != null && result.detail!.trim().isNotEmpty)
        ? result.detail!.trim()
        : (result.reason ?? '').trim();
    return extra.isEmpty ? base : '$base: $extra';
  }

  String _statusLabel(LanguageCubit locale, SmsLogEntry row) {
    final key = 'integrations_sms_status_${row.status}';
    final translated = locale.translate(key);
    if (translated != key) return translated;
    return row.statusLabel.isNotEmpty ? row.statusLabel : row.status;
  }

  String _kindLabel(LanguageCubit locale, SmsLogEntry row) {
    final key = 'integrations_sms_kind_${row.kind}';
    final translated = locale.translate(key);
    if (translated != key) return translated;
    return row.kindLabel.isNotEmpty ? row.kindLabel : row.kind;
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    _tickersEnabled = TickerMode.valuesOf(context).enabled;
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();
    final filtered = _debouncedDigits.isNotEmpty || _failedOnly;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    locale.translate('integrations_sms_log_title'),
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    locale.translate(
                      'integrations_sms_log_subtitle',
                      params: {'n': '$_keepDays'},
                    ),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: (_loading || _refreshing)
                  ? null
                  : () => _loadFirstPage(silent: _items.isNotEmpty),
              tooltip: locale.translate('integrations_sms_log_refresh'),
              icon: _refreshing
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colors.brand,
                      ),
                    )
                  : Icon(
                      TablerIcons.refresh,
                      size: 18,
                      color: colors.textSecondary,
                    ),
            ),
          ],
        ),
        const SizedBox(height: 10),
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
              if (_summary != null) ...[
                _SummaryGrid(summary: _summary!),
                const SizedBox(height: 10),
              ],
              Text(
                locale.translate('integrations_sms_log_legend'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                  fontSize: 11.5,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceNested,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Rebuild only this row per keystroke, not every log row.
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _testPhoneController,
                      builder: (context, value, _) {
                        final testPhoneValid =
                            normalizeSmsTestPhone(value.text) != null;
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _testPhoneController,
                                keyboardType: TextInputType.phone,
                                maxLength: 20,
                                onSubmitted: (_) {
                                  if (testPhoneValid && !_sendingTest) {
                                    _sendTestSms();
                                  }
                                },
                                decoration: InputDecoration(
                                  counterText: '',
                                  isDense: true,
                                  labelText: locale.translate(
                                    'integrations_sms_test_label',
                                  ),
                                  hintText: '90 111 22 33',
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: testPhoneValid && !_sendingTest
                                  ? _sendTestSms
                                  : null,
                              icon: _sendingTest
                                  ? SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.brand,
                                      ),
                                    )
                                  : const Icon(TablerIcons.send, size: 16),
                              label: Text(
                                locale.translate('integrations_sms_test_send'),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Text(
                      locale.translate('integrations_sms_test_hint'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _searchController,
                builder: (context, value, _) => TextField(
                  controller: _searchController,
                  keyboardType: TextInputType.phone,
                  maxLength: 20,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: locale.translate('integrations_sms_log_search'),
                    prefixIcon: const Icon(TablerIcons.search, size: 18),
                    suffixIcon: value.text.isNotEmpty
                        ? IconButton(
                            onPressed: _clearSearch,
                            icon: const Icon(TablerIcons.x, size: 16),
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              FilterChip(
                selected: _failedOnly,
                onSelected: _toggleFailedOnly,
                label: Text(
                  locale.translate('integrations_sms_log_failed_only'),
                  style: textStyles.captionSans.copyWith(
                    color: _failedOnly ? colors.accentRed : colors.textPrimary,
                    fontWeight: _failedOnly ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
                selectedColor: colors.accentRed.withValues(alpha: 0.12),
                checkmarkColor: colors.accentRed,
                side: BorderSide(
                  color: _failedOnly
                      ? colors.accentRed.withValues(alpha: 0.4)
                      : colors.border,
                ),
              ),
              const SizedBox(height: 12),
              if (_loading && _items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: LedgerShimmer(child: LedgerTextBlockShimmer()),
                )
              else if (_error != null && _items.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.accentRed.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.accentRed.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        locale.resolveMessage(_error!),
                        style: textStyles.captionSans.copyWith(
                          color: colors.accentRed,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () => _loadFirstPage(silent: false),
                        icon: const Icon(TablerIcons.refresh, size: 16),
                        label: Text(locale.translate('common_retry')),
                      ),
                    ],
                  ),
                )
              else if (_items.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surfaceNested,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    locale.translate(
                      filtered
                          ? 'integrations_sms_log_empty_filtered'
                          : 'integrations_sms_log_empty',
                    ),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                )
              else ...[
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Icon(
                          TablerIcons.alert_circle,
                          size: 16,
                          color: colors.accentRed,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            locale.resolveMessage(_error!),
                            style: textStyles.captionSans.copyWith(
                              color: colors.accentRed,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => _loadFirstPage(silent: true),
                          child: Text(locale.translate('common_retry')),
                        ),
                      ],
                    ),
                  ),
                for (var i = 0; i < _items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _SmsLogRowTile(
                    row: _items[i],
                    kindLabel: _kindLabel(locale, _items[i]),
                    statusLabel: _statusLabel(locale, _items[i]),
                  ),
                ],
                if (_more) ...[
                  const SizedBox(height: 12),
                  Center(
                    child: OutlinedButton(
                      onPressed: _loadingMore ? null : _loadMore,
                      child: _loadingMore
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.brand,
                              ),
                            )
                          : Text(locale.translate('integrations_sms_log_more')),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryGrid extends StatelessWidget {
  const _SummaryGrid({required this.summary});

  final SmsLogSummary summary;

  @override
  Widget build(BuildContext context) {
    final locale = context.watch<LanguageCubit>();
    final colors = context.colors;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _SummaryTile(
                label: locale.translate('integrations_sms_sum_total'),
                value: summary.total,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryTile(
                label: locale.translate('integrations_sms_sum_delivered'),
                value: summary.delivered,
                valueColor: summary.delivered > 0 ? colors.accentGreen : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _SummaryTile(
                label: locale.translate('integrations_sms_sum_failed'),
                value: summary.failed,
                valueColor: summary.failed > 0 ? colors.accentRed : null,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _SummaryTile(
                label: locale.translate('integrations_sms_sum_pending'),
                value: summary.pending,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final int value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceNested,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textStyles.captionSans.copyWith(
              color: colors.textSecondary,
              fontSize: 11.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '$value',
            style: textStyles.bodySans.copyWith(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: valueColor ?? colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _SmsLogRowTile extends StatelessWidget {
  const _SmsLogRowTile({
    required this.row,
    required this.kindLabel,
    required this.statusLabel,
  });

  final SmsLogEntry row;
  final String kindLabel;
  final String statusLabel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.watch<LanguageCubit>();

    final statusColor = row.failed
        ? colors.accentRed
        : row.isDelivered
        ? colors.accentGreen
        : colors.textSecondary;

    final showStatusAt =
        row.statusAt != null &&
        row.statusAtRaw != row.atRaw &&
        !row.failed &&
        row.isDelivered;
    final showStale = row.isStale();

    final metaParts = <String>[
      if (row.operatorName != null)
        '${locale.translate('integrations_sms_col_operator')}: ${row.operatorName}',
      if (row.parts != null)
        '${locale.translate('integrations_sms_col_parts')}: ${row.parts}',
      if (showStatusAt)
        formatLocalizedDateTime(
          context,
          row.statusAt!,
          style: LocalizedDateTimeStyle.dayMonthTime,
        ),
    ];

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: row.failed
            ? colors.accentRed.withValues(alpha: 0.05)
            : colors.surfaceNested,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: row.failed
              ? colors.accentRed.withValues(alpha: 0.25)
              : colors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  formatSmsPhone(row.phone),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                    color: colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                row.at != null
                    ? formatLocalizedDateTime(
                        context,
                        row.at!,
                        style: LocalizedDateTimeStyle.dayMonthTime,
                      )
                    : '—',
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                  fontSize: 11.5,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  kindLabel,
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusLabel,
                  style: textStyles.captionSans.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w600,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              metaParts.join(' · '),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
          if (row.error != null) ...[
            const SizedBox(height: 4),
            Text(
              row.error!,
              style: textStyles.captionSans.copyWith(
                color: colors.accentRed,
                fontSize: 11.5,
              ),
            ),
          ],
          if (showStale) ...[
            const SizedBox(height: 4),
            Text(
              locale.translate('integrations_sms_log_no_status'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontSize: 11.5,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
