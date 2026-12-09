import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/lifecycle/foreground_ticker.dart';
import '../../../core/platform/temp_file_cleanup.dart';
import '../../../presentation/widgets/image_cache_extent.dart';
import '../../../core/observability/app_error_reporter.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/user_facing_error.dart';
import '../../../core/models/ui_feedback.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/ledger_layout.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../features/auth/bloc/auth_bloc.dart';
import '../../../features/auth/bloc/auth_state.dart';
import '../../../features/auth/domain/app_access.dart';
import '../../../features/cash/bloc/cash_bloc.dart';
import '../../../features/cash/bloc/cash_event.dart';
import '../../../features/cash/bloc/cash_state.dart';
import '../../../features/cash/domain/transaction_model.dart';
import '../../../features/cash/domain/cash_repository.dart';
import 'bank_logo.dart';
import '../../../features/fin_ops/domain/fin_ops_models.dart';
import '../../../features/fin_ops/domain/fin_ops_repository.dart';
import '../../../features/permissions/cubit/permissions_cubit.dart';
import '../../../features/permissions/domain/my_permissions.dart';
import '../../assistant/presentation/ledger_ai_assistant.dart';
import '../../../presentation/widgets/ledger_barcode_scanner.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../../presentation/widgets/ledger_card.dart';
import '../../../presentation/widgets/ledger_fab.dart';
import '../../../presentation/widgets/ledger_segmented_control.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';
import '../../../presentation/widgets/ledger_spotlight.dart';
import '../../../presentation/widgets/expansible_widget.dart';
import '../domain/pos_documents.dart';
import '../domain/pos_pricing.dart';
import '../../loyalty/domain/loyalty_models.dart';
import '../../loyalty/domain/loyalty_repository.dart';
import '../../loyalty/domain/loyalty_sizes.dart';
import '../../loyalty/presentation/loyalty_format.dart';
import '../../loyalty/presentation/loyalty_size_offers.dart';
import 'cash_transaction_tile.dart';
import 'sales_profit_card.dart';

part 'cash_tabs.dart';
part 'cash_sheets.dart';
part 'cash_pos.dart';
part 'cash_documents.dart';

enum CashSection {
  operations,
  shifts,
  summary,
  pos,
  receipts,
  writeoffs,
  onec,
  edits,
}

/// Банк, который подставить сразу после выбора Alif / Dushanbe City.
String? _defaultBankIdFor(PaymentMethod method, List<BankAccount> banks) {
  final pattern = switch (method) {
    PaymentMethod.alif => RegExp(r'alif|алиф', caseSensitive: false),
    PaymentMethod.dushanbeCity => RegExp(
      r'(^|\b)dc(\b|$)|dushanbe|душанбе',
      caseSensitive: false,
    ),
    _ => null,
  };
  if (pattern == null) return null;
  for (final bank in banks) {
    if (pattern.hasMatch(bank.bankName)) return bank.id;
  }
  return null;
}

String _cashSectionTitle(LanguageCubit language, CashSection section) {
  return language.translate(switch (section) {
    CashSection.operations => 'cash_tab_operations',
    CashSection.shifts => 'cash_tab_shifts',
    CashSection.summary => 'cash_tab_summary',
    CashSection.pos => 'cash_tab_pos',
    CashSection.receipts => 'cash_tab_receipts',
    CashSection.writeoffs => 'cash_tab_writeoffs',
    CashSection.onec => 'cash_tab_onec_kkm',
    CashSection.edits => 'cash_tab_edits',
  });
}

bool _seesPosEdits(BuildContext context) {
  final auth = context.read<AuthBloc>().state;
  if (auth is! AuthAuthenticated) return false;
  return auth.role == UserRole.owner || auth.role == UserRole.director;
}

void _openCashSection(BuildContext context, CashSection section) {
  final bloc = context.read<CashBloc>();
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: CashSectionScreen(section: section),
      ),
    ),
  );
}

mixin _CashViewMixin<T extends StatefulWidget> on State<T> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedType = 'all';
  String _selectedPaymentMethod = 'all';
  String _selectedRegister = 'all';
  String _selectedCashier = 'all';
  List<CashierLookup> _cashiers = const [];
  DateTime? _dateFrom;
  DateTime? _dateTo;
  bool _exporting = false;

  SearchFilterChanged _filterEvent({String? query}) {
    return SearchFilterChanged(
      query: query ?? _searchController.text,
      filterType: _selectedType,
      paymentMethod: _selectedPaymentMethod,
      registerId: _selectedRegister,
      cashierId: _selectedCashier,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshCash(BuildContext context) async {
    final bloc = context.read<CashBloc>();
    bloc.add(const LoadCashData());
    try {
      await bloc.stream
          .firstWhere((state) => state is! CashLoading)
          .timeout(const Duration(seconds: 15));
    } catch (_) {}
  }

  void _rebuild([VoidCallback? fn]) {
    if (mounted) setState(fn ?? () {});
  }

  void _adoptLoadedFilters() {
    final state = context.read<CashBloc>().state;
    if (state is! CashLoaded) return;
    _selectedType = state.filterType;
    _selectedPaymentMethod = state.paymentMethod;
    _selectedRegister = state.registerId;
    _selectedCashier = state.cashierId;
    _dateFrom = state.dateFrom;
    _dateTo = state.dateTo;
    if (_searchController.text != state.query) {
      _searchController.text = state.query;
    }
    _rebuild();
  }

  void _clearFilters(BuildContext context) {
    _selectedType = 'all';
    _selectedPaymentMethod = 'all';
    _selectedRegister = 'all';
    _selectedCashier = 'all';
    _dateFrom = null;
    _dateTo = null;
    _searchController.clear();
    _rebuild();
    context.read<CashBloc>().add(_filterEvent(query: ''));
  }

  CashOperationFilters _exportFilters() {
    final registerId = int.tryParse(_selectedRegister);
    final cashierId = int.tryParse(_selectedCashier);
    return CashOperationFilters(
      registerId: _selectedRegister == 'all' ? null : registerId,
      type: _selectedType == 'all' ? null : _selectedType,
      paymentMethod: PaymentMethod.apiFilterValue(_selectedPaymentMethod),
      cashierId: _selectedCashier == 'all' ? null : cashierId,
      dateFrom: _dateFrom,
      dateTo: _dateTo,
      query: _searchController.text,
    );
  }

  Future<void> _exportCash(String format) async {
    if (_exporting) return;
    final language = context.read<LanguageCubit>();
    final repo = context.read<CashRepository>();
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _exporting = true);
    try {
      final bytes = await repo.exportOperations(
        format: format,
        filters: _exportFilters(),
      );
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/cash_operations.$format');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(files: [XFile(file.path)]));
      scheduleTempFileDeletion(file);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            language.translate(
              format == 'pdf' ? 'cash_export_pdf_ok' : 'cash_export_excel_ok',
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(language.translateMessage(e.toString()))),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _importCash() async {
    final language = context.read<LanguageCubit>();
    final repo = context.read<CashRepository>();
    final messenger = ScaffoldMessenger.of(context);
    final cashBloc = context.read<CashBloc>();
    final registers = cashBloc.state is CashLoaded
        ? (cashBloc.state as CashLoaded).registers
        : const <CashRegister>[];
    final registerId =
        int.tryParse(
          _selectedRegister == 'all'
              ? (registers.isNotEmpty ? registers.first.id : '')
              : _selectedRegister,
        ) ??
        0;
    if (registerId <= 0) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(language.translate('cash_import_need_register')),
        ),
      );
      return;
    }

    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls', 'csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(language.translate('cash_import_empty_file'))),
      );
      return;
    }

    try {
      final imported = await repo.importOperations(
        registerId: registerId,
        filename: file.name,
        bytes: bytes,
      );
      if (!mounted) return;
      cashBloc.add(LoadCashData());
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            language.translate('cash_import_ok', params: {'count': imported}),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(language.translateMessage(e.toString()))),
      );
    }
  }

  void _showReportDownloadBottomSheet(BuildContext context) {
    final language = context.read<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;

    LedgerBottomSheet.show(
      context: context,
      title: language.translate('cash_download_report'),
      builder: (context, setSheetState) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                language.translate('cash_export_choose_format'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _exporting
                          ? null
                          : () {
                              Navigator.pop(context);
                              _exportCash('xlsx');
                            },
                      icon: Icon(
                        TablerIcons.file_spreadsheet,
                        color: colors.accentGreen,
                        size: 18,
                      ),
                      label: Text(language.translate('cash_export_excel')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _exporting
                          ? null
                          : () {
                              Navigator.pop(context);
                              _exportCash('pdf');
                            },
                      icon: Icon(
                        TablerIcons.file_text,
                        color: colors.accentRed,
                        size: 18,
                      ),
                      label: Text(language.translate('cash_export_pdf')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _importCash();
                      },
                      icon: Icon(
                        TablerIcons.upload,
                        color: colors.brand,
                        size: 18,
                      ),
                      label: Text(language.translate('cash_import')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Точка входа в кассовый модуль с внедрением CashBloc.
class CashScreen extends StatelessWidget {
  const CashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    context.watch<LanguageCubit>();
    try {
      context.read<CashBloc>();
      return const CashView();
    } catch (_) {
      return BlocProvider<CashBloc>(
        create: (context) =>
            CashBloc(context.read<CashRepository>())..add(const LoadCashData()),
        child: const CashView(),
      );
    }
  }
}

enum _CashHomeTab { overview, operations, receipts, writeoffs }

class CashView extends StatefulWidget {
  const CashView({super.key});

  @override
  State<CashView> createState() => _CashViewState();
}

class _CashViewState extends State<CashView> with _CashViewMixin {
  var _visibleLoadScheduled = false;
  _CashHomeTab _activeTab = _CashHomeTab.overview;
  final Set<_CashHomeTab> _visitedTabs = {_CashHomeTab.overview};

  void _selectTab(_CashHomeTab tab) {
    if (_activeTab == tab) return;
    HapticFeedback.selectionClick();
    setState(() {
      _activeTab = tab;
      _visitedTabs.add(tab);
    });
  }

  String? _currentStoreName(BuildContext context) {
    try {
      return context.select<AuthBloc, String?>((bloc) {
        final auth = bloc.state;
        if (auth is AuthAuthenticated) {
          final name = auth.storeName?.trim();
          return (name != null && name.isNotEmpty) ? name : null;
        }
        return null;
      });
    } catch (_) {
      return null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Offstage shell branches have TickerMode disabled. Skip the fetch until
    // this tab is the one on screen.
    if (_visibleLoadScheduled || !TickerMode.valuesOf(context).enabled) return;
    _visibleLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<CashBloc>();
      if (bloc.state is CashLoaded) {
        _adoptLoadedFilters();
        return;
      }
      bloc.add(const LoadCashData());
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final storeName = _currentStoreName(context);

    final authState = context.watch<AuthBloc>().state;
    final isViewer =
        authState is! AuthAuthenticated ||
        !authState.role.canManage(AppCapability.cash);

    return BlocConsumer<CashBloc, CashState>(
      listenWhen: (previous, current) =>
          current is CashLoaded &&
          current.feedback != null &&
          (previous is! CashLoaded || previous.feedback != current.feedback),
      buildWhen: (previous, current) {
        if (previous.runtimeType != current.runtimeType) return true;
        if (previous is CashLoaded && current is CashLoaded) {
          return previous.activeShift != current.activeShift ||
              previous.transactions != current.transactions ||
              previous.filteredTransactions != current.filteredTransactions ||
              previous.registers != current.registers ||
              previous.summaries != current.summaries ||
              previous.shifts != current.shifts ||
              previous.dateFrom != current.dateFrom ||
              previous.dateTo != current.dateTo ||
              previous.registerId != current.registerId ||
              previous.filterType != current.filterType ||
              previous.paymentMethod != current.paymentMethod ||
              previous.query != current.query;
        }
        return true;
      },
      listener: (context, state) {
        if (state is CashLoaded && state.feedback != null) {
          final fb = state.feedback!;
          String text;
          bool isError = false;
          if (fb is ShiftClosedFeedback) {
            isError = fb.diff != 0;
            text = language.translate(
              'cash_shift_closed_diff',
              params: {
                'diff': fb.diffFormatted,
                'expected': fb.expectedFormatted,
              },
            );
          } else if (fb is LocalizedFeedback) {
            isError =
                fb.translationKey.startsWith('cash_err_') ||
                fb.translationKey.startsWith('error_');
            text = language.translate(fb.translationKey, params: fb.params);
          } else {
            isError =
                fb.translationKey.startsWith('cash_err_') ||
                fb.translationKey.startsWith('error_');
            text = language.translateMessage(fb.translationKey);
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                text,
                style: textStyles.bodySans.copyWith(color: colors.surface),
              ),
              backgroundColor: isError
                  ? colors.accentRed
                  : (fb.translationKey.startsWith('cash_shift_closed_')
                        ? colors.accentGreen
                        : colors.accentAmber),
            ),
          );
        }
      },
      builder: (context, state) {
        if (state is CashError) {
          return Scaffold(
            backgroundColor: colors.background,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      TablerIcons.alert_triangle,
                      color: colors.accentRed,
                      size: LedgerIconSize.empty,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      language.translateMessage(state.message),
                      style: textStyles.bodySans,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        context.read<CashBloc>().add(LoadCashData());
                      },
                      child: Text(language.translate('common_retry')),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final loadedState = state is CashLoaded ? state : null;

        return Scaffold(
          backgroundColor: colors.background,
          floatingActionButtonLocation: kLedgerShellFabLocation,
          floatingActionButton: const LedgerAiFloatingButton(),
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            automaticallyImplyLeading: false,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  language.translate('nav_cash'),
                  style: textStyles.h1Sans.copyWith(
                    fontSize: context.fontSize(19),
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
                if (storeName != null)
                  Text(
                    storeName,
                    style: textStyles.smallSans.copyWith(
                      color: colors.textSecondary,
                      height: 1.15,
                    ),
                    overflow: TextOverflow.ellipsis,
                    maxLines: 1,
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: language.translate('cash_filters'),
                onPressed: loadedState == null
                    ? null
                    : () => _showFiltersSheet(context, loadedState),
                icon: Badge(
                  isLabelVisible: _hasActiveFilters,
                  smallSize: 8,
                  backgroundColor: colors.brand,
                  child: Icon(
                    TablerIcons.adjustments_horizontal,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                ),
              ),
              IconButton(
                tooltip: language.translate('cash_download_report'),
                onPressed: () => _showReportDownloadBottomSheet(context),
                icon: Icon(
                  TablerIcons.download,
                  size: LedgerIconSize.lg,
                  color: colors.brand,
                ),
              ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: Size.fromHeight(loadedState == null ? 1 : 49),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (loadedState != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                      child: LedgerSegmentedControl<_CashHomeTab>(
                        height: 38,
                        selectedValue: _activeTab,
                        onValueChanged: _selectTab,
                        segments: [
                          LedgerSegmentItem(
                            value: _CashHomeTab.overview,
                            label: language.translate('cash_seg_overview'),
                          ),
                          LedgerSegmentItem(
                            value: _CashHomeTab.operations,
                            label: language.translate('cash_seg_ops'),
                          ),
                          LedgerSegmentItem(
                            value: _CashHomeTab.receipts,
                            label: language.translate('cash_seg_receipts'),
                          ),
                          LedgerSegmentItem(
                            value: _CashHomeTab.writeoffs,
                            label: language.translate('cash_seg_writeoffs'),
                          ),
                        ],
                      ),
                    ),
                  Container(height: 1, color: colors.border),
                ],
              ),
            ),
          ),
          body: loadedState == null
              ? const CashOverviewShimmer()
              : IndexedStack(
                  index: _activeTab.index,
                  children: [
                    _buildCashOverviewHub(
                      context,
                      loadedState,
                      isViewer,
                      authState,
                    ),
                    _buildOperationsTab(
                      context,
                      loadedState,
                      isViewer,
                      showShiftHero: false,
                    ),
                    _visitedTabs.contains(_CashHomeTab.receipts)
                        ? const CashReceiptsView()
                        : const SizedBox.shrink(),
                    _visitedTabs.contains(_CashHomeTab.writeoffs)
                        ? CashWriteoffsView(isViewer: isViewer)
                        : const SizedBox.shrink(),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildCashOverviewHub(
    BuildContext context,
    CashLoaded state,
    bool isViewer,
    AuthState authState,
  ) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final oCcy = localizedDecimalFormat(context);
    final suffix = language.translate('cash_currency_suffix');
    final shift = state.activeShift;
    final isOpen = shift != null && shift.isOpen;
    final totalOps = state.transactions.length;
    final openShiftsCount = state.shifts.where((s) => s.isOpen).length;
    final totalRegisters = state.summaries.isNotEmpty
        ? state.summaries.length
        : state.registers.length;

    double totalIncome = 0;
    double totalExpense = 0;
    double totalNet = 0;
    if (state.summaries.isNotEmpty) {
      for (final s in state.summaries) {
        totalIncome += s.income;
        totalExpense += s.expense;
        totalNet += s.net;
      }
    } else {
      for (final tx in state.transactions) {
        if (tx.isIncome) {
          totalIncome += tx.amount;
        } else {
          totalExpense += tx.amount;
        }
      }
      totalNet = isOpen
          ? shift.startingBalance + totalIncome - totalExpense
          : totalIncome - totalExpense;
    }

    String money(double v) => '${oCcy.format(v)} $suffix';

    final shiftCaption = isOpen
        ? language.translate(
            'cash_shift_hero_open',
            params: {
              'time': formatLocalizedDateTime(
                context,
                shift.openedAt,
                style: LocalizedDateTimeStyle.time,
              ),
            },
          )
        : language.translate('cash_shift_hero_closed');

    final recentTransactions = state.transactions.take(5).toList();

    final quickActions = <(IconData, String, VoidCallback)>[
      (
        TablerIcons.receipt_2,
        language.translate('cash_seg_receipts'),
        () => _selectTab(_CashHomeTab.receipts),
      ),
      (
        TablerIcons.trash,
        language.translate('cash_seg_writeoffs'),
        () => _selectTab(_CashHomeTab.writeoffs),
      ),
      (
        TablerIcons.clock_hour_4,
        language.translate('cash_tab_shifts'),
        () => _openCashSection(context, CashSection.shifts),
      ),
      (
        TablerIcons.building_bank,
        language.translate('cash_tab_summary'),
        () => _openCashSection(context, CashSection.summary),
      ),
      (
        TablerIcons.device_desktop_analytics,
        language.translate('cash_tab_onec_kkm'),
        () => _openCashSection(context, CashSection.onec),
      ),
      if (_seesPosEdits(context))
        (
          TablerIcons.receipt_off,
          language.translate('cash_tab_edits'),
          () => _openCashSection(context, CashSection.edits),
        ),
      (
        TablerIcons.download,
        language.translate('cash_download_report'),
        () => _showReportDownloadBottomSheet(context),
      ),
    ];

    final sections = <(IconData, String, String, VoidCallback)>[
      (
        TablerIcons.clock_hour_4,
        language.translate('cash_tab_shifts'),
        isOpen
            ? language.translate('cash_shift_open')
            : language.translate(
                'cash_open_shifts_count',
                params: {'count': '$openShiftsCount'},
              ),
        () => _openCashSection(context, CashSection.shifts),
      ),
      (
        TablerIcons.building_bank,
        language.translate('cash_tab_summary'),
        language.translate(
          'cash_registers_count',
          params: {'count': '$totalRegisters'},
        ),
        () => _openCashSection(context, CashSection.summary),
      ),
      (
        TablerIcons.device_desktop_analytics,
        language.translate('cash_tab_onec_kkm'),
        language.translate('cash_tab_onec_kkm_hint'),
        () => _openCashSection(context, CashSection.onec),
      ),
      if (_seesPosEdits(context))
        (
          TablerIcons.receipt_off,
          language.translate('cash_tab_edits'),
          language.translate('cash_tab_edits_hint'),
          () => _openCashSection(context, CashSection.edits),
        )
      else
        (
          TablerIcons.download,
          language.translate('cash_download_report'),
          '${language.translate('cash_export_excel')} / ${language.translate('cash_export_pdf')}',
          () => _showReportDownloadBottomSheet(context),
        ),
    ];

    return RefreshIndicator(
      onRefresh: () => _refreshCash(context),
      child: SingleChildScrollView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + kLiquidNavClearance,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 1. Unified Cash Balance Hero (same pattern as Панель)
            LedgerHero(
              onTap: () => _openCashSection(context, CashSection.summary),
              label: language.translate('cash_balance'),
              value: money(totalNet),
              caption: shiftCaption,
              captionColor: isOpen ? colors.accentGreen : colors.textSecondary,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LedgerIconBadge(
                    icon: TablerIcons.cash,
                    color: colors.brand,
                    size: 40,
                    iconSize: LedgerIconSize.nav,
                  ),
                  Icon(
                    TablerIcons.chevron_right,
                    size: LedgerIconSize.sm,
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
                          onTap: () => _selectTab(_CashHomeTab.operations),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  language.translate('cash_tab_operations'),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$totalOps',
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
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () =>
                              _openCashSection(context, CashSection.shifts),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  language.translate('cash_tab_shifts'),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  language.translate(
                                    'cash_open_shifts_count',
                                    params: {'count': '$openShiftsCount'},
                                  ),
                                  style: textStyles.bodyMono.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: openShiftsCount > 0
                                        ? colors.accentGreen
                                        : colors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. Primary Actions Row (POS Sale + New Operation)
            if (!isViewer) ...[
              LedgerPairRow(
                gap: 10,
                left: ElevatedButton.icon(
                  onPressed: () => _openCashSection(context, CashSection.pos),
                  icon: const Icon(TablerIcons.scan, size: LedgerIconSize.md),
                  label: Text(
                    language.translate('cash_sale_action'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                right: OutlinedButton.icon(
                  onPressed: () => _showAddTransactionBottomSheet(
                    context,
                    authState,
                    state.registers,
                  ),
                  icon: Icon(
                    TablerIcons.plus,
                    size: LedgerIconSize.md,
                    color: colors.brand,
                  ),
                  label: Text(
                    language.translate('cash_new_operation_btn'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 4. Symmetric 2x2 KPI Grid (identical rhythm to Панель)
            LedgerPairRow(
              gap: 12,
              left: LedgerMetricTile(
                icon: TablerIcons.arrow_down_left,
                iconColor: colors.accentGreen,
                label: language.translate('cash_income'),
                value: money(totalIncome),
                onTap: () => _selectTab(_CashHomeTab.operations),
              ),
              right: LedgerMetricTile(
                icon: TablerIcons.arrow_up_right,
                iconColor: colors.accentRed,
                label: language.translate('cash_expense'),
                value: money(totalExpense),
                onTap: () => _selectTab(_CashHomeTab.operations),
              ),
            ),
            const SizedBox(height: 16),

            // 5. Quick Access Strip (identical style to Панель)
            Text(
              language.translate('cash_quick_actions'),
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
                itemCount: quickActions.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final action = quickActions[index];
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
                            Icon(
                              action.$1,
                              size: LedgerIconSize.sm,
                              color: colors.brand,
                            ),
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
            const SizedBox(height: 20),

            // 6. Cash Sections Grid (symmetric 2-column LedgerReportTile cards)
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
                    TablerIcons.layout_grid,
                    size: LedgerIconSize.md,
                    color: colors.brand,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.translate('cash_sections_title'),
                        style: textStyles.h2Sans.copyWith(
                          fontSize: context.fontSize(16),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        language.translate('cash_sections_subtitle'),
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
            const SizedBox(height: 12),
            for (var i = 0; i < sections.length; i += 2)
              Padding(
                padding: EdgeInsets.only(
                  bottom: i + 2 < sections.length ? 10 : 0,
                ),
                child: LedgerPairRow(
                  gap: 10,
                  left: LedgerReportTile(
                    icon: sections[i].$1,
                    title: sections[i].$2,
                    subtitle: sections[i].$3,
                    onTap: sections[i].$4,
                  ),
                  right: i + 1 < sections.length
                      ? LedgerReportTile(
                          icon: sections[i + 1].$1,
                          title: sections[i + 1].$2,
                          subtitle: sections[i + 1].$3,
                          onTap: sections[i + 1].$4,
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            const SizedBox(height: 20),

            // 7. Recent Activity Header
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  language.translate('cash_recent_operations'),
                  style: textStyles.bodySans.copyWith(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                    color: colors.textPrimary,
                  ),
                ),
                TextButton(
                  onPressed: () => _selectTab(_CashHomeTab.operations),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    children: [
                      Text(
                        language.translate('common_view_all'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.brand,
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        TablerIcons.arrow_right,
                        size: LedgerIconSize.xs,
                        color: colors.brand,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 8. Recent Activity List
            if (recentTransactions.isEmpty)
              LedgerCard(
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    Icon(
                      TablerIcons.receipt_off,
                      size: LedgerIconSize.empty,
                      color: colors.textTooltip,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      language.translate(
                        _hasActiveFilters
                            ? 'cash_operations_filtered_empty'
                            : 'cash_operations_empty',
                      ),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              ...recentTransactions.map(
                (tx) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: CashTransactionTile(
                    key: ValueKey(tx.id),
                    transaction: tx,
                    onEdit: null,
                    onDelete: null,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CashSectionScreen extends StatefulWidget {
  final CashSection section;
  const CashSectionScreen({super.key, required this.section});

  @override
  State<CashSectionScreen> createState() => _CashSectionScreenState();
}

class _CashSectionScreenState extends State<CashSectionScreen>
    with _CashViewMixin {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _adoptLoadedFilters();
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final authState = context.watch<AuthBloc>().state;
    final isViewer =
        authState is! AuthAuthenticated ||
        !authState.role.canManage(AppCapability.cash);

    return BlocBuilder<CashBloc, CashState>(
      buildWhen: (previous, current) {
        if (previous.runtimeType != current.runtimeType) return true;
        if (previous is CashLoaded && current is CashLoaded) {
          return switch (widget.section) {
            CashSection.operations =>
              previous.filteredTransactions != current.filteredTransactions ||
                  previous.dateFrom != current.dateFrom ||
                  previous.dateTo != current.dateTo ||
                  previous.filterType != current.filterType ||
                  previous.paymentMethod != current.paymentMethod ||
                  previous.query != current.query,
            CashSection.shifts =>
              previous.activeShift != current.activeShift ||
                  previous.shifts != current.shifts ||
                  previous.registers != current.registers,
            CashSection.summary => previous.summaries != current.summaries,
            CashSection.pos => previous.registers != current.registers,
            CashSection.receipts => false,
            CashSection.writeoffs => false,
            CashSection.onec => previous.transactions != current.transactions,
            CashSection.edits => false,
          };
        }
        return true;
      },
      builder: (context, state) {
        if (state is! CashLoaded) {
          return Scaffold(
            backgroundColor: colors.background,
            appBar: AppBar(
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              leading: const BackButton(),
              title: Text(
                _cashSectionTitle(language, widget.section),
                style: textStyles.h2Sans.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Container(height: 1, color: colors.border),
              ),
            ),
            body: switch (widget.section) {
              CashSection.pos => const CashPosShimmer(),
              CashSection.receipts => const LedgerListShimmer(itemCount: 6),
              CashSection.writeoffs => const LedgerListShimmer(itemCount: 6),
              CashSection.onec => const CashOnecShimmer(),
              CashSection.shifts => const CashShiftsShimmer(),
              CashSection.summary => const CashSummaryShimmer(),
              CashSection.edits => const LedgerListShimmer(itemCount: 6),
              CashSection.operations => const LedgerListShimmer(itemCount: 6),
            },
          );
        }

        Widget? fab;
        if (!isViewer) {
          if (widget.section == CashSection.operations) {
            fab = LedgerFab(
              heroTag: 'cash_op_fab',
              onPressed: () => _showAddTransactionBottomSheet(
                context,
                authState,
                state.registers,
              ),
              icon: TablerIcons.plus,
              label: language.translate('cash_new_operation_btn'),
            );
          } else if (widget.section == CashSection.shifts) {
            fab = LedgerFab(
              heroTag: 'cash_shift_fab',
              onPressed: () =>
                  _showOpenShiftBottomSheet(context, state.registers),
              icon: TablerIcons.plus,
              label: language.translate('cash_open_shift_btn'),
            );
          }
        }

        return Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: const BackButton(),
            title: Text(
              _cashSectionTitle(language, widget.section),
              style: textStyles.h2Sans.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            actions: [
              if (widget.section == CashSection.operations)
                IconButton(
                  tooltip: language.translate('cash_filters'),
                  onPressed: () => _showFiltersSheet(context, state),
                  icon: Badge(
                    isLabelVisible: _hasActiveFilters,
                    smallSize: 8,
                    backgroundColor: colors.brand,
                    child: Icon(
                      TablerIcons.adjustments_horizontal,
                      color: colors.brand,
                    ),
                  ),
                ),
              if (widget.section != CashSection.pos &&
                  widget.section != CashSection.receipts &&
                  widget.section != CashSection.writeoffs &&
                  widget.section != CashSection.onec &&
                  widget.section != CashSection.edits)
                IconButton(
                  tooltip: language.translate('cash_download_report'),
                  onPressed: () => _showReportDownloadBottomSheet(context),
                  icon: Icon(TablerIcons.download, color: colors.brand),
                ),
              const SizedBox(width: 4),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: colors.border),
            ),
          ),
          floatingActionButton: fab,
          body: switch (widget.section) {
            CashSection.operations => _buildOperationsTab(
              context,
              state,
              isViewer,
            ),
            CashSection.shifts => _buildShiftsTab(context, state, isViewer),
            CashSection.summary => _buildSummaryTab(context, state.summaries),
            CashSection.pos => CashPosView(state: state, isViewer: isViewer),
            CashSection.receipts => const CashReceiptsView(),
            CashSection.writeoffs => CashWriteoffsView(isViewer: isViewer),
            CashSection.onec => const CashOneCKkmView(),
            CashSection.edits => const CashEditsView(),
          },
        );
      },
    );
  }
}
