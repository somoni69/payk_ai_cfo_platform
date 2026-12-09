part of 'dashboard_screen.dart';

Widget _metricTileRow(Widget left, Widget right) {
  return LedgerPairRow(left: left, right: right, gap: 12);
}

final _overviewYearSuffixRegex = RegExp(r'\s*г\.?\s*$');
final _overviewMonthFormatCache = <String, DateFormat>{};

String _overviewMonthLabel(BuildContext context, String period) {
  final parts = period.split('-');
  if (parts.length < 2) return period;
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null || month < 1 || month > 12) return period;
  final locale = Localizations.maybeLocaleOf(context) ?? const Locale('ru');
  final localeKey = resolveDateTimeFormatLocale(locale);
  final formatter = _overviewMonthFormatCache.putIfAbsent(
    localeKey,
    () => DateFormat.yMMMM(localeKey),
  );
  final raw = formatter.format(DateTime(year, month, 1));
  return raw.replaceAll(_overviewYearSuffixRegex, '').trim();
}

Widget _buildLazyDashboardSection<T>({
  required DashboardSection section,
  required T? Function(DashboardLoaded state) select,
  required Widget Function(BuildContext context, T data, String currency)
  contentBuilder,
  Widget shimmer = const DashboardSectionShimmer(),
}) {
  (T?, String, bool, String?) slice(DashboardState state) {
    if (state is! DashboardLoaded) return (null, 'TJS', false, null);
    return (
      select(state),
      state.currency,
      state.loadingSections.contains(section),
      state.sectionErrors[section],
    );
  }

  return BlocBuilder<DashboardBloc, DashboardState>(
    buildWhen: (previous, current) => slice(previous) != slice(current),
    builder: (context, state) {
      if (state is! DashboardLoaded) return const SizedBox.shrink();
      final data = select(state);
      if (data != null) {
        return contentBuilder(context, data, state.currency);
      }

      final error = state.sectionErrors[section];
      if (error == null) {
        return shimmer;
      }

      final language = context.read<LanguageCubit>();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                language.translateMessage(error),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: () {
                  context.read<DashboardBloc>().add(
                    LoadDashboardSection(section, forceRefresh: true),
                  );
                },
                child: Text(language.translate('dashboard_retry')),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _buildCurrencySelector(BuildContext context, String currentCurrency) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final currencies = ['TJS', 'USD', 'RUB', 'EUR'];

  return PopupMenuButton<String>(
    onSelected: (String c) {
      if (c == currentCurrency) return;
      HapticFeedback.selectionClick();
      context.read<DashboardBloc>().add(ChangeCurrency(c));
    },
    offset: const Offset(0, 44),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: colors.border, width: 1),
    ),
    color: colors.surface,
    surfaceTintColor: colors.surface,
    elevation: 0,
    itemBuilder: (BuildContext context) {
      return currencies.map((String c) {
        final isCurrent = c == currentCurrency;

        return PopupMenuItem<String>(
          value: c,
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                c,
                style: textStyles.bodySans.copyWith(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: isCurrent ? colors.brand : colors.textPrimary,
                ),
              ),
              if (isCurrent) ...[
                const SizedBox(width: 12),
                Icon(TablerIcons.check, size: 16, color: colors.brand),
              ],
            ],
          ),
        );
      }).toList();
    },
    child: LedgerCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.35),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              );
            },
            child: Text(
              currentCurrency,
              key: ValueKey(currentCurrency),
              style: textStyles.bodyMono.copyWith(
                fontWeight: FontWeight.w500,
                fontSize: 13,
                color: colors.brand,
              ),
            ),
          ),
          const SizedBox(width: 4),
          Icon(TablerIcons.chevron_down, size: 16, color: colors.brand),
        ],
      ),
    ),
  );
}

String _capitalizeFirst(String text) {
  if (text.isEmpty) return text;
  return '${text[0].toUpperCase()}${text.substring(1)}';
}

bool _canAccessCapability(BuildContext context, AppCapability capability) {
  UserRole fallbackRole = UserRole.viewer;
  try {
    final auth = context.read<AuthBloc>().state;
    if (auth is AuthAuthenticated) {
      if (auth.role == UserRole.owner && auth.storeId == null) return false;
      fallbackRole = auth.role;
    }
  } catch (_) {
    // Allow fallback when AuthBloc is omitted in isolated widget tests.
  }
  try {
    return context.read<PermissionsCubit>().can(
      capability,
      action: PermAction.view,
      fallbackRole: fallbackRole,
    );
  } catch (_) {
    return fallbackRole.can(capability);
  }
}

Widget _buildOverviewHome(
  BuildContext context,
  DashboardLoaded loaded,
  String currency, {
  required ValueChanged<_DashboardHomeTab> onSelectTab,
}) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();
  final m = loaded.metrics;

  String money(double value) => '${_formatAmount(context, value)} $currency';

  String deltaLabel(double? value) {
    final v = value ?? 0;
    final sign = v > 0 ? '+' : '';
    return '$sign${formatLocalizedNumber(context, v)}%';
  }

  Color deltaColor(double? value, {bool inverse = false}) {
    final v = value ?? 0;
    final up = v >= 0;
    if (inverse) return up ? colors.accentRed : colors.accentGreen;
    return up ? colors.accentGreen : colors.accentRed;
  }

  final profitOk = m.netProfit >= 0;
  final caption = profitOk
      ? language.translate(
          'dashboard_hero_profit_ok',
          params: {'amount': money(m.netProfit)},
        )
      : language.translate(
          'dashboard_hero_profit_loss',
          params: {'amount': money(m.netProfit.abs())},
        );

  final periodLabel = m.period.isNotEmpty
      ? _capitalizeFirst(_overviewMonthLabel(context, m.period))
      : '';
  final marginPct = m.revenue > 0 ? (m.netProfit / m.revenue) * 100 : null;

  return RefreshIndicator(
    onRefresh: () => _refreshDashboard(context),
    child: SingleChildScrollView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16 + kLiquidNavClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (periodLabel.isNotEmpty) ...[
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        TablerIcons.calendar_stats,
                        size: 14,
                        color: colors.brand,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        periodLabel,
                        style: textStyles.captionSans.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: language.translate('dashboard_period_info_tooltip'),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    TablerIcons.info_circle,
                    size: 18,
                    color: colors.textSecondary,
                  ),
                  onPressed: () {
                    final messenger = ScaffoldMessenger.of(context);
                    messenger
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          behavior: SnackBarBehavior.floating,
                          content: Text(
                            language.translate(
                              'dashboard_overview_period_note',
                              params: {
                                'month': _overviewMonthLabel(context, m.period),
                              },
                            ),
                          ),
                        ),
                      );
                  },
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          LedgerHero(
            onTap: () => _showMetricBreakdown(context, 'balance'),
            label: language.translate('dashboard_metric_cash_balance'),
            value: money(m.cashBalance),
            caption: caption,
            captionColor: profitOk ? colors.accentGreen : colors.accentRed,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LedgerIconBadge(
                  icon: TablerIcons.wallet,
                  color: colors.brand,
                  size: 40,
                  iconSize: 22,
                ),
                Icon(
                  TablerIcons.chevron_right,
                  size: 16,
                  color: colors.textTooltip,
                ),
              ],
            ),
            footer: Column(
              children: [
                Divider(height: 1, thickness: 1, color: colors.border),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () =>
                            _showMetricBreakdown(context, 'operations'),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                language.translate(
                                  'dashboard_metric_operations',
                                ),
                                style: textStyles.smallSans.copyWith(
                                  color: colors.textSecondary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${m.operationsCount}',
                                style: textStyles.bodyMono.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Container(
                      width: 1,
                      height: 28,
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      color: colors.border,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            marginPct != null
                                ? language.translate('dashboard_metric_margin')
                                : m.cashForecast != null
                                ? language.translate(
                                    'dashboard_metric_cash_forecast',
                                  )
                                : language.translate(
                                    'dashboard_metric_avg_check',
                                  ),
                            style: textStyles.smallSans.copyWith(
                              color: colors.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              marginPct != null
                                  ? '${formatLocalizedNumber(context, marginPct, maximumFractionDigits: 1)}%'
                                  : m.cashForecast != null
                                  ? money(m.cashForecast!)
                                  : money(m.avgCheck),
                              style: textStyles.bodyMono.copyWith(
                                fontWeight: FontWeight.w600,
                                color: marginPct != null
                                    ? (marginPct >= 0
                                          ? colors.accentGreen
                                          : colors.accentRed)
                                    : colors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          _metricTileRow(
            LedgerMetricTile(
              icon: TablerIcons.cash,
              iconColor: colors.brand,
              label: language.translate('dashboard_metric_revenue_june'),
              value: money(m.revenue),
              delta: deltaLabel(m.revenueDelta),
              deltaColor: deltaColor(m.revenueDelta),
              onTap: () => _showMetricBreakdown(context, 'revenue'),
            ),
            LedgerMetricTile(
              icon: TablerIcons.trending_down,
              iconColor: colors.accentRed,
              label: language.translate('dashboard_metric_expenses_june'),
              value: money(m.expenses),
              delta: deltaLabel(m.expensesDelta),
              deltaColor: deltaColor(m.expensesDelta, inverse: true),
              onTap: () => _showMetricBreakdown(context, 'expenses'),
            ),
          ),
          const SizedBox(height: 12),
          _metricTileRow(
            LedgerMetricTile(
              icon: TablerIcons.trending_up,
              iconColor: profitOk ? colors.accentGreen : colors.accentRed,
              label: language.translate('dashboard_metric_net_profit'),
              value: money(m.netProfit),
              delta: deltaLabel(m.netProfitDelta),
              deltaColor: deltaColor(m.netProfitDelta),
              onTap: () => _showMetricBreakdown(context, 'profit'),
            ),
            LedgerMetricTile(
              icon: TablerIcons.receipt_2,
              iconColor: colors.accentGreen,
              label: language.translate('dashboard_metric_avg_check'),
              value: money(m.avgCheck),
              delta: language.translate(
                'dashboard_ops_short',
                params: {'count': '${m.operationsCount}'},
              ),
              deltaColor: colors.textSecondary,
              onTap: () => _showMetricBreakdown(context, 'avg_check'),
            ),
          ),
          const SizedBox(height: 16),
          _buildQuickActionsStrip(context, onSelectTab: onSelectTab),
          const SizedBox(height: 20),
          _buildChart(context, loaded.history, currency),
          const SizedBox(height: 20),
          const SalesProfitCard(hideOnError: true, wrapCard: false),
          const LoyaltyFinanceCard(),
          const SizedBox(height: 20),
          const LedgerAdvicePanel(module: 'finance'),
        ],
      ),
    ),
  );
}

Widget _buildQuickActionsStrip(
  BuildContext context, {
  required ValueChanged<_DashboardHomeTab> onSelectTab,
}) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();

  final actions = <(IconData, String, VoidCallback)>[
    if (_canAccessCapability(context, AppCapability.cash))
      (
        TablerIcons.wallet,
        language.translate('nav_cash'),
        () => GoRouter.maybeOf(context)?.go('/cash'),
      ),
    (
      TablerIcons.report_money,
      language.translate('dashboard_tab_pnl'),
      () => _openDashboardReport(context, DashboardSection.pnl),
    ),
    (
      TablerIcons.chart_bar,
      language.translate('dashboard_tab_plan_fact'),
      () => _openDashboardReport(context, DashboardSection.planFact),
    ),
    if (_canAccessCapability(context, AppCapability.finOps))
      (
        TablerIcons.businessplan,
        language.translate('more_fin_ops'),
        () => GoRouter.maybeOf(context)?.push('/fin-ops'),
      ),
    if (_canAccessCapability(context, AppCapability.loyalty))
      (
        TablerIcons.gift,
        language.translate('loyalty_title'),
        () => GoRouter.maybeOf(context)?.push('/loyalty'),
      ),
    (
      TablerIcons.building_bank,
      language.translate('dashboard_tab_accounts_rates'),
      () => _openDashboardReport(context, DashboardSection.accountsRates),
    ),
    (
      TablerIcons.currency_dollar,
      language.translate('dashboard_tab_rates'),
      () => onSelectTab(_DashboardHomeTab.rates),
    ),
  ];

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        language.translate('dashboard_quick_actions'),
        style: textStyles.captionSans.copyWith(
          color: colors.textSecondary,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 8),
      SizedBox(
        height: 40,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final action = actions[index];
            return Material(
              color: colors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.border),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  HapticFeedback.selectionClick();
                  action.$3();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(action.$1, size: 16, color: colors.brand),
                      const SizedBox(width: 7),
                      Text(
                        action.$2,
                        style: textStyles.captionSans.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}

Widget _buildReportsTab(BuildContext context) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();

  final reports = <(DashboardSection, IconData, String, String)>[
    (
      DashboardSection.pnl,
      TablerIcons.report_money,
      language.translate('dashboard_tab_pnl'),
      language.translate('dashboard_report_hint_pnl'),
    ),
    (
      DashboardSection.planFact,
      TablerIcons.chart_bar,
      language.translate('dashboard_tab_plan_fact'),
      language.translate('dashboard_report_hint_plan_fact'),
    ),
    (
      DashboardSection.breakEven,
      TablerIcons.target,
      language.translate('dashboard_tab_break_even'),
      language.translate('dashboard_report_hint_break_even'),
    ),
    (
      DashboardSection.abc,
      TablerIcons.chart_dots,
      language.translate('dashboard_tab_abc'),
      language.translate('dashboard_report_hint_abc'),
    ),
    (
      DashboardSection.accountsRates,
      TablerIcons.building_bank,
      language.translate('dashboard_tab_accounts_rates'),
      language.translate('dashboard_report_hint_accounts'),
    ),
    (
      DashboardSection.clients,
      TablerIcons.users,
      language.translate('dashboard_tab_clients'),
      language.translate('dashboard_report_hint_clients'),
    ),
    (
      DashboardSection.aiInsights,
      TablerIcons.bulb,
      language.translate('dashboard_tab_ai_insights'),
      language.translate('dashboard_report_hint_ai'),
    ),
    (
      DashboardSection.onec,
      TablerIcons.arrows_exchange,
      language.translate('dashboard_tab_onec'),
      language.translate('dashboard_report_hint_onec'),
    ),
  ];

  final canFinOps = _canAccessCapability(context, AppCapability.finOps);
  final canReports = _canAccessCapability(context, AppCapability.reports);

  return RefreshIndicator(
    onRefresh: () => _refreshDashboard(context),
    child: SingleChildScrollView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16 + kLiquidNavClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: colors.brand.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(
                  TablerIcons.file_analytics,
                  size: 18,
                  color: colors.brand,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      language.translate('dashboard_reports_title'),
                      style: textStyles.h2Sans.copyWith(
                        fontSize: context.fontSize(16),
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      language.translate('dashboard_reports_subtitle'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                        fontSize: context.fontSize(11),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < reports.length; i += 2)
            Padding(
              padding: EdgeInsets.only(bottom: i + 2 < reports.length ? 10 : 0),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: LedgerReportTile(
                        icon: reports[i].$2,
                        title: reports[i].$3,
                        subtitle: reports[i].$4,
                        onTap: () =>
                            _openDashboardReport(context, reports[i].$1),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: i + 1 < reports.length
                          ? LedgerReportTile(
                              icon: reports[i + 1].$2,
                              title: reports[i + 1].$3,
                              subtitle: reports[i + 1].$4,
                              onTap: () => _openDashboardReport(
                                context,
                                reports[i + 1].$1,
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          if (canFinOps || canReports) ...[
            const SizedBox(height: 16),
            if (canFinOps && canReports)
              _metricTileRow(
                LedgerReportTile(
                  icon: TablerIcons.businessplan,
                  title: language.translate('more_fin_ops'),
                  onTap: () => GoRouter.maybeOf(context)?.push('/fin-ops'),
                ),
                LedgerReportTile(
                  icon: TablerIcons.report_analytics,
                  title: language.translate('more_reports'),
                  onTap: () => GoRouter.maybeOf(context)?.push('/reports'),
                ),
              )
            else if (canFinOps)
              LedgerReportTile(
                icon: TablerIcons.businessplan,
                title: language.translate('more_fin_ops'),
                onTap: () => GoRouter.maybeOf(context)?.push('/fin-ops'),
              )
            else
              LedgerReportTile(
                icon: TablerIcons.report_analytics,
                title: language.translate('more_reports'),
                onTap: () => GoRouter.maybeOf(context)?.push('/reports'),
              ),
          ],
        ],
      ),
    ),
  );
}

Widget _buildRatesTab(BuildContext context) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();

  return RefreshIndicator(
    onRefresh: () => _refreshDashboard(context),
    child: SingleChildScrollView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16 + kLiquidNavClearance),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const CurrencyBoardCard(),
          const SizedBox(height: 16),
          LedgerCard(
            onTap: () =>
                _openDashboardReport(context, DashboardSection.accountsRates),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: colors.brand.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    TablerIcons.arrows_exchange,
                    size: 18,
                    color: colors.brand,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.translate('dashboard_rates_open_accounts'),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        language.translate('dashboard_rates_open_accounts_sub'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  TablerIcons.chevron_right,
                  size: 18,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

void _showMetricBreakdown(BuildContext context, String metric) {
  final language = context.read<LanguageCubit>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final repo = context.read<FinanceRepository>();
  final dashState = context.read<DashboardBloc>().state;
  final currency = dashState is DashboardLoaded ? dashState.currency : 'TJS';
  var factor = 1.0;
  if (dashState is DashboardLoaded &&
      currency != 'TJS' &&
      dashState.rates != null) {
    for (final row in dashState.rates!.rates) {
      if (row.code == currency && row.rate > 0) {
        factor = 1.0 / row.rate;
        break;
      }
    }
  }
  // Start the request once before opening the sheet so rebuilds never refetch.
  final breakdownFuture = repo.getBreakdown(metric);

  LedgerBottomSheet.show(
    context: context,
    title: language.translate('dashboard_breakdown_title'),
    builder: (ctx, setSheetState) {
      return FutureBuilder<MetricBreakdown>(
        future: breakdownFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          if (snapshot.hasError || snapshot.data == null) {
            return Text(
              language.translate('dashboard_load_error'),
              style: textStyles.bodySans.copyWith(color: colors.accentRed),
            );
          }
          final data = snapshot.data!;
          if (data.rows.isEmpty) {
            return Text(
              language.translate('dashboard_breakdown_empty'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            );
          }
          return Column(
            children: [
              for (final row in data.rows)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          language.translateMessage(row.label),
                          style: textStyles.bodySans,
                        ),
                      ),
                      Text(
                        '${_formatAmount(context, row.value * factor)} $currency',
                        style: textStyles.bodyMono.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      );
    },
  );
}

Widget _buildFinancePeriodStrip(BuildContext context) {
  final language = context.read<LanguageCubit>();
  final loaded = context.read<DashboardBloc>().state;
  DateTime? from;
  DateTime? to;
  if (loaded is DashboardLoaded) {
    from = loaded.reportDateFrom;
    to = loaded.reportDateTo;
  }
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final monthStart = DateTime(now.year, now.month, 1);
  final yearStart = DateTime(now.year, 1, 1);

  String keyOf(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 'all';
    if (a == today && b == today) return 'today';
    if (a == monthStart && b == today) return 'month';
    if (a == yearStart && b == today) return 'year';
    return 'custom';
  }

  final current = keyOf(from, to);
  final items = [
    ('month', language.translate('network_period_month'), monthStart, today),
    ('today', language.translate('network_period_today'), today, today),
    ('year', language.translate('dashboard_period_year'), yearStart, today),
    ('all', language.translate('network_period_all'), null, null),
  ];

  return LedgerSegmentedControl<String>(
    height: 36,
    selectedValue: current == 'custom' ? 'month' : current,
    onValueChanged: (key) {
      final item = items.firstWhere((e) => e.$1 == key);
      context.read<DashboardBloc>().add(
        SetFinanceReportPeriod(dateFrom: item.$3, dateTo: item.$4),
      );
    },
    segments: [
      for (final item in items)
        LedgerSegmentItem(value: item.$1, label: item.$2),
    ],
  );
}

Widget _buildPlanMonthStrip(BuildContext context, String currentPeriod) {
  final now = DateTime.now();
  final months = List.generate(6, (i) {
    final d = DateTime(now.year, now.month - i, 1);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }).reversed.toList();
  final selected = months.contains(currentPeriod) ? currentPeriod : months.last;
  return SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final month in months) ...[
          ChoiceChip(
            label: Text(month),
            selected: selected == month,
            onSelected: (_) {
              context.read<DashboardBloc>().add(SetPlanFactPeriod(month));
            },
          ),
          const SizedBox(width: 8),
        ],
      ],
    ),
  );
}

Widget _buildReportRow(
  String label,
  String value,
  TextStyle textStyle, {
  Color? valueColor,
}) {
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 8.0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: textStyle),
        Text(
          value,
          style: textStyle.copyWith(
            fontWeight: FontWeight.w500,
            color: valueColor,
          ),
        ),
      ],
    ),
  );
}

Widget _buildChart(
  BuildContext context,
  List<CashFlowPoint> points,
  String currency,
) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final languageCubit = context.read<LanguageCubit>();

  String periodText = '';
  if (points.isNotEmpty) {
    final startStr = formatLocalizedDateTime(
      context,
      points.first.date,
      style: LocalizedDateTimeStyle.date,
    );
    final endStr = formatLocalizedDateTime(
      context,
      points.last.date,
      style: LocalizedDateTimeStyle.date,
    );
    periodText = '$startStr — $endStr';
  }

  var peakIncome = 0.0;
  var peakExpense = 0.0;
  var totalIncome = 0.0;
  var totalExpense = 0.0;
  for (final point in points) {
    totalIncome += point.income;
    totalExpense += point.expense;
    if (point.income > peakIncome) peakIncome = point.income;
    if (point.expense > peakExpense) peakExpense = point.expense;
  }
  final chartSemanticsLabel =
      '${languageCubit.translate('dashboard_income')}: '
      '${formatLocalizedNumber(context, peakIncome)} $currency; '
      '${languageCubit.translate('dashboard_expense')}: '
      '${formatLocalizedNumber(context, peakExpense)} $currency';

  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: colors.brand.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              TablerIcons.chart_area_line,
              size: 18,
              color: colors.brand,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  languageCubit.translate('dashboard_cash_flow'),
                  style: textStyles.h2Sans.copyWith(
                    fontSize: context.fontSize(16),
                  ),
                ),
                if (periodText.isNotEmpty) ...[
                  const SizedBox(height: 1),
                  Text(
                    languageCubit.translate(
                      'dashboard_cash_flow_subtitle',
                      params: {'period': periodText, 'currency': currency},
                    ),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: context.fontSize(11),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      LedgerCard(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
        child: Column(
          children: [
            SizedBox(
              height: 180,
              child: Semantics(
                image: true,
                label: chartSemanticsLabel,
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: Size.infinite,
                    painter: CashFlowChartPainter(
                      points: points,
                      greenColor: colors.accentGreen,
                      redColor: colors.accentRed,
                      gridColor: colors.border,
                      surfaceColor: colors.surface,
                      textStyle: textStyles.smallMono.copyWith(
                        color: colors.textTooltip,
                        fontSize: 10,
                      ),
                      thousandSuffix: languageCubit.translate(
                        'dashboard_thousands_short',
                      ),
                      locale: Localizations.localeOf(context),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: colors.border),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.accentGreen,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            languageCubit.translate('dashboard_income'),
                            style: textStyles.smallSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '+${_formatAmount(context, totalIncome)} $currency',
                          style: textStyles.bodyMono.copyWith(
                            fontSize: context.fontSize(13),
                            fontWeight: FontWeight.w600,
                            color: colors.accentGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 1,
                  height: 28,
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  color: colors.border,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.accentRed,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            languageCubit.translate('dashboard_expense'),
                            style: textStyles.smallSans.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '−${_formatAmount(context, totalExpense)} $currency',
                          style: textStyles.bodyMono.copyWith(
                            fontSize: context.fontSize(13),
                            fontWeight: FontWeight.w600,
                            color: colors.accentRed,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  );
}
