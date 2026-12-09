import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../presentation/widgets/image_cache_extent.dart';
import '../../../core/network/user_facing_error.dart';
import '../../../core/observability/app_error_reporter.dart';
import '../../../core/platform/temp_file_cleanup.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/network/api_client.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/ledger_layout.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/models/ui_feedback.dart';
import '../../../features/auth/bloc/auth_bloc.dart';
import '../../../features/auth/bloc/auth_state.dart';
import '../../../features/auth/domain/app_access.dart';
import '../../../features/warehouse/bloc/warehouse_bloc.dart';
import '../../../features/warehouse/bloc/warehouse_event.dart';
import '../../../features/warehouse/bloc/warehouse_state.dart';
import '../../../features/warehouse/domain/warehouse_models.dart';
import '../../../features/warehouse/domain/warehouse_repository.dart';
import '../../../presentation/widgets/expansible_widget.dart';
import '../../../presentation/widgets/ledger_barcode_scanner.dart';
import '../../../presentation/widgets/ledger_card.dart';
import '../../../presentation/widgets/ledger_scan_capture.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../../presentation/widgets/ledger_fab.dart';
import '../../../presentation/widgets/ledger_segmented_control.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';
import '../../../presentation/widgets/ledger_spotlight.dart';
import '../../assistant/presentation/ledger_ai_assistant.dart';
import 'warehouse_expiring_sheet.dart';

class WarehouseScreen extends StatefulWidget {
  const WarehouseScreen({super.key});

  @override
  State<WarehouseScreen> createState() => _WarehouseScreenState();
}

class _WarehouseScreenState extends State<WarehouseScreen> {
  @override
  Widget build(BuildContext context) {
    context.watch<LanguageCubit>();
    try {
      context.read<WarehouseBloc>();
      return const WarehouseView();
    } catch (_) {
      return BlocProvider<WarehouseBloc>(
        create: (context) =>
            WarehouseBloc(context.read<WarehouseRepository>())
              ..add(LoadWarehouseData()),
        child: const WarehouseView(),
      );
    }
  }
}

enum WarehouseSection { products, movements, batches, analysis }

enum _WarehouseHomeTab { overview, products, movements, batches }

String _warehouseSectionTitle(
  LanguageCubit language,
  WarehouseSection section,
) {
  return language.translate(switch (section) {
    WarehouseSection.products => 'warehouse_tab_products',
    WarehouseSection.movements => 'warehouse_tab_movements',
    WarehouseSection.batches => 'warehouse_tab_batches',
    WarehouseSection.analysis => 'warehouse_tab_analysis',
  });
}

void _openWarehouseSection(BuildContext context, WarehouseSection section) {
  final bloc = context.read<WarehouseBloc>();
  if (section == WarehouseSection.analysis) {
    final state = bloc.state;
    if (state is WarehouseLoaded &&
        state.stockAnalysis == null &&
        !state.isAnalysisLoading) {
      bloc.add(const RunStockAnalysisRequested());
    }
  }
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => BlocProvider.value(
        value: bloc,
        child: WarehouseSectionScreen(section: section),
      ),
    ),
  );
}

Future<void> _refreshWarehouse(BuildContext context) async {
  final bloc = context.read<WarehouseBloc>();
  final prevNonce = bloc.state is WarehouseLoaded
      ? (bloc.state as WarehouseLoaded).refreshNonce
      : -1;
  final done = bloc.stream
      .firstWhere(
        (state) =>
            state is WarehouseError ||
            (state is WarehouseLoaded && state.refreshNonce != prevNonce),
      )
      .timeout(const Duration(seconds: 15), onTimeout: () => bloc.state);
  bloc.add(const LoadWarehouseData());
  await done;
}

Future<void> _shareWarehousePdfBytes(
  BuildContext context,
  LanguageCubit language,
  List<int> bytes,
) async {
  final origin = shareOriginFromContext(context);
  try {
    final tempDir = await getTemporaryDirectory();
    final file = File(
      '${tempDir.path}/warehouse_labels_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(bytes);
    scheduleTempFileDeletion(file);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        sharePositionOrigin: origin,
      ),
    );
  } catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(language.resolveMessage(userFacingError(e)))),
    );
  }
}

class WarehouseView extends StatefulWidget {
  const WarehouseView({super.key});

  @override
  State<WarehouseView> createState() => _WarehouseViewState();
}

class _WarehouseViewState extends State<WarehouseView> {
  var _visibleLoadScheduled = false;
  _WarehouseHomeTab _activeTab = _WarehouseHomeTab.overview;
  final Set<_WarehouseHomeTab> _visitedTabs = {_WarehouseHomeTab.overview};
  var _productsLowStockOnly = false;
  var _productsFilterVersion = 0;

  void _selectTab(_WarehouseHomeTab tab, {bool? lowStockOnly}) {
    HapticFeedback.selectionClick();
    setState(() {
      _activeTab = tab;
      _visitedTabs.add(tab);
      if (lowStockOnly != null) {
        _productsLowStockOnly = lowStockOnly;
        _productsFilterVersion++;
      }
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
    if (_visibleLoadScheduled || !TickerMode.valuesOf(context).enabled) return;
    _visibleLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final bloc = context.read<WarehouseBloc>();
      if (bloc.state is! WarehouseLoaded) {
        bloc.add(const LoadWarehouseData());
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final localeCubit = context.watch<LanguageCubit>();
    final storeName = _currentStoreName(context);
    final authState = context.watch<AuthBloc>().state;
    final canManage =
        authState is AuthAuthenticated &&
        authState.role.canManage(AppCapability.warehouse);

    return BlocConsumer<WarehouseBloc, WarehouseState>(
      listenWhen: (previous, current) {
        if (current is! WarehouseLoaded) return false;
        final prevLoaded = previous is WarehouseLoaded ? previous : null;
        final hasPdf =
            current.pdfBytes != null &&
            current.pdfBytes!.isNotEmpty &&
            current.pdfNonce != prevLoaded?.pdfNonce;
        final hasMessage =
            (current.errorMessage != null &&
                current.errorMessage != prevLoaded?.errorMessage) ||
            (current.feedback != null &&
                current.feedback != prevLoaded?.feedback) ||
            (current.successMessage != null &&
                current.successMessage != prevLoaded?.successMessage);
        return hasPdf || hasMessage;
      },
      listener: (context, state) {
        if (state is! WarehouseLoaded) return;
        if (ModalRoute.of(context)?.isCurrent != true) return;
        if (state.pdfBytes != null && state.pdfBytes!.isNotEmpty) {
          _shareWarehousePdfBytes(context, localeCubit, state.pdfBytes!);
        }
        if (state.errorMessage != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(localeCubit.translateMessage(state.errorMessage!)),
              backgroundColor: colors.accentRed,
            ),
          );
        } else if (state.feedback != null) {
          final fb = state.feedback!;
          final text = switch (fb) {
            WarehouseActionFeedback(:final translationKey, :final count) =>
              localeCubit.translate(
                translationKey,
                params: {'count': '$count'},
              ),
            LocalizedFeedback(:final translationKey, :final params) =>
              localeCubit.translate(translationKey, params: params),
            ShiftClosedFeedback(
              :final diffFormatted,
              :final expectedFormatted,
            ) =>
              localeCubit.translate(
                'cash_shift_closed_diff',
                params: {'diff': diffFormatted, 'expected': expectedFormatted},
              ),
          };
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(text), backgroundColor: colors.accentGreen),
          );
        } else if (state.successMessage != null) {
          final raw = state.successMessage!;
          final parts = raw.split('|');
          final text = parts.length == 2
              ? localeCubit.translate(parts[0], params: {'count': parts[1]})
              : localeCubit.translateMessage(raw);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(text), backgroundColor: colors.accentGreen),
          );
        }
      },
      buildWhen: (previous, current) {
        if (previous is WarehouseLoaded && current is WarehouseLoaded) {
          return previous.products != current.products ||
              previous.movements != current.movements ||
              previous.batches != current.batches ||
              previous.batchesExpiringOnly != current.batchesExpiringOnly ||
              previous.stockAnalysis != current.stockAnalysis ||
              previous.isAnalysisLoading != current.isAnalysisLoading ||
              previous.analysisError != current.analysisError ||
              previous.summary != current.summary;
        }
        return previous.runtimeType != current.runtimeType ||
            previous != current;
      },
      builder: (context, state) {
        if (state is WarehouseError) {
          return Scaffold(
            backgroundColor: colors.background,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      TablerIcons.alert_circle,
                      size: LedgerIconSize.empty,
                      color: colors.accentRed,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      localeCubit.translateMessage(state.message),
                      style: textStyles.bodySans,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () => context.read<WarehouseBloc>().add(
                        const LoadWarehouseData(),
                      ),
                      child: Text(localeCubit.translate('common_retry')),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final loadedState = state is WarehouseLoaded ? state : null;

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
                  localeCubit.translate('warehouse_title'),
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
              if (_activeTab == _WarehouseHomeTab.products &&
                  loadedState != null) ...[
                IconButton(
                  key: const ValueKey('warehouse-expiring'),
                  tooltip: localeCubit.translate('warehouse_expiring_title'),
                  onPressed: () => showExpiringSheet(context),
                  icon: Icon(
                    TablerIcons.calendar_due,
                    size: LedgerIconSize.lg,
                    color: colors.textPrimary,
                  ),
                ),
                IconButton(
                  tooltip: localeCubit.translate('warehouse_print_labels_btn'),
                  onPressed: () => _showPrintLabelsBottomSheet(
                    context,
                    loadedState.products,
                  ),
                  icon: Icon(
                    TablerIcons.printer,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                ),
                if (canManage)
                  PopupMenuButton<String>(
                    icon: Icon(
                      TablerIcons.dots_vertical,
                      size: LedgerIconSize.lg,
                      color: colors.textPrimary,
                    ),
                    onSelected: (val) {
                      if (val == 'generate_missing_barcodes') {
                        context.read<WarehouseBloc>().add(
                          const AssignMissingBarcodesRequested(),
                        );
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'generate_missing_barcodes',
                        child: Row(
                          children: [
                            const Icon(
                              TablerIcons.barcode,
                              size: LedgerIconSize.sm,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              localeCubit.translate(
                                'warehouse_generate_missing_barcodes_btn',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ] else if (canManage) ...[
                IconButton(
                  tooltip: localeCubit.translate(
                    'warehouse_expiry_check_tooltip',
                  ),
                  onPressed: () {
                    context.read<WarehouseBloc>().add(
                      const RunExpiryCheckRequested(),
                    );
                  },
                  icon: Icon(
                    TablerIcons.alert_triangle,
                    color: colors.accentAmber,
                    size: LedgerIconSize.lg,
                  ),
                ),
              ],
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
                      child: LedgerSegmentedControl<_WarehouseHomeTab>(
                        height: 38,
                        selectedValue: _activeTab,
                        onValueChanged: (tab) => _selectTab(tab),
                        segments: [
                          LedgerSegmentItem(
                            value: _WarehouseHomeTab.overview,
                            label: localeCubit.translate(
                              'warehouse_tab_overview',
                            ),
                          ),
                          LedgerSegmentItem(
                            value: _WarehouseHomeTab.products,
                            label: localeCubit.translate(
                              'warehouse_tab_products',
                            ),
                          ),
                          LedgerSegmentItem(
                            value: _WarehouseHomeTab.movements,
                            label: localeCubit.translate(
                              'warehouse_tab_movements',
                            ),
                          ),
                          LedgerSegmentItem(
                            value: _WarehouseHomeTab.batches,
                            label: localeCubit.translate(
                              'warehouse_tab_batches',
                            ),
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
              ? const WarehouseOverviewShimmer()
              : IndexedStack(
                  index: _activeTab.index,
                  children: [
                    _buildOverviewHome(
                      context,
                      loadedState,
                      canManage: canManage,
                    ),
                    _visitedTabs.contains(_WarehouseHomeTab.products)
                        ? _WarehouseProductsTab(
                            state: loadedState,
                            embedded: true,
                            canManage: canManage,
                            initialLowStockOnly: _productsLowStockOnly,
                            filterVersion: _productsFilterVersion,
                          )
                        : const SizedBox.shrink(),
                    _visitedTabs.contains(_WarehouseHomeTab.movements)
                        ? _WarehouseMovementsTab(
                            state: loadedState,
                            embedded: true,
                            canManage: canManage,
                          )
                        : const SizedBox.shrink(),
                    _visitedTabs.contains(_WarehouseHomeTab.batches)
                        ? _buildBatchesTab(
                            context,
                            loadedState,
                            canManage: canManage,
                            embedded: true,
                          )
                        : const SizedBox.shrink(),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildOverviewHome(
    BuildContext context,
    WarehouseLoaded state, {
    required bool canManage,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final localeCubit = context.watch<LanguageCubit>();
    final oCcy = localizedDecimalFormat(context);

    final totalProducts = state.summary.productsCount > 0
        ? state.summary.productsCount
        : state.products.length;
    final totalValue = state.summary.totalStockValue;
    final outOfStockCount = state.products.where((p) => p.stockQty <= 0).length;
    final lowStockCount = state.products.where((p) {
      if (p.stockQty <= 0) return false;
      return p.minStock != null ? p.stockQty <= p.minStock! : p.stockQty <= 5;
    }).length;
    final riskyProductsCount = outOfStockCount + lowStockCount;
    final expiringBatchesCount = state.batches
        .where((b) => b.isExpired || b.isUrgent)
        .length;

    final heroCaption = expiringBatchesCount > 0
        ? localeCubit.translate(
            'warehouse_hero_expiring_caption',
            params: {'count': '$expiringBatchesCount'},
          )
        : outOfStockCount > 0
        ? localeCubit.translate(
            'warehouse_hero_zero_caption',
            params: {'count': '$outOfStockCount'},
          )
        : localeCubit.translate(
            'warehouse_count_positions',
            params: {'count': totalProducts},
          );

    final recentMovements = state.movements.take(5).toList();

    final quickActions = <(IconData, String, VoidCallback)>[
      (
        TablerIcons.box,
        localeCubit.translate('warehouse_tab_products'),
        () => _selectTab(_WarehouseHomeTab.products, lowStockOnly: false),
      ),
      (
        TablerIcons.arrows_exchange,
        localeCubit.translate('warehouse_tab_movements'),
        () => _selectTab(_WarehouseHomeTab.movements),
      ),
      (
        TablerIcons.layers_linked,
        localeCubit.translate('warehouse_tab_batches'),
        () => _selectTab(_WarehouseHomeTab.batches),
      ),
      (
        TablerIcons.chart_pie,
        localeCubit.translate('warehouse_tab_analysis'),
        () => _openWarehouseSection(context, WarehouseSection.analysis),
      ),
      (
        TablerIcons.printer,
        localeCubit.translate('warehouse_print_labels_short'),
        () => _showPrintLabelsBottomSheet(context, state.products),
      ),
      if (canManage)
        (
          TablerIcons.plus,
          localeCubit.translate('warehouse_add_batch_btn'),
          () => _showAddBatchDialog(context),
        ),
    ];

    final sections = <(IconData, String, String, VoidCallback)>[
      (
        TablerIcons.box,
        localeCubit.translate('warehouse_tab_products'),
        localeCubit.translate(
          'warehouse_count_positions',
          params: {'count': state.products.length},
        ),
        () => _selectTab(_WarehouseHomeTab.products, lowStockOnly: false),
      ),
      (
        TablerIcons.arrows_exchange,
        localeCubit.translate('warehouse_tab_movements'),
        localeCubit.translate(
          'warehouse_count_operations',
          params: {'count': state.movements.length},
        ),
        () => _selectTab(_WarehouseHomeTab.movements),
      ),
      (
        TablerIcons.layers_linked,
        localeCubit.translate('warehouse_tab_batches'),
        localeCubit.translate(
          'warehouse_count_batches',
          params: {'count': state.batches.length},
        ),
        () => _selectTab(_WarehouseHomeTab.batches),
      ),
      (
        TablerIcons.chart_pie,
        localeCubit.translate('warehouse_tab_analysis'),
        localeCubit.translate('warehouse_hub_analysis_sub'),
        () => _openWarehouseSection(context, WarehouseSection.analysis),
      ),
    ];

    return RefreshIndicator(
      onRefresh: () => _refreshWarehouse(context),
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
            // 1. Unified Stock Value Hero (mirrors Панель, Касса, Задачи)
            LedgerHero(
              onTap: () =>
                  _selectTab(_WarehouseHomeTab.products, lowStockOnly: false),
              label: localeCubit.translate('warehouse_stats_value'),
              value: localeCubit.translate(
                'warehouse_amount_tjs',
                params: {'amount': oCcy.format(totalValue)},
              ),
              caption: heroCaption,
              captionColor: expiringBatchesCount > 0
                  ? colors.accentAmber
                  : outOfStockCount > 0
                  ? colors.accentRed
                  : colors.accentGreen,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LedgerIconBadge(
                    icon: TablerIcons.box_seam,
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
                          onTap: () => _selectTab(
                            _WarehouseHomeTab.products,
                            lowStockOnly: false,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  localeCubit.translate(
                                    'warehouse_stats_count',
                                  ),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$totalProducts',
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
                          onTap: () => _selectTab(_WarehouseHomeTab.movements),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  localeCubit.translate(
                                    'warehouse_tab_movements',
                                  ),
                                  style: textStyles.smallSans.copyWith(
                                    color: colors.textSecondary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${state.movements.length}',
                                  style: textStyles.bodyMono.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: colors.brand,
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

            // 3. Primary Actions Row (if canManage)
            if (canManage) ...[
              LedgerPairRow(
                gap: 10,
                left: ElevatedButton.icon(
                  onPressed: () => _showAddProductDialog(context),
                  icon: const Icon(TablerIcons.plus, size: LedgerIconSize.md),
                  label: Text(
                    localeCubit.translate('warehouse_add_product_btn'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                right: OutlinedButton.icon(
                  onPressed: () => _showAddMovementDialog(context),
                  icon: Icon(
                    TablerIcons.arrow_left_right,
                    size: LedgerIconSize.md,
                    color: colors.brand,
                  ),
                  label: Text(
                    localeCubit.translate('warehouse_movement_btn'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 4. Symmetric KPI Pair
            LedgerPairRow(
              gap: 12,
              left: LedgerMetricTile(
                icon: riskyProductsCount > 0
                    ? TablerIcons.alert_triangle
                    : TablerIcons.circle_check,
                iconColor: outOfStockCount > 0
                    ? colors.accentRed
                    : riskyProductsCount > 0
                    ? colors.accentAmber
                    : colors.accentGreen,
                label: localeCubit.translate('warehouse_kpi_low_stock'),
                value: '$riskyProductsCount',
                delta: outOfStockCount > 0
                    ? localeCubit.translate(
                        'warehouse_kpi_out_of_stock_delta',
                        params: {'count': '$outOfStockCount'},
                      )
                    : localeCubit.translate('warehouse_kpi_all_in_stock'),
                deltaColor: outOfStockCount > 0
                    ? colors.accentRed
                    : colors.accentGreen,
                onTap: () => _selectTab(
                  _WarehouseHomeTab.products,
                  lowStockOnly: riskyProductsCount > 0,
                ),
              ),
              right: LedgerMetricTile(
                icon: TablerIcons.layers_linked,
                iconColor: expiringBatchesCount > 0
                    ? colors.accentAmber
                    : colors.brand,
                label: localeCubit.translate('warehouse_tab_batches'),
                value: '${state.batches.length}',
                delta: expiringBatchesCount > 0
                    ? localeCubit.translate(
                        'warehouse_kpi_expiring_delta',
                        params: {'count': '$expiringBatchesCount'},
                      )
                    : localeCubit.translate('warehouse_kpi_batches_ok'),
                deltaColor: expiringBatchesCount > 0
                    ? colors.accentAmber
                    : colors.accentGreen,
                onTap: () => _selectTab(_WarehouseHomeTab.batches),
              ),
            ),
            const SizedBox(height: 16),

            // 5. Quick Access Strip
            Text(
              localeCubit.translate('warehouse_quick_actions'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 40,
              child: ListView.separated(
                primary: false,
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

            // 6. Warehouse Sections Grid (symmetric 2x2 LedgerReportTile)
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
                        localeCubit.translate('warehouse_sections_title'),
                        style: textStyles.h2Sans.copyWith(
                          fontSize: context.fontSize(16),
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        localeCubit.translate('warehouse_sections_subtitle'),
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

            // 7. Recent Movements Feed
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    localeCubit.translate('warehouse_recent_movements'),
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: colors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => _selectTab(_WarehouseHomeTab.movements),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        localeCubit.translate('common_view_all'),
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
            if (recentMovements.isEmpty)
              LedgerCard(
                borderRadius: 12,
                padding: const EdgeInsets.symmetric(
                  vertical: 28,
                  horizontal: 16,
                ),
                child: Column(
                  children: [
                    Icon(
                      TablerIcons.arrows_exchange,
                      size: LedgerIconSize.empty,
                      color: colors.textTooltip,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      localeCubit.translate('warehouse_empty_movements'),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              ...recentMovements.map(
                (m) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _buildMovementItem(context, m, oCcy),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

Widget _buildMovementItem(
  BuildContext context,
  WarehouseMovement m,
  dynamic oCcy,
) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final localeCubit = context.read<LanguageCubit>();
  final isIncome = m.direction == 'income';
  final tone = isIncome ? colors.accentGreen : colors.accentRed;

  return LedgerCard(
    borderRadius: 12,
    padding: const EdgeInsets.all(14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                localeCubit.translateMessage(m.productName),
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatLocalizedDateTime(
                context,
                m.occurredAt,
                style: LocalizedDateTimeStyle.dateTime,
              ),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isIncome
                      ? TablerIcons.arrow_down_left
                      : TablerIcons.arrow_up_right,
                  size: LedgerIconSize.sm,
                  color: tone,
                ),
                const SizedBox(width: 4),
                Text(
                  isIncome
                      ? localeCubit.translate('warehouse_movement_income')
                      : localeCubit.translate('warehouse_movement_expense'),
                  style: textStyles.captionSans.copyWith(
                    color: tone,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      localeCubit.translate(
                        'warehouse_movement_quantity',
                        params: {
                          'sign': isIncome ? '+' : '-',
                          'quantity': formatLocalizedNumber(context, m.qty),
                        },
                      ),
                      style: textStyles.bodyMono.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                        color: tone,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      localeCubit.translate(
                        'warehouse_amount_tjs',
                        params: {'amount': oCcy.format(m.amount)},
                      ),
                      style: textStyles.bodyMono.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (m.note != null && m.note!.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            localeCubit.translateMessage(m.note!),
            style: textStyles.captionSans.copyWith(
              color: colors.textSecondary,
              fontSize: 12.5,
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Полноэкранный детальный просмотр раздела склада (Товары, Движения, Партии, Анализ).
class WarehouseSectionScreen extends StatelessWidget {
  final WarehouseSection section;

  const WarehouseSectionScreen({super.key, required this.section});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final language = context.watch<LanguageCubit>();
    final authState = context.watch<AuthBloc>().state;
    final canManage =
        authState is AuthAuthenticated &&
        authState.role.canManage(AppCapability.warehouse);

    return BlocBuilder<WarehouseBloc, WarehouseState>(
      builder: (context, state) {
        final loadedState = state is WarehouseLoaded ? state : null;

        return Scaffold(
          backgroundColor: colors.background,
          appBar: AppBar(
            title: Text(
              _warehouseSectionTitle(language, section),
              style: textStyles.h2Sans.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: colors.textPrimary,
              ),
            ),
            leading: const BackButton(),
            backgroundColor: colors.surface,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            scrolledUnderElevation: 0,
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(1),
              child: Container(height: 1, color: colors.border),
            ),
            actions: [
              if (section == WarehouseSection.products &&
                  loadedState != null) ...[
                IconButton(
                  tooltip: language.translate('warehouse_print_labels_btn'),
                  onPressed: () => _showPrintLabelsBottomSheet(
                    context,
                    loadedState.products,
                  ),
                  icon: const Icon(
                    TablerIcons.printer,
                    size: LedgerIconSize.lg,
                  ),
                ),
                if (canManage)
                  PopupMenuButton<String>(
                    icon: const Icon(
                      TablerIcons.dots_vertical,
                      size: LedgerIconSize.lg,
                    ),
                    onSelected: (val) {
                      if (val == 'generate_missing_barcodes') {
                        context.read<WarehouseBloc>().add(
                          const AssignMissingBarcodesRequested(),
                        );
                      }
                    },
                    itemBuilder: (ctx) => [
                      PopupMenuItem(
                        value: 'generate_missing_barcodes',
                        child: Row(
                          children: [
                            const Icon(
                              TablerIcons.barcode,
                              size: LedgerIconSize.sm,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              language.translate(
                                'warehouse_generate_missing_barcodes_btn',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
              ],
              if (section == WarehouseSection.analysis)
                IconButton(
                  tooltip: language.translate('warehouse_analysis_rerun'),
                  onPressed: () {
                    context.read<WarehouseBloc>().add(
                      const RunStockAnalysisRequested(),
                    );
                  },
                  icon: const Icon(
                    TablerIcons.refresh,
                    size: LedgerIconSize.lg,
                  ),
                ),
            ],
          ),
          floatingActionButton: canManage && loadedState != null
              ? switch (section) {
                  WarehouseSection.products => LedgerFab(
                    heroTag: null,
                    onPressed: () => _showAddProductDialog(context),
                    icon: TablerIcons.plus,
                    label: language.translate('warehouse_add_product_btn'),
                  ),
                  WarehouseSection.movements => LedgerFab(
                    heroTag: null,
                    onPressed: () => _showAddMovementDialog(context),
                    icon: TablerIcons.arrow_left_right,
                    label: language.translate('warehouse_movement_btn'),
                  ),
                  WarehouseSection.batches => LedgerFab(
                    heroTag: null,
                    onPressed: () => _showAddBatchDialog(context),
                    icon: TablerIcons.layers_linked,
                    label: language.translate('warehouse_add_batch_btn'),
                  ),
                  _ => null,
                }
              : null,
          body: BlocListener<WarehouseBloc, WarehouseState>(
            listenWhen: (previous, current) {
              if (current is! WarehouseLoaded) return false;
              final prevLoaded = previous is WarehouseLoaded ? previous : null;
              return current.pdfBytes != null &&
                  current.pdfBytes!.isNotEmpty &&
                  current.pdfNonce != prevLoaded?.pdfNonce;
            },
            listener: (context, state) {
              if (state is! WarehouseLoaded) return;
              if (ModalRoute.of(context)?.isCurrent != true) return;
              final bytes = state.pdfBytes;
              if (bytes != null && bytes.isNotEmpty) {
                _shareWarehousePdfBytes(context, language, bytes);
              }
            },
            child: loadedState != null
                ? switch (section) {
                    WarehouseSection.products => _buildProductsTab(
                      context,
                      loadedState,
                    ),
                    WarehouseSection.movements => _buildMovementsTab(
                      context,
                      loadedState,
                    ),
                    WarehouseSection.batches => _buildBatchesTab(
                      context,
                      loadedState,
                      canManage: canManage,
                    ),
                    WarehouseSection.analysis => _buildAnalysisTab(
                      context,
                      loadedState,
                    ),
                  }
                : switch (section) {
                    WarehouseSection.products =>
                      const WarehouseProductsShimmer(),
                    WarehouseSection.analysis =>
                      const WarehouseAnalysisShimmer(),
                    _ => const LedgerListShimmer(itemCount: 6),
                  },
          ),
        );
      },
    );
  }
}

Widget _buildProductsTab(BuildContext context, WarehouseLoaded state) {
  return _WarehouseProductsTab(state: state);
}

class _WarehouseProductsTab extends StatefulWidget {
  const _WarehouseProductsTab({
    required this.state,
    this.embedded = false,
    this.canManage = false,
    this.initialLowStockOnly = false,
    this.filterVersion = 0,
  });

  final WarehouseLoaded state;
  final bool embedded;
  final bool canManage;
  final bool initialLowStockOnly;
  final int filterVersion;

  @override
  State<_WarehouseProductsTab> createState() => _WarehouseProductsTabState();
}

class _WarehouseProductsTabState extends State<_WarehouseProductsTab> {
  final _search = TextEditingController();
  Timer? _searchDebounce;
  var _query = '';
  var _categories = <ProductCategory>[];
  var _categoryFilter = '';
  late bool _lowStockOnly;

  @override
  void initState() {
    super.initState();
    _lowStockOnly = widget.initialLowStockOnly;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadCategories();
    });
  }

  @override
  void didUpdateWidget(covariant _WarehouseProductsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.state.products != widget.state.products) {
      _loadCategories();
    }
    if (oldWidget.filterVersion != widget.filterVersion) {
      _lowStockOnly = widget.initialLowStockOnly;
    }
  }

  Future<void> _loadCategories() async {
    List<ProductCategory> list;
    try {
      list = await context.read<WarehouseRepository>().getCategories();
    } catch (_) {
      final seen = <String>{};
      list = [
        for (final product in widget.state.products)
          if (product.categoryId != null &&
              product.categoryId!.isNotEmpty &&
              product.categoryName != null &&
              product.categoryName!.isNotEmpty &&
              seen.add(product.categoryId!))
            ProductCategory(
              id: product.categoryId!,
              name: product.categoryName!,
            ),
      ];
    }
    if (!mounted) return;
    setState(() => _categories = list);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  bool _matchesCategory(WarehouseProduct product) {
    return switch (_categoryFilter) {
      '' => true,
      'none' => product.categoryId == null || product.categoryId!.isEmpty,
      _ => product.categoryId == _categoryFilter,
    };
  }

  bool _isLowOrOutOfStock(WarehouseProduct p) {
    if (p.stockQty <= 0) return true;
    return p.minStock != null ? p.stockQty <= p.minStock! : p.stockQty <= 5;
  }

  bool get _hasActiveFilters =>
      _query.isNotEmpty || _categoryFilter.isNotEmpty || _lowStockOnly;

  void _resetFilters() {
    _searchDebounce?.cancel();
    _search.clear();
    setState(() {
      _query = '';
      _categoryFilter = '';
      _lowStockOnly = false;
    });
  }

  List<WarehouseProduct> get _filtered {
    final q = _query;
    return widget.state.products.where((p) {
      final matchesQuery =
          q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          (p.sku?.toLowerCase().contains(q) ?? false) ||
          (p.barcode?.toLowerCase().contains(q) ?? false);
      final matchesLow = !_lowStockOnly || _isLowOrOutOfStock(p);
      return matchesQuery && matchesLow && _matchesCategory(p);
    }).toList();
  }

  String _categoryFilterLabel(LanguageCubit language) {
    return switch (_categoryFilter) {
      '' => language.translate('warehouse_filter_all_categories'),
      'none' => language.translate('warehouse_filter_no_category'),
      _ =>
        _categories
                .where((c) => c.id == _categoryFilter)
                .map((c) => c.name)
                .firstOrNull ??
            widget.state.products
                .where((p) => p.categoryId == _categoryFilter)
                .map((p) => p.categoryName)
                .whereType<String>()
                .firstOrNull ??
            language.translate('warehouse_filter_all_categories'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final colors = context.colors;
    final textStyles = context.textStyles;
    final localeCubit = context.watch<LanguageCubit>();
    final oCcy = localizedDecimalFormat(context);
    final filtered = _filtered;
    final lowCount = state.products.where(_isLowOrOutOfStock).length;
    final canWrite = context.select<AuthBloc, bool>((bloc) {
      final auth = bloc.state;
      return auth is AuthAuthenticated &&
          auth.role.canWrite(AppCapability.warehouse);
    });

    return RefreshIndicator(
      onRefresh: () async {
        await _refreshWarehouse(context);
        await _loadCategories();
      },
      child: ListView.separated(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + kLiquidNavClearance,
        ),
        itemCount: filtered.isEmpty ? 3 : filtered.length + 2,
        separatorBuilder: (context, index) =>
            SizedBox(height: index == 0 ? 12 : 10),
        itemBuilder: (context, index) {
          if (index == 1) {
            final showCategoryFilter =
                _categories.isNotEmpty ||
                state.products.any(
                  (p) => p.categoryId != null && p.categoryId!.isNotEmpty,
                );
            final categoryItems = <String>[
              '',
              if (state.products.any(
                (p) => p.categoryId == null || p.categoryId!.isEmpty,
              ))
                'none',
              ..._categories.map((c) => c.id),
            ];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _search,
                  onChanged: (value) {
                    _searchDebounce?.cancel();
                    _searchDebounce = Timer(
                      const Duration(milliseconds: 250),
                      () {
                        if (!mounted) return;
                        setState(() => _query = value.trim().toLowerCase());
                      },
                    );
                  },
                  decoration: InputDecoration(
                    hintText: localeCubit.translate('warehouse_search_hint'),
                    prefixIcon: Icon(
                      TablerIcons.search,
                      size: LedgerIconSize.md,
                      color: colors.textSecondary,
                    ),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_search.text.isNotEmpty)
                          IconButton(
                            onPressed: () {
                              _searchDebounce?.cancel();
                              _search.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              TablerIcons.x,
                              size: LedgerIconSize.sm,
                              color: colors.textSecondary,
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        IconButton(
                          tooltip: localeCubit.translate('scan_barcode_title'),
                          onPressed: () async {
                            final code = await LedgerBarcodeScanner.open(
                              context,
                            );
                            if (code == null || !mounted) return;
                            _searchDebounce?.cancel();
                            setState(() {
                              _search.text = code;
                              _query = code.trim().toLowerCase();
                            });
                          },
                          icon: Icon(
                            TablerIcons.camera,
                            size: LedgerIconSize.lg,
                            color: colors.brand,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _WarehouseFilterChip(
                        label: localeCubit.translate('warehouse_filter_all'),
                        count: state.products.length,
                        selected: !_lowStockOnly,
                        onTap: () => setState(() => _lowStockOnly = false),
                      ),
                      const SizedBox(width: 8),
                      _WarehouseFilterChip(
                        label: localeCubit.translate(
                          'warehouse_filter_low_stock',
                        ),
                        count: lowCount,
                        selected: _lowStockOnly,
                        accentColor: colors.accentAmber,
                        onTap: () => setState(() => _lowStockOnly = true),
                      ),
                    ],
                  ),
                ),
                if (showCategoryFilter) ...[
                  const SizedBox(height: 8),
                  ExpansibleWidget<String>.selection(
                    cardPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 2,
                    ),
                    title: Text(
                      _categoryFilterLabel(localeCubit),
                      style: textStyles.bodySans,
                    ),
                    items: categoryItems,
                    selectedValue: _categoryFilter,
                    itemLabelBuilder: (id) => switch (id) {
                      '' => localeCubit.translate(
                        'warehouse_filter_all_categories',
                      ),
                      'none' => localeCubit.translate(
                        'warehouse_filter_no_category',
                      ),
                      _ =>
                        _categories
                                .where((c) => c.id == id)
                                .map((c) => c.name)
                                .firstOrNull ??
                            id,
                    },
                    onSelected: (id) => setState(() => _categoryFilter = id),
                  ),
                ],
              ],
            );
          }
          if (index == 0) {
            return LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              localeCubit.translate('warehouse_stats_count'),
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
                                '${state.summary.productsCount}',
                                style: textStyles.h1Mono.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        height: 30,
                        margin: const EdgeInsets.symmetric(horizontal: 12),
                        color: colors.border,
                      ),
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              localeCubit.translate('warehouse_stats_value'),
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
                                localeCubit.translate(
                                  'warehouse_amount_tjs',
                                  params: {
                                    'amount': oCcy.format(
                                      state.summary.totalStockValue,
                                    ),
                                  },
                                ),
                                style: textStyles.h1Mono.copyWith(
                                  color: colors.accentGreen,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (widget.embedded && widget.canManage) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => _showAddProductDialog(context),
                        icon: const Icon(
                          TablerIcons.plus,
                          size: LedgerIconSize.md,
                        ),
                        label: Text(
                          localeCubit.translate('warehouse_add_product_btn'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }

          if (filtered.isEmpty) {
            return LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.box,
                    size: LedgerIconSize.empty,
                    color: colors.textTooltip,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    localeCubit.translate('warehouse_empty_products'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_hasActiveFilters) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _resetFilters,
                      icon: const Icon(TablerIcons.x, size: LedgerIconSize.sm),
                      label: Text(
                        localeCubit.translate('warehouse_filters_reset'),
                      ),
                    ),
                  ],
                ],
              ),
            );
          }

          final product = filtered[index - 2];

          final isOutOfStock = product.stockQty <= 0;
          final isLowStock = product.minStock != null
              ? product.stockQty <= product.minStock!
              : !isOutOfStock && product.stockQty <= 5;

          final stockStatusColor = isOutOfStock
              ? colors.accentRed
              : (isLowStock ? colors.accentAmber : colors.accentGreen);

          return LedgerCard(
            borderRadius: 12,
            padding: const EdgeInsets.all(14),
            onTap: canWrite
                ? () => _showEditProductSheet(context, product)
                : null,
            child: Row(
              children: [
                _ProductThumb(product: product),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        localeCubit.translateMessage(product.name),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (product.categoryName != null &&
                          product.categoryName!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          product.categoryName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textStyles.captionSans.copyWith(
                            color: colors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (product.sku != null && product.sku!.isNotEmpty)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.surfaceNested,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                product.sku!,
                                style: textStyles.captionSans.copyWith(
                                  color: colors.textSecondary,
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          Text(
                            localeCubit.translate(
                              'warehouse_product_price',
                              params: {'price': oCcy.format(product.price)},
                            ),
                            style: textStyles.captionSans.copyWith(
                              color: colors.textSecondary,
                              fontWeight: FontWeight.w500,
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                      if (product.barcode != null &&
                          product.barcode!.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              TablerIcons.barcode,
                              size: LedgerIconSize.xs,
                              color: colors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                product.barcode!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: textStyles.captionSans.copyWith(
                                  fontFamily: 'monospace',
                                  color: colors.textSecondary,
                                  fontSize: 11.5,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: stockStatusColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        localeCubit.translate(
                          'warehouse_quantity_with_unit',
                          params: {
                            'quantity': formatLocalizedNumber(
                              context,
                              product.stockQty,
                            ),
                            'unit': localeCubit.translateMessage(product.unit),
                          },
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: stockStatusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    if (isLowStock || isOutOfStock) ...[
                      const SizedBox(height: 4),
                      Text(
                        localeCubit.translate('warehouse_low_stock'),
                        style: textStyles.captionSans.copyWith(
                          color: isOutOfStock
                              ? colors.accentRed
                              : colors.accentAmber,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      localeCubit.translate(
                        'warehouse_amount_tjs',
                        params: {
                          'amount': oCcy.format(
                            product.stockQty * product.price,
                          ),
                        },
                      ),
                      style: textStyles.bodyMono.copyWith(
                        color: colors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _WarehouseFilterChip extends StatelessWidget {
  const _WarehouseFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
    this.accentColor,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final Color? accentColor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final activeBg = accentColor ?? colors.brand;

    return Material(
      color: selected ? activeBg : colors.surface,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: selected ? activeBg : colors.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: textStyles.captionSans.copyWith(
                  color: selected ? colors.onBrand : colors.textPrimary,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  fontSize: 12,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: selected
                      ? colors.onBrand.withValues(alpha: 0.25)
                      : colors.surfaceNested,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$count',
                  style: textStyles.captionSans.copyWith(
                    color: selected ? colors.onBrand : colors.textSecondary,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Widget _buildMovementsTab(BuildContext context, WarehouseLoaded state) {
  return _WarehouseMovementsTab(state: state);
}

class _WarehouseMovementsTab extends StatefulWidget {
  const _WarehouseMovementsTab({
    required this.state,
    this.embedded = false,
    this.canManage = false,
  });

  final WarehouseLoaded state;
  final bool embedded;
  final bool canManage;

  @override
  State<_WarehouseMovementsTab> createState() => _WarehouseMovementsTabState();
}

class _WarehouseMovementsTabState extends State<_WarehouseMovementsTab> {
  String _directionFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final localeCubit = context.watch<LanguageCubit>();
    final oCcy = localizedDecimalFormat(context);
    final all = widget.state.movements;
    final incomeCount = all.where((m) => m.direction == 'income').length;
    final expenseCount = all.length - incomeCount;
    final filtered = switch (_directionFilter) {
      'income' => all.where((m) => m.direction == 'income').toList(),
      'expense' => all.where((m) => m.direction != 'income').toList(),
      _ => all,
    };

    return RefreshIndicator(
      onRefresh: () => _refreshWarehouse(context),
      child: ListView(
        primary: false,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(
          16,
          12,
          16,
          16 + kLiquidNavClearance,
        ),
        children: [
          if (widget.embedded && widget.canManage) ...[
            LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              localeCubit.translate(
                                'warehouse_movement_income',
                              ),
                              style: textStyles.smallSans.copyWith(
                                color: colors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$incomeCount',
                              style: textStyles.bodyMono.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.accentGreen,
                              ),
                            ),
                          ],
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
                              localeCubit.translate(
                                'warehouse_movement_expense',
                              ),
                              style: textStyles.smallSans.copyWith(
                                color: colors.textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$expenseCount',
                              style: textStyles.bodyMono.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colors.accentRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () => _showAddMovementDialog(context),
                      icon: const Icon(
                        TablerIcons.arrow_left_right,
                        size: LedgerIconSize.md,
                      ),
                      label: Text(
                        localeCubit.translate('warehouse_movement_btn'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          SingleChildScrollView(
            primary: false,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _WarehouseFilterChip(
                  label: localeCubit.translate('warehouse_filter_all'),
                  count: all.length,
                  selected: _directionFilter == 'all',
                  onTap: () => setState(() => _directionFilter = 'all'),
                ),
                const SizedBox(width: 8),
                _WarehouseFilterChip(
                  label: localeCubit.translate('warehouse_movement_income'),
                  count: incomeCount,
                  selected: _directionFilter == 'income',
                  accentColor: colors.accentGreen,
                  onTap: () => setState(() => _directionFilter = 'income'),
                ),
                const SizedBox(width: 8),
                _WarehouseFilterChip(
                  label: localeCubit.translate('warehouse_movement_expense'),
                  count: expenseCount,
                  selected: _directionFilter == 'expense',
                  accentColor: colors.accentRed,
                  onTap: () => setState(() => _directionFilter = 'expense'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (filtered.isEmpty)
            LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    TablerIcons.arrows_exchange,
                    size: LedgerIconSize.empty,
                    color: colors.textTooltip,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    localeCubit.translate('warehouse_empty_movements'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else
            ...filtered.map(
              (m) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _buildMovementItem(context, m, oCcy),
              ),
            ),
        ],
      ),
    );
  }
}

Widget _buildBatchesTab(
  BuildContext context,
  WarehouseLoaded state, {
  required bool canManage,
  bool embedded = false,
}) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final localeCubit = context.watch<LanguageCubit>();

  return RefreshIndicator(
    onRefresh: () async {
      final bloc = context.read<WarehouseBloc>();
      final prevNonce = bloc.state is WarehouseLoaded
          ? (bloc.state as WarehouseLoaded).refreshNonce
          : -1;
      final done = bloc.stream
          .firstWhere(
            (s) =>
                s is WarehouseError ||
                (s is WarehouseLoaded && s.refreshNonce != prevNonce),
          )
          .timeout(const Duration(seconds: 15), onTimeout: () => bloc.state);
      bloc.add(LoadBatchesRequested(expiringOnly: state.batchesExpiringOnly));
      await done;
    },
    child: ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16 + kLiquidNavClearance),
      children: [
        LedgerCard(
          borderRadius: 12,
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      localeCubit.translate(
                        'warehouse_batches_filter_expiring',
                      ),
                      style: textStyles.captionSans.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Switch.adaptive(
                    value: state.batchesExpiringOnly,
                    activeThumbColor: colors.brand,
                    onChanged: (v) {
                      context.read<WarehouseBloc>().add(
                        LoadBatchesRequested(expiringOnly: v),
                      );
                    },
                  ),
                ],
              ),
              if (embedded && canManage) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => _showAddBatchDialog(context),
                    icon: const Icon(TablerIcons.plus, size: LedgerIconSize.md),
                    label: Text(
                      localeCubit.translate('warehouse_add_batch_btn'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (state.batches.isEmpty)
          LedgerCard(
            borderRadius: 12,
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  TablerIcons.layers_linked,
                  size: LedgerIconSize.empty,
                  color: colors.textTooltip,
                ),
                const SizedBox(height: 8),
                Text(
                  localeCubit.translate('warehouse_empty_batches'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ...state.batches.map((batch) {
            final tone = batch.isExpired
                ? colors.accentRed
                : batch.isUrgent
                ? colors.accentAmber
                : colors.textSecondary;
            final riskLabel = batch.isExpired
                ? localeCubit.translate('warehouse_batch_expired')
                : batch.isUrgent
                ? localeCubit.translate('warehouse_batch_urgent')
                : (batch.daysLeft != null
                      ? localeCubit.translate(
                          'warehouse_batch_days_left',
                          params: {'days': '${batch.daysLeft}'},
                        )
                      : localeCubit.translate('warehouse_batch_no_expiry'));

            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: LedgerCard(
                borderRadius: 12,
                padding: const EdgeInsets.all(14),
                borderColor: batch.isExpired || batch.isUrgent
                    ? tone.withValues(alpha: 0.5)
                    : colors.border,
                onTap: canManage
                    ? () => _showEditBatchDialog(context, batch)
                    : null,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            batch.productName,
                            style: textStyles.bodySans.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tone.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            riskLabel,
                            style: textStyles.captionSans.copyWith(
                              color: tone,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      localeCubit.translate(
                        'warehouse_batch_qty',
                        params: {
                          'qty': formatLocalizedNumber(context, batch.qty),
                          'unit': batch.unit ?? '',
                        },
                      ),
                      style: textStyles.captionSans.copyWith(
                        color: colors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    if (batch.expiryDate != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        localeCubit.translate(
                          'warehouse_batch_expiry',
                          params: {
                            'date': formatLocalizedDateTime(
                              context,
                              batch.expiryDate!,
                              style: LocalizedDateTimeStyle.date,
                            ),
                          },
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: tone,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                    if (batch.code != null && batch.code!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        localeCubit.translate(
                          'warehouse_batch_code',
                          params: {'code': batch.code},
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textTooltip,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    ),
  );
}

final _aiBoldRegex = RegExp(r'\*\*(.+?)\*\*');
final _aiHeadingRegex = RegExp(r'^#{1,6}\s*', multiLine: true);
final _aiBulletRegex = RegExp(r'^\s*[-*]\s+', multiLine: true);

/// Strip markdown markers from AI summary (web AnalysisTab parity).
String _plainAiText(String md) {
  return md
      .replaceAllMapped(_aiBoldRegex, (m) => m[1] ?? '')
      .replaceAll(_aiHeadingRegex, '')
      .replaceAll(_aiBulletRegex, '• ')
      .trim();
}

Widget _buildAnalysisTab(BuildContext context, WarehouseLoaded state) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();
  final oCcy = localizedDecimalFormat(context);
  final analysis = state.stockAnalysis;

  return RefreshIndicator(
    onRefresh: () async {
      final bloc = context.read<WarehouseBloc>();
      final done = bloc.stream
          .firstWhere(
            (s) =>
                s is WarehouseError ||
                (s is WarehouseLoaded && !s.isAnalysisLoading),
          )
          .timeout(const Duration(seconds: 95), onTimeout: () => bloc.state);
      bloc.add(const RunStockAnalysisRequested());
      await done;
    },
    child: ListView(
      primary: false,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16 + kLiquidNavClearance),
      children: [
        LedgerCard(
          borderRadius: 12,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    TablerIcons.chart_bar,
                    size: LedgerIconSize.lg,
                    color: colors.brand,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      language.translate('warehouse_analysis_title'),
                      style: textStyles.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 15.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                language.translate('warehouse_analysis_subtitle'),
                style: textStyles.captionSans.copyWith(
                  color: colors.textSecondary,
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: state.isAnalysisLoading
                    ? null
                    : () => context.read<WarehouseBloc>().add(
                        const RunStockAnalysisRequested(),
                      ),
                icon: state.isAnalysisLoading
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.surface,
                        ),
                      )
                    : const Icon(TablerIcons.refresh, size: LedgerIconSize.md),
                label: Text(
                  language.translate(
                    analysis == null
                        ? 'warehouse_analysis_run'
                        : 'warehouse_analysis_rerun',
                  ),
                ),
              ),
              if (analysis == null && !state.isAnalysisLoading) ...[
                const SizedBox(height: 10),
                Text(
                  language.translate('warehouse_analysis_idle'),
                  style: textStyles.captionSans.copyWith(
                    color: colors.textTooltip,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (state.isAnalysisLoading) ...[
          const SizedBox(height: 16),
          const LedgerShimmer(child: LedgerTextBlockShimmer()),
        ],
        if (state.analysisError != null) ...[
          const SizedBox(height: 12),
          Text(
            language.resolveMessage(state.analysisError!),
            style: textStyles.captionSans.copyWith(
              color: colors.accentRed,
              fontSize: 13,
            ),
          ),
        ],
        if (analysis != null) ...[
          const SizedBox(height: 16),
          LedgerPairRow(
            gap: 10,
            left: LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate('warehouse_analysis_stat_items'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${analysis.totalItems}',
                      style: textStyles.h2Sans.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            right: LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate('warehouse_analysis_stat_zero'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${analysis.zeroItems}',
                      style: textStyles.h2Sans.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 20,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          LedgerPairRow(
            gap: 10,
            left: LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate('warehouse_analysis_stat_value'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      oCcy.format(analysis.stockValue),
                      style: textStyles.bodyMono.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.brand,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            right: LedgerCard(
              borderRadius: 12,
              padding: const EdgeInsets.all(14),
              borderColor: analysis.atRiskAmount > 0
                  ? colors.accentRed.withValues(alpha: 0.4)
                  : colors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate('warehouse_analysis_stat_risk'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      oCcy.format(analysis.atRiskAmount),
                      style: textStyles.bodyMono.copyWith(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        color: analysis.atRiskAmount > 0
                            ? colors.accentRed
                            : colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    language.translate(
                      'warehouse_analysis_stat_risk_hint',
                      params: {
                        'count': '${analysis.expiringCount}',
                        'expired': '${analysis.expiredCount}',
                      },
                    ),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textTooltip,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (analysis.summary.trim().isNotEmpty) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: colors.accentAmber.withValues(alpha: 0.45),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate('warehouse_analysis_summary_title'),
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _plainAiText(analysis.summary),
                    style: textStyles.captionSans.copyWith(
                      fontSize: 13.5,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (analysis.lowStock.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              language.translate('warehouse_analysis_low_stock'),
              style: textStyles.bodySans.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 15.5,
              ),
            ),
            const SizedBox(height: 8),
            ...analysis.lowStock.map(
              (row) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          row.name,
                          style: textStyles.bodySans.copyWith(
                            fontWeight: FontWeight.w500,
                            fontSize: 14.5,
                          ),
                        ),
                      ),
                      Text(
                        '${formatLocalizedNumber(context, row.qty)} ${row.unit}',
                        style: textStyles.bodyMono.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (analysis.expiring.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              language.translate('warehouse_analysis_risk_title'),
              style: textStyles.bodySans.copyWith(
                fontWeight: FontWeight.w600,
                fontSize: 15.5,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              language.translate('warehouse_analysis_risk_subtitle'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 8),
            ...analysis.expiring.map((row) {
              final tone = row.expired ? colors.accentRed : colors.accentAmber;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: tone.withValues(alpha: 0.35)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.productName,
                              style: textStyles.bodySans.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: tone.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              row.expired
                                  ? language.translate(
                                      'warehouse_batch_expired',
                                    )
                                  : language.translate(
                                      'warehouse_batch_days_left',
                                      params: {'days': '${row.daysLeft}'},
                                    ),
                              style: textStyles.captionSans.copyWith(
                                color: tone,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        language.translate(
                          'warehouse_batch_qty',
                          params: {
                            'qty': formatLocalizedNumber(context, row.qty),
                            'unit': row.unit,
                          },
                        ),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                      if (row.expiryDate != null)
                        Text(
                          language.translate(
                            'warehouse_batch_expiry',
                            params: {
                              'date': formatLocalizedDateTime(
                                context,
                                row.expiryDate!,
                                style: LocalizedDateTimeStyle.date,
                              ),
                            },
                          ),
                          style: textStyles.captionSans.copyWith(
                            color: tone,
                            fontWeight: FontWeight.w600,
                            fontSize: 12.5,
                          ),
                        ),
                      const SizedBox(height: 2),
                      Text(
                        language.translate(
                          'warehouse_analysis_at_risk_amount',
                          params: {'amount': oCcy.format(row.atRiskAmount)},
                        ),
                        style: textStyles.bodyMono.copyWith(
                          color: colors.accentRed,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          ],
        ],
      ],
    ),
  );
}

Future<void> _showEditBatchDialog(
  BuildContext context,
  WarehouseBatch batch,
) async {
  final language = context.read<LanguageCubit>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final bloc = context.read<WarehouseBloc>();
  final state = bloc.state;
  WarehouseProduct? product;
  if (state is WarehouseLoaded) {
    for (final p in state.products) {
      if (p.id == batch.productId) {
        product = p;
        break;
      }
    }
  }
  final oldPrice = product?.price ?? 0;
  final qtyController = TextEditingController(
    text: formatLocalizedNumber(context, batch.qty),
  );
  final codeController = TextEditingController(text: batch.code ?? '');
  final noteController = TextEditingController(text: batch.note ?? '');
  final percentCtrl = TextEditingController(
    text: (batch.suggestedDiscount != null && batch.suggestedDiscount! > 0)
        ? '${batch.suggestedDiscount}'
        : '',
  );
  DateTime? expiry = batch.expiryDate;
  String? discountError;

  await LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_edit_batch_title'),
    disposables: [qtyController, codeController, noteController, percentCtrl],
    builder: (sheetContext, setSheetState) {
      final parsed = parseLocalizedNumber(sheetContext, percentCtrl.text);
      final valid = parsed != null && parsed >= 1 && parsed <= 90;
      final newPrice = valid ? (oldPrice * (100 - parsed) / 100) : oldPrice;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: qtyController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_qty_label'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: codeController,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_code_label'),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: sheetContext,
                initialDate: expiry ?? DateTime.now(),
                firstDate: DateTime.now().subtract(const Duration(days: 3650)),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (picked != null && sheetContext.mounted) {
                setSheetState(() => expiry = picked);
              }
            },
            icon: const Icon(TablerIcons.calendar, size: 18),
            label: Text(
              expiry == null
                  ? language.translate('warehouse_batch_pick_expiry')
                  : formatLocalizedDateTime(
                      sheetContext,
                      expiry!,
                      style: LocalizedDateTimeStyle.date,
                    ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: noteController,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_note_label'),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            language.translate('warehouse_discount_hint'),
            style: textStyles.captionSans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: percentCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: textStyles.bodyMono,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_discount_percent'),
            ),
            onChanged: (_) => setSheetState(() => discountError = null),
          ),
          const SizedBox(height: 8),
          Text(
            language.translate(
              'warehouse_discount_preview',
              params: {
                'old': formatLocalizedNumber(sheetContext, oldPrice),
                'new': formatLocalizedNumber(sheetContext, newPrice),
              },
            ),
            style: textStyles.captionSans,
          ),
          if (discountError != null) ...[
            const SizedBox(height: 8),
            Text(
              discountError!,
              style: textStyles.captionSans.copyWith(color: colors.accentRed),
            ),
          ],
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: OutlinedButton.icon(
              onPressed: () {
                final percent = parseLocalizedNumber(
                  sheetContext,
                  percentCtrl.text,
                );
                if (percent == null || percent < 1 || percent > 90) {
                  setSheetState(() {
                    discountError = language.translate(
                      'warehouse_discount_err_percent',
                    );
                  });
                  return;
                }
                bloc.add(
                  ApplyBatchDiscountRequested(
                    batchId: batch.id,
                    percent: percent.round(),
                  ),
                );
                Navigator.of(sheetContext).pop();
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.accentAmber,
                side: BorderSide(
                  color: colors.accentAmber.withValues(alpha: 0.5),
                ),
              ),
              icon: const Icon(TablerIcons.tag, size: 18),
              label: Text(language.translate('warehouse_batch_discount_edit')),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: OutlinedButton.icon(
              onPressed: () async {
                final didDelete = await _confirmDeleteBatch(
                  sheetContext,
                  batch,
                  bloc: bloc,
                );
                if (didDelete == true && sheetContext.mounted) {
                  Navigator.pop(sheetContext);
                }
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.accentRed,
                side: BorderSide(
                  color: colors.accentRed.withValues(alpha: 0.5),
                ),
              ),
              icon: const Icon(TablerIcons.trash, size: 18),
              label: Text(language.translate('common_delete')),
            ),
          ),
        ],
      );
    },
    footerBuilder: (sheetContext, setSheetState) {
      return ElevatedButton(
        onPressed: () {
          final qty = parseLocalizedNumber(sheetContext, qtyController.text);
          if (qty == null || qty < 0) return;
          bloc.add(
            UpdateBatchRequested(
              id: batch.id,
              qty: qty,
              expiryDate: expiry,
              code: codeController.text.trim(),
              note: noteController.text.trim(),
            ),
          );
          Navigator.of(sheetContext).pop();
        },
        child: Text(language.translate('common_save')),
      );
    },
  );
}

Future<void> _showAddBatchDialog(BuildContext context) async {
  final language = context.read<LanguageCubit>();
  final bloc = context.read<WarehouseBloc>();
  final state = bloc.state;
  if (state is! WarehouseLoaded || state.products.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(language.translate('warehouse_empty_products'))),
    );
    return;
  }

  String? productId = state.products.first.id;
  final qtyController = TextEditingController();
  final codeController = TextEditingController();
  final noteController = TextEditingController();
  DateTime? expiry;

  await LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_add_batch_title'),
    disposables: [qtyController, codeController, noteController],
    builder: (sheetContext, setSheetState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ExpansibleWidget<String>.selection(
            title: Text(language.translate('warehouse_batch_product')),
            items: state.products.map((p) => p.id).toList(),
            selectedValue: productId,
            itemLabelBuilder: (id) {
              final p = state.products.firstWhere((e) => e.id == id);
              return p.name;
            },
            onSelected: (id) => setSheetState(() => productId = id),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: qtyController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_qty_label'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: codeController,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_code_label'),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final picked = await showDatePicker(
                context: sheetContext,
                initialDate:
                    expiry ?? DateTime.now().add(const Duration(days: 30)),
                firstDate: DateTime.now().subtract(const Duration(days: 1)),
                lastDate: DateTime.now().add(const Duration(days: 3650)),
              );
              if (picked != null && sheetContext.mounted) {
                setSheetState(() => expiry = picked);
              }
            },
            icon: const Icon(TablerIcons.calendar, size: 18),
            label: Text(
              expiry == null
                  ? language.translate('warehouse_batch_pick_expiry')
                  : formatLocalizedDateTime(
                      sheetContext,
                      expiry!,
                      style: LocalizedDateTimeStyle.date,
                    ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: noteController,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_batch_note_label'),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: () {
              final qty = parseLocalizedNumber(
                sheetContext,
                qtyController.text,
              );
              if (productId == null || qty == null || qty <= 0) return;
              bloc.add(
                CreateBatchRequested(
                  productId: productId!,
                  qty: qty,
                  expiryDate: expiry,
                  code: codeController.text.trim().isEmpty
                      ? null
                      : codeController.text.trim(),
                  note: noteController.text.trim().isEmpty
                      ? null
                      : noteController.text.trim(),
                ),
              );
              Navigator.of(sheetContext).pop();
            },
            child: Text(language.translate('common_save')),
          ),
        ],
      );
    },
  );
}

Future<void> _showAddProductDialog(BuildContext context) async {
  final language = context.read<LanguageCubit>();
  final warehouseBloc = context.read<WarehouseBloc>();
  final warehouseRepo = context.read<WarehouseRepository>();
  var categories = <ProductCategory>[];
  String? categoryId;
  String? imageUrl;

  try {
    categories = await warehouseRepo.getCategories();
  } catch (e, st) {
    // Category is optional; the product form still saves without it.
    AppErrorReporter.reportOptional(e, st, context: 'warehouse_categories');
  }
  if (!context.mounted) return;

  final nameController = TextEditingController();
  final barcodeController = TextEditingController();
  final skuController = TextEditingController();
  final nameFocus = FocusNode();
  final barcodeFocus = FocusNode();
  final skuFocus = FocusNode();
  final unitFocus = FocusNode();
  final priceFocus = FocusNode();
  final costFocus = FocusNode();
  final stockFocus = FocusNode();
  final minStockFocus = FocusNode();
  final categoryNameFocus = FocusNode();
  final unitController = TextEditingController(
    text: language.translate('warehouse_unit_pieces_short'),
  );
  final priceController = TextEditingController();
  final costController = TextEditingController();
  final stockController = TextEditingController(text: '0');
  final minStockController = TextEditingController();
  final categoryNameController = TextEditingController();

  await LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_add_product_title'),
    disposables: [
      nameController,
      barcodeController,
      skuController,
      unitController,
      priceController,
      costController,
      stockController,
      minStockController,
      categoryNameController,
      nameFocus,
      barcodeFocus,
      skuFocus,
      unitFocus,
      priceFocus,
      costFocus,
      stockFocus,
      minStockFocus,
      categoryNameFocus,
    ],
    builder: (sheetContext, setSheetState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgerScanCapture(
            barcode: barcodeController,
            barcodeFocus: barcodeFocus,
            name: nameController,
            nameFocus: nameFocus,
            anywhere: true,
            focusBarcodeOnStart: true,
            fields: [
              ScanField(barcodeFocus, barcodeController),
              ScanField(nameFocus, nameController),
              ScanField(skuFocus, skuController),
              ScanField(unitFocus, unitController),
              ScanField(priceFocus, priceController),
              ScanField(costFocus, costController),
              ScanField(stockFocus, stockController),
              ScanField(minStockFocus, minStockController),
              ScanField(categoryNameFocus, categoryNameController),
            ],
          ),
          TextField(
            controller: barcodeController,
            focusNode: barcodeFocus,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_barcode_label'),
              suffixIcon: IconButton(
                tooltip: language.translate('scan_barcode_title'),
                onPressed: () async {
                  final code = await LedgerBarcodeScanner.open(sheetContext);
                  if (code == null || code.isEmpty || !sheetContext.mounted) {
                    return;
                  }
                  barcodeController.text = code;
                  nameFocus.requestFocus();
                },
                icon: Icon(
                  TablerIcons.barcode,
                  color: sheetContext.colors.brand,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: nameController,
            focusNode: nameFocus,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_product_name'),
            ),
          ),
          const SizedBox(height: 12),
          _CategoryEditor(
            categories: categories,
            categoryId: categoryId,
            nameController: categoryNameController,
            nameFocus: categoryNameFocus,
            onChanged: (next, id) => setSheetState(() {
              categories = next;
              categoryId = id;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: skuController,
            focusNode: skuFocus,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_product_sku_label'),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: unitController,
                  focusNode: unitFocus,
                  decoration: InputDecoration(
                    labelText: language.translate('warehouse_unit_label'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: priceController,
                  focusNode: priceFocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: language.translate('warehouse_price_label'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: costController,
            focusNode: costFocus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: language.translate('warehouse_cost_price_label'),
              hintText: language.translate('warehouse_cost_price_hint'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: stockController,
            focusNode: stockFocus,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: language.translate('warehouse_initial_stock'),
            ),
          ),
          const SizedBox(height: 12),
          _MinStockPhoto(
            minStock: minStockController,
            minStockFocus: minStockFocus,
            imageUrl: imageUrl,
            onImage: (url) => setSheetState(() => imageUrl = url),
          ),
        ],
      );
    },
    footerBuilder: (sheetContext, setSheetState) {
      return ElevatedButton(
        onPressed: () {
          final name = nameController.text.trim();
          final price =
              parseLocalizedNumber(sheetContext, priceController.text) ?? 0.0;
          final cost = parseLocalizedNumber(sheetContext, costController.text);
          final stock =
              parseLocalizedNumber(sheetContext, stockController.text) ?? 0.0;

          if (name.isEmpty) return;
          final minStock = _readOptionalMinStock(
            sheetContext,
            minStockController,
          );
          if (minStock == null && minStockController.text.trim().isNotEmpty) {
            return;
          }

          warehouseBloc.add(
            CreateProductRequested(
              WarehouseProduct(
                id: '',
                name: name,
                sku: skuController.text.trim(),
                barcode: barcodeController.text.trim().isEmpty
                    ? null
                    : barcodeController.text.trim(),
                categoryId: categoryId,
                categoryName: categories
                    .where((c) => c.id == categoryId)
                    .map((c) => c.name)
                    .firstOrNull,
                minStock: minStock,
                imageUrl: imageUrl,
                unit: unitController.text.trim(),
                price: price,
                costPrice: cost,
                stockQty: stock,
              ),
            ),
          );
          Navigator.pop(sheetContext);
        },
        child: Text(language.translate('common_create')),
      );
    },
  );
}

Future<void> _showEditProductSheet(
  BuildContext context,
  WarehouseProduct product,
) async {
  final language = context.read<LanguageCubit>();
  final warehouseBloc = context.read<WarehouseBloc>();
  final warehouseRepo = context.read<WarehouseRepository>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final authState = context.read<AuthBloc>().state;
  final canManage =
      authState is AuthAuthenticated &&
      authState.role.canManage(AppCapability.warehouse);

  var categories = <ProductCategory>[];
  var categoryId = product.categoryId;
  var imageUrl = product.imageUrl;

  try {
    categories = await warehouseRepo.getCategories();
  } catch (e, st) {
    // Category is optional; the product form still saves without it.
    AppErrorReporter.reportOptional(e, st, context: 'warehouse_categories');
  }
  if (!context.mounted) return;

  final nameController = TextEditingController(text: product.name);
  final barcodeController = TextEditingController(text: product.barcode ?? '');
  final skuController = TextEditingController(text: product.sku ?? '');
  final nameFocus = FocusNode();
  final barcodeFocus = FocusNode();
  final unitController = TextEditingController(text: product.unit);
  final priceController = TextEditingController(
    text: formatLocalizedNumber(context, product.price),
  );
  final costController = TextEditingController(
    text: product.costPrice == null
        ? ''
        : formatLocalizedNumber(context, product.costPrice!),
  );
  final minStockController = TextEditingController(
    text: product.minStock == null
        ? ''
        : formatLocalizedNumber(context, product.minStock!),
  );
  final categoryNameController = TextEditingController();
  final minStockFocus = FocusNode();
  final categoryNameFocus = FocusNode();

  await LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_edit_product_title'),
    disposables: [
      nameController,
      barcodeController,
      skuController,
      unitController,
      priceController,
      costController,
      nameFocus,
      barcodeFocus,
      minStockController,
      categoryNameController,
      minStockFocus,
      categoryNameFocus,
    ],
    builder: (sheetContext, setSheetState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LedgerScanCapture(
            barcode: barcodeController,
            barcodeFocus: barcodeFocus,
            name: nameController,
            nameFocus: nameFocus,
            anywhere: false,
            fields: [
              ScanField(barcodeFocus, barcodeController),
              ScanField(nameFocus, nameController),
              ScanField(minStockFocus, minStockController),
              ScanField(categoryNameFocus, categoryNameController),
            ],
          ),
          TextField(
            controller: barcodeController,
            focusNode: barcodeFocus,
            textInputAction: TextInputAction.next,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_barcode_label'),
              suffixIcon: IconButton(
                tooltip: language.translate('scan_barcode_title'),
                onPressed: () async {
                  final code = await LedgerBarcodeScanner.open(sheetContext);
                  if (code == null || code.isEmpty || !sheetContext.mounted) {
                    return;
                  }
                  barcodeController.text = code;
                  nameFocus.requestFocus();
                },
                icon: Icon(
                  TablerIcons.barcode,
                  color: sheetContext.colors.brand,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: nameController,
            focusNode: nameFocus,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_product_name'),
            ),
          ),
          const SizedBox(height: 12),
          _CategoryEditor(
            categories: categories,
            categoryId: categoryId,
            selectedName: product.categoryName,
            nameController: categoryNameController,
            nameFocus: categoryNameFocus,
            onChanged: (next, id) => setSheetState(() {
              categories = next;
              categoryId = id;
            }),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: skuController,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_sku'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: unitController,
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_unit'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: priceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_price'),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: costController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: textStyles.bodySans,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_cost_price_label'),
              hintText: language.translate('warehouse_cost_price_hint'),
            ),
          ),
          const SizedBox(height: 12),
          _MinStockPhoto(
            minStock: minStockController,
            minStockFocus: minStockFocus,
            imageUrl: imageUrl,
            onImage: (url) => setSheetState(() => imageUrl = url),
          ),
          const SizedBox(height: 20),
          if (canManage &&
              (product.barcode == null || product.barcode!.isEmpty)) ...[
            SizedBox(
              width: double.infinity,
              height: kLedgerModalButtonHeight,
              child: OutlinedButton.icon(
                onPressed: () {
                  warehouseBloc.add(
                    AssignProductBarcodeRequested(productId: product.id),
                  );
                  Navigator.pop(sheetContext);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.brand,
                  side: BorderSide(color: colors.border),
                ),
                icon: const Icon(TablerIcons.barcode, size: 18),
                label: Text(language.translate('warehouse_assign_barcode')),
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (canManage) ...[
            SizedBox(
              width: double.infinity,
              height: kLedgerModalButtonHeight,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final didZeroOut = await _confirmZeroOut(
                    sheetContext,
                    product,
                    bloc: warehouseBloc,
                  );
                  if (didZeroOut == true && sheetContext.mounted) {
                    Navigator.pop(sheetContext);
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.accentAmber,
                  side: BorderSide(
                    color: colors.accentAmber.withValues(alpha: 0.5),
                  ),
                ),
                icon: const Icon(TablerIcons.circle_off, size: 18),
                label: Text(language.translate('warehouse_zero_out')),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: kLedgerModalButtonHeight,
              child: OutlinedButton.icon(
                onPressed: () async {
                  final didDelete = await _confirmDeleteProduct(
                    sheetContext,
                    product,
                    bloc: warehouseBloc,
                  );
                  if (didDelete == true && sheetContext.mounted) {
                    Navigator.pop(sheetContext);
                  }
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: colors.accentRed,
                  side: BorderSide(
                    color: colors.accentRed.withValues(alpha: 0.5),
                  ),
                ),
                icon: const Icon(TablerIcons.trash, size: 18),
                label: Text(language.translate('common_delete')),
              ),
            ),
          ],
        ],
      );
    },
    footerBuilder: (sheetContext, setSheetState) {
      return ElevatedButton(
        onPressed: () {
          final name = nameController.text.trim();
          if (name.isEmpty) return;
          final price =
              parseLocalizedNumber(sheetContext, priceController.text.trim()) ??
              product.price;
          final minStock = _readOptionalMinStock(
            sheetContext,
            minStockController,
          );
          if (minStock == null && minStockController.text.trim().isNotEmpty) {
            return;
          }
          final categoryName = categories
              .where((c) => c.id == categoryId)
              .map((c) => c.name)
              .firstOrNull;
          warehouseBloc.add(
            UpdateProductRequested(
              product.copyWith(
                name: name,
                sku: skuController.text.trim().isEmpty
                    ? null
                    : skuController.text.trim(),
                barcode: barcodeController.text.trim().isEmpty
                    ? null
                    : barcodeController.text.trim(),
                clearBarcode: barcodeController.text.trim().isEmpty,
                categoryId: categoryId,
                categoryName: categoryName ?? product.categoryName,
                clearCategory: categoryId == null,
                minStock: minStock,
                clearMinStock: minStock == null,
                imageUrl: imageUrl,
                clearImage: imageUrl == null || imageUrl!.isEmpty,
                unit: unitController.text.trim().isEmpty
                    ? product.unit
                    : unitController.text.trim(),
                price: price,
                costPrice: parseLocalizedNumber(
                  sheetContext,
                  costController.text,
                ),
              ),
            ),
          );
          Navigator.pop(sheetContext);
        },
        child: Text(language.translate('common_save')),
      );
    },
  );
}

Future<bool?> _confirmDeleteProduct(
  BuildContext context,
  WarehouseProduct product, {
  WarehouseBloc? bloc,
}) async {
  final language = context.read<LanguageCubit>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final targetBloc = bloc ?? context.read<WarehouseBloc>();

  return LedgerBottomSheet.show<bool>(
    context: context,
    title: language.translate('warehouse_delete_title'),
    builder: (ctx, _) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            language.translate(
              'warehouse_delete_msg',
              params: {'name': product.name},
            ),
            style: textStyles.bodySans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              onPressed: () {
                targetBloc.add(DeleteProductRequested(product.id));
                Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentRed,
                foregroundColor: colors.surface,
              ),
              child: Text(
                language.translate('common_delete'),
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w500,
                  color: colors.surface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                language.translate('common_cancel'),
                style: textStyles.bodySans,
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<bool?> _confirmDeleteBatch(
  BuildContext context,
  WarehouseBatch batch, {
  WarehouseBloc? bloc,
}) async {
  final language = context.read<LanguageCubit>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final targetBloc = bloc ?? context.read<WarehouseBloc>();

  return LedgerBottomSheet.show<bool>(
    context: context,
    title: language.translate('warehouse_delete_batch_title'),
    builder: (ctx, _) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            language.translate(
              'warehouse_delete_batch_msg',
              params: {
                'product': batch.productName,
                'qty': formatLocalizedNumber(ctx, batch.qty),
              },
            ),
            style: textStyles.bodySans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              onPressed: () {
                targetBloc.add(DeleteBatchRequested(batch.id));
                Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentRed,
                foregroundColor: colors.surface,
              ),
              child: Text(
                language.translate('common_delete'),
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w500,
                  color: colors.surface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                language.translate('common_cancel'),
                style: textStyles.bodySans,
              ),
            ),
          ),
        ],
      );
    },
  );
}

Future<bool?> _confirmZeroOut(
  BuildContext context,
  WarehouseProduct product, {
  WarehouseBloc? bloc,
}) async {
  final language = context.read<LanguageCubit>();
  final colors = context.colors;
  final textStyles = context.textStyles;
  final targetBloc = bloc ?? context.read<WarehouseBloc>();

  return LedgerBottomSheet.show<bool>(
    context: context,
    title: language.translate('warehouse_zero_out_title'),
    builder: (ctx, _) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            language.translate(
              'warehouse_zero_out_msg',
              params: {'name': product.name},
            ),
            style: textStyles.bodySans.copyWith(color: colors.textSecondary),
          ),
          const SizedBox(height: 24),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              onPressed: () {
                targetBloc.add(ZeroOutProductRequested(product.id));
                Navigator.pop(ctx, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.accentAmber,
                foregroundColor: colors.surface,
              ),
              child: Text(
                language.translate('warehouse_zero_out'),
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w500,
                  color: colors.surface,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            height: kLedgerModalButtonHeight,
            child: OutlinedButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                language.translate('common_cancel'),
                style: textStyles.bodySans,
              ),
            ),
          ),
        ],
      );
    },
  );
}

Widget _buildMovementTypeButton(
  BuildContext context,
  String label,
  String type,
  Color activeColor,
  String currentType,
  ValueChanged<String> onChanged,
) {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final isSelected = currentType == type;

  return GestureDetector(
    onTap: () => onChanged(type),
    child: Container(
      height: 48,
      decoration: BoxDecoration(
        color: isSelected ? activeColor.withValues(alpha: 0.1) : colors.surface,
        border: Border.all(
          color: isSelected ? activeColor : colors.border,
          width: isSelected ? 1.5 : 1.0,
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      alignment: Alignment.center,
      child: Text(
        label,
        style: textStyles.captionSans.copyWith(
          color: isSelected ? activeColor : colors.textSecondary,
          fontWeight: isSelected ? FontWeight.w500 : FontWeight.w400,
        ),
      ),
    ),
  );
}

Future<void> _showAddMovementDialog(BuildContext context) async {
  final colors = context.colors;
  final textStyles = context.textStyles;
  final language = context.read<LanguageCubit>();
  final warehouseBloc = context.read<WarehouseBloc>();
  final state = warehouseBloc.state;
  if (state is! WarehouseLoaded) return;

  String productOptionLabel(WarehouseProduct product) {
    return language.translate(
      'warehouse_product_with_stock',
      params: {
        'name': language.translateMessage(product.name),
        'stock': formatLocalizedNumber(context, product.stockQty),
      },
    );
  }

  WarehouseProduct? selectedProduct = state.products.isNotEmpty
      ? state.products.first
      : null;
  String direction = 'income';
  final qtyController = TextEditingController();
  final amountController = TextEditingController();
  final noteController = TextEditingController();

  await LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_movement_title'),
    disposables: [qtyController, amountController, noteController],
    builder: (context, setSheetState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Переключатель направления движения
          Row(
            children: [
              Expanded(
                child: _buildMovementTypeButton(
                  context,
                  language.translate('warehouse_movement_purchase'),
                  'income',
                  colors.accentGreen,
                  direction,
                  (val) {
                    setSheetState(() {
                      direction = val;
                    });
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildMovementTypeButton(
                  context,
                  language.translate('warehouse_movement_sale'),
                  'expense',
                  colors.accentRed,
                  direction,
                  (val) {
                    setSheetState(() {
                      direction = val;
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Товар
          Text(
            language.translate('warehouse_product'),
            style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 8),
          ExpansibleWidget<WarehouseProduct?>.selection(
            cardPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            title: Text(
              selectedProduct == null
                  ? language.translate('warehouse_select_product')
                  : productOptionLabel(selectedProduct!),
              style: textStyles.bodySans,
            ),
            items: state.products,
            selectedValue: selectedProduct,
            itemLabelBuilder: (p) => p == null ? '' : productOptionLabel(p),
            onSelected: (p) {
              setSheetState(() {
                selectedProduct = p;
              });
            },
          ),
          const SizedBox(height: 16),

          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: qtyController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: language.translate('warehouse_quantity_label'),
                    hintText: language.translate('warehouse_quantity_hint'),
                  ),
                  onChanged: (val) {
                    final qty = parseLocalizedNumber(context, val) ?? 0.0;
                    final price = selectedProduct?.price ?? 0.0;
                    amountController.text = formatLocalizedNumber(
                      context,
                      qty * price,
                      minimumFractionDigits: 2,
                      maximumFractionDigits: 2,
                      useGrouping: false,
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: language.translate(
                      'warehouse_optional_amount_label',
                    ),
                    hintText: language.translate('warehouse_amount_hint'),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: noteController,
            decoration: InputDecoration(
              labelText: language.translate('warehouse_note_label'),
              hintText: language.translate('warehouse_note_hint'),
            ),
          ),
        ],
      );
    },
    footerBuilder: (context, setSheetState) {
      return ElevatedButton(
        onPressed: () {
          final qty = parseLocalizedNumber(context, qtyController.text) ?? 0.0;
          final amount =
              parseLocalizedNumber(context, amountController.text) ?? 0.0;
          final prodId = selectedProduct?.id;

          if (qty <= 0 || prodId == null) return;

          warehouseBloc.add(
            CreateMovementRequested(
              productId: prodId,
              direction: direction,
              qty: qty,
              amount: amount,
              note: noteController.text.trim(),
            ),
          );
          Navigator.pop(context);
        },
        child: Text(language.translate('warehouse_record')),
      );
    },
  );
}

void _showPrintLabelsBottomSheet(
  BuildContext context,
  List<WarehouseProduct> products,
) {
  final language = context.read<LanguageCubit>();
  final warehouseBloc = context.read<WarehouseBloc>();
  final colors = context.colors;
  final textStyles = context.textStyles;

  String sheetFormat = 'a4'; // 'a4' or 'label'
  int copies = 1;
  WarehouseProduct? selectedProduct; // null = all products

  LedgerBottomSheet.show(
    context: context,
    title: language.translate('warehouse_print_labels_title'),
    builder: (context, setSheetState) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            language.translate('warehouse_print_format_label'),
            style: textStyles.captionSans.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ChoiceChip(
                  label: Text(
                    language.translate('warehouse_print_a4'),
                    style: textStyles.captionSans.copyWith(
                      fontWeight: sheetFormat == 'a4'
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  selected: sheetFormat == 'a4',
                  onSelected: (sel) {
                    if (sel) {
                      setSheetState(() => sheetFormat = 'a4');
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ChoiceChip(
                  label: Text(
                    language.translate('warehouse_print_label_58'),
                    style: textStyles.captionSans.copyWith(
                      fontWeight: sheetFormat == 'label'
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  selected: sheetFormat == 'label',
                  onSelected: (sel) {
                    if (sel) {
                      setSheetState(() => sheetFormat = 'label');
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            language.translate('warehouse_print_product_scope'),
            style: textStyles.captionSans.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          ExpansibleWidget<WarehouseProduct?>.selection(
            cardPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 4,
            ),
            title: Text(
              selectedProduct == null
                  ? language.translate(
                      'warehouse_all_products_with_count',
                      params: {'count': products.length},
                    )
                  : '${selectedProduct!.name} (${selectedProduct!.barcode ?? language.translate('warehouse_no_barcode')})',
              style: textStyles.bodySans,
            ),
            items: [null, ...products],
            selectedValue: selectedProduct,
            itemLabelBuilder: (p) => p == null
                ? language.translate(
                    'warehouse_all_products_with_count',
                    params: {'count': products.length},
                  )
                : '${p.name} (${p.barcode ?? language.translate('warehouse_no_barcode')})',
            onSelected: (p) {
              setSheetState(() {
                selectedProduct = p;
              });
            },
          ),
          const SizedBox(height: 16),
          Text(
            language.translate(
              'warehouse_copies_per_product',
              params: {'count': copies},
            ),
            style: textStyles.captionSans.copyWith(
              color: colors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [1, 2, 5, 10].map((c) {
              final isSel = copies == c;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(
                    '$c ${language.translate('warehouse_unit_pieces_short')}',
                  ),
                  selected: isSel,
                  onSelected: (sel) {
                    if (sel) setSheetState(() => copies = c);
                  },
                ),
              );
            }).toList(),
          ),
        ],
      );
    },
    footerBuilder: (context, setSheetState) {
      return ElevatedButton.icon(
        onPressed: () {
          final ids = selectedProduct != null
              ? [selectedProduct!.id]
              : products.map((p) => p.id).toList();
          if (ids.isEmpty) return;

          warehouseBloc.add(
            DownloadBarcodeLabelsPdfRequested(
              productIds: ids,
              sheet: sheetFormat,
              copies: copies,
            ),
          );
          Navigator.pop(context);
        },
        icon: const Icon(TablerIcons.printer, size: 18),
        label: Text(
          language.translate('warehouse_download_labels_pdf_btn'),
          style: textStyles.bodySans.copyWith(
            color: colors.onBrand,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    },
  );
}

double? _readOptionalMinStock(
  BuildContext context,
  TextEditingController controller,
) {
  final raw = controller.text.trim();
  if (raw.isEmpty) return null;
  final value = parseLocalizedNumber(context, raw);
  if (value == null || value < 0) return null;
  return value;
}

class _ProductThumb extends StatelessWidget {
  const _ProductThumb({required this.product});

  final WarehouseProduct product;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fallback = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.brand.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
      ),
      alignment: Alignment.center,
      child: Icon(TablerIcons.box, size: 22, color: colors.brand),
    );
    final url = product.imageUrl;
    if (url == null || url.isEmpty) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        ApiClient().mediaUrl(url),
        width: 44,
        height: 44,
        // Decode at display size instead of the full photo.
        cacheWidth: thumbCacheExtent(context, 44),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  const _CategoryEditor({
    required this.categories,
    required this.categoryId,
    required this.nameController,
    required this.nameFocus,
    required this.onChanged,
    this.selectedName,
  });

  final List<ProductCategory> categories;
  final String? categoryId;
  final String? selectedName;
  final TextEditingController nameController;
  final FocusNode nameFocus;
  final void Function(List<ProductCategory> categories, String? categoryId)
  onChanged;

  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  var _busy = false;

  Future<void> _add() async {
    final raw = widget.nameController.text.trim();
    if (raw.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final created = await context.read<WarehouseRepository>().createCategory(
        raw,
      );
      if (!mounted) return;
      widget.nameController.clear();
      widget.onChanged([...widget.categories, created], created.id);
    } catch (_) {
      if (!mounted) return;
      final language = context.read<LanguageCubit>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('warehouse_category_error'))),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final textStyles = context.textStyles;
    final selected = widget.categoryId == null
        ? language.translate('warehouse_category_none')
        : widget.categories
                  .where((c) => c.id == widget.categoryId)
                  .map((c) => c.name)
                  .firstOrNull ??
              widget.selectedName ??
              language.translate('warehouse_category_none');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          language.translate('warehouse_category'),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        ExpansibleWidget<String>.selection(
          cardPadding: EdgeInsets.zero,
          title: Text(selected, style: textStyles.bodySans),
          items: ['', ...widget.categories.map((c) => c.id)],
          selectedValue: widget.categoryId ?? '',
          itemLabelBuilder: (id) => id.isEmpty
              ? language.translate('warehouse_category_none')
              : widget.categories
                        .where((c) => c.id == id)
                        .map((c) => c.name)
                        .firstOrNull ??
                    id,
          onSelected: (id) =>
              widget.onChanged(widget.categories, id.isEmpty ? null : id),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: widget.nameController,
                focusNode: widget.nameFocus,
                decoration: InputDecoration(
                  labelText: widget.categories.isEmpty
                      ? language.translate('warehouse_category_empty')
                      : language.translate('warehouse_category_add'),
                ),
                onSubmitted: (_) => _add(),
              ),
            ),
            IconButton(
              onPressed: _busy ? null : _add,
              icon: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(TablerIcons.plus, color: context.colors.brand),
            ),
          ],
        ),
      ],
    );
  }
}

class _MinStockPhoto extends StatefulWidget {
  const _MinStockPhoto({
    required this.minStock,
    required this.minStockFocus,
    required this.imageUrl,
    required this.onImage,
  });

  final TextEditingController minStock;
  final FocusNode minStockFocus;
  final String? imageUrl;
  final ValueChanged<String?> onImage;

  @override
  State<_MinStockPhoto> createState() => _MinStockPhotoState();
}

class _MinStockPhotoState extends State<_MinStockPhoto> {
  var _uploading = false;

  Future<void> _pick() async {
    if (_uploading) return;
    final picked = await FilePicker.platform.pickFiles(type: FileType.image);
    final pickedFile = picked?.files.firstOrNull;
    final path = pickedFile?.path;
    if (path == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final url = await context.read<WarehouseRepository>().uploadImage(
        path,
        pickedFile!.name,
      );
      if (!mounted) return;
      if (url.isNotEmpty) widget.onImage(url);
    } catch (_) {
      if (!mounted) return;
      final language = context.read<LanguageCubit>();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(language.translate('warehouse_photo_error'))),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    final textStyles = context.textStyles;
    final colors = context.colors;
    final imageUrl = widget.imageUrl;
    final hasImage = imageUrl != null && imageUrl.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: widget.minStock,
          focusNode: widget.minStockFocus,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: language.translate('warehouse_min_stock'),
            hintText: language.translate('warehouse_min_stock_hint'),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          language.translate('warehouse_photo'),
          style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w500),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: hasImage
                  ? Image.network(
                      ApiClient().mediaUrl(imageUrl),
                      width: 64,
                      height: 64,
                      cacheWidth: thumbCacheExtent(context, 64),
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _photoPlaceholder(context),
                    )
                  : _photoPlaceholder(context),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: _uploading ? null : _pick,
                    icon: _uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(TablerIcons.upload, size: 18),
                    label: Text(
                      hasImage
                          ? language.translate('warehouse_photo_replace')
                          : language.translate('warehouse_photo_upload'),
                    ),
                  ),
                  if (hasImage)
                    TextButton(
                      onPressed: () => widget.onImage(null),
                      child: Text(language.translate('common_delete')),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          language.translate('warehouse_photo_hint'),
          style: textStyles.captionSans.copyWith(color: colors.textSecondary),
        ),
      ],
    );
  }

  Widget _photoPlaceholder(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.border),
      ),
      alignment: Alignment.center,
      child: Icon(TablerIcons.photo, color: colors.textSecondary),
    );
  }
}
