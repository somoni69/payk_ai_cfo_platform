import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/user_facing_error.dart';
import '../domain/finance_model.dart';
import '../domain/finance_repository.dart';
import 'dashboard_event.dart';
import 'dashboard_state.dart';

class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  final FinanceRepository _repository;
  int _dataGeneration = 0;
  int _actionMessageNonce = 0;
  var _refreshingRates = false;
  var _reconcilingOneC = false;
  final Map<DashboardSection, int> _sectionGenerations = {};

  // Canonical TJS snapshots from the server so switching currencies
  // (TJS -> USD -> EUR -> TJS) is lossless and never compounds division.
  FinanceMetrics? _baseMetrics;
  List<CashFlowPoint>? _baseHistory;
  PnlReport? _basePnl;
  BreakEvenAnalysis? _baseBreakEven;
  AbcAnalysis? _baseAbc;
  PlanFactReport? _basePlanFact;
  AiInsightsReport? _baseAiInsights;

  bool get hasStartedLoad => _dataGeneration > 0;

  DashboardBloc(this._repository) : super(DashboardLoading()) {
    on<LoadDashboardData>(_onLoadDashboardData);
    on<LoadDashboardSection>(_onLoadDashboardSection);
    on<SetFinanceReportPeriod>(
      _onSetFinanceReportPeriod,
      transformer: restartable(),
    );
    on<SetPlanFactPeriod>(_onSetPlanFactPeriod, transformer: restartable());
    on<ChangeCurrency>(_onChangeCurrency, transformer: restartable());
    on<ChangeAbcDimension>(_onChangeAbcDimension, transformer: restartable());
    on<CreatePlanRequested>(_onCreatePlan, transformer: sequential());
    on<CreateAccountRequested>(_onCreateAccount, transformer: sequential());
    on<DeleteAccountRequested>(_onDeleteAccount, transformer: sequential());
    on<ZeroOutAccountRequested>(_onZeroOutAccount, transformer: sequential());
    on<RefreshRatesRequested>(_onRefreshRates);
    on<SaveOneCLinkRequested>(_onSaveOneCLink, transformer: sequential());
    on<RefreshOneCReconcileRequested>(_onRefreshOneCReconcile);
  }

  Future<void> _onLoadDashboardData(
    LoadDashboardData event,
    Emitter<DashboardState> emit,
  ) async {
    final generation = ++_dataGeneration;
    final currentLoaded = state is DashboardLoaded
        ? state as DashboardLoaded
        : null;

    if (event.clearCache) {
      _baseMetrics = null;
      _baseHistory = null;
      _basePnl = null;
      _baseBreakEven = null;
      _baseAbc = null;
      _basePlanFact = null;
      _baseAiInsights = null;
      for (final section in DashboardSection.values) {
        _sectionGenerations[section] = (_sectionGenerations[section] ?? 0) + 1;
      }
    }

    if (event.clearCache || currentLoaded == null) {
      emit(DashboardLoading());
    }

    try {
      final overview = await _repository.getOverview(
        forceRefresh: event.forceRefresh || event.clearCache,
      );
      if (generation != _dataGeneration) return;

      _baseMetrics = overview.metrics;
      _baseHistory = overview.history;

      // Merge into the latest state so a section that finished during this
      // request is not overwritten by the stale snapshot.
      final base = event.clearCache
          ? null
          : (state is DashboardLoaded
                ? state as DashboardLoaded
                : currentLoaded);
      final currency = base?.currency ?? 'TJS';
      final factor = base != null ? _rateFactor(base) : 1.0;
      final convertedMetrics = factor == 1.0
          ? overview.metrics
          : _convertMetricsWithFactor(overview.metrics, factor);
      final convertedHistory = factor == 1.0
          ? overview.history
          : _convertHistoryWithFactor(overview.history, factor);

      if (base != null) {
        emit(
          base.copyWith(
            metrics: convertedMetrics,
            history: convertedHistory,
            currency: currency,
            clearOverviewError: true,
            clearActionMessage: true,
          ),
        );
      } else {
        emit(
          DashboardLoaded(
            metrics: convertedMetrics,
            history: convertedHistory,
            currency: currency,
          ),
        );
      }
    } catch (e) {
      if (generation != _dataGeneration) return;
      final msg = userFacingError(e, fallback: ErrorKeys.loadFailed);
      final latest = event.clearCache
          ? null
          : (state is DashboardLoaded
                ? state as DashboardLoaded
                : currentLoaded);
      if (latest != null) {
        emit(latest.copyWith(overviewError: msg));
      } else {
        emit(DashboardError(msg));
      }
    }
  }

  Future<void> _onLoadDashboardSection(
    LoadDashboardSection event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final current = state as DashboardLoaded;

    if (!event.forceRefresh &&
        (_sectionLoading(current, event.section) ||
            _sectionHasData(current, event.section))) {
      return;
    }

    final generation = (_sectionGenerations[event.section] ?? 0) + 1;
    _sectionGenerations[event.section] = generation;

    final updatedLoading = Set<DashboardSection>.from(current.loadingSections)
      ..add(event.section);
    final updatedErrors = Map<DashboardSection, String>.from(
      current.sectionErrors,
    )..remove(event.section);

    emit(
      current.copyWith(
        loadingSections: updatedLoading,
        sectionErrors: updatedErrors,
      ),
    );

    try {
      final Object? result;
      switch (event.section) {
        case DashboardSection.pnl:
          result = await _repository.getPnlReport(
            dateFrom: current.reportDateFrom,
            dateTo: current.reportDateTo,
          );
        case DashboardSection.planFact:
          result = await _repository.getPlanFactReport(
            period: current.planPeriod,
          );
        case DashboardSection.breakEven:
          result = await _repository.getBreakEvenAnalysis(
            dateFrom: current.reportDateFrom,
            dateTo: current.reportDateTo,
          );
        case DashboardSection.abc:
          result = await _repository.getAbcAnalysis(
            AbcDimensions.toApi(
              current.abc?.dimension ?? AbcDimensions.category,
            ),
            dateFrom: current.reportDateFrom,
            dateTo: current.reportDateTo,
          );
        case DashboardSection.accountsRates:
          result = await Future.wait<Object>([
            _repository.getBankAccounts(),
            _repository.getExchangeRates(),
          ]);
        case DashboardSection.clients:
          result = await _repository.getClientAnalysis();
        case DashboardSection.aiInsights:
          result = await _repository.getAiInsights();
        case DashboardSection.onec:
          result = await Future.wait<Object>([
            _repository.getOneCReconcile(forceRefresh: event.forceRefresh),
            _repository.getOneCTargets(forceRefresh: event.forceRefresh),
          ]);
      }

      if (generation != _sectionGenerations[event.section]) return;
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      _storeBaseSectionResult(event.section, result);
      final updated = _withSectionResult(latest, event.section, result);
      final finishLoading = Set<DashboardSection>.from(updated.loadingSections)
        ..remove(event.section);
      emit(
        _applySectionCurrency(
          updated.copyWith(loadingSections: finishLoading),
          event.section,
        ),
      );
    } catch (e) {
      if (generation != _sectionGenerations[event.section]) return;
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      final finishLoading = Set<DashboardSection>.from(latest.loadingSections)
        ..remove(event.section);
      final finishErrors = Map<DashboardSection, String>.from(
        latest.sectionErrors,
      )..[event.section] = userFacingError(e, fallback: ErrorKeys.loadFailed);

      emit(
        latest.copyWith(
          loadingSections: finishLoading,
          sectionErrors: finishErrors,
        ),
      );
    }
  }

  DashboardLoaded _withSectionResult(
    DashboardLoaded state,
    DashboardSection section,
    Object? result,
  ) {
    return switch (section) {
      DashboardSection.pnl => state.copyWith(pnl: result as PnlReport),
      DashboardSection.planFact => state.copyWith(
        planFact: result as PlanFactReport,
      ),
      DashboardSection.breakEven => state.copyWith(
        breakEven: result as BreakEvenAnalysis,
      ),
      DashboardSection.abc => state.copyWith(abc: result as AbcAnalysis),
      DashboardSection.accountsRates => switch (result as List<Object>) {
        [
          final accounts as BankAccountsReport,
          final rates as ExchangeRatesReport,
        ] =>
          state.copyWith(bankAccounts: accounts, rates: rates),
        _ => state,
      },
      DashboardSection.clients => state.copyWith(
        clients: result as ClientAnalysisReport,
      ),
      DashboardSection.aiInsights => state.copyWith(
        aiInsights: result as AiInsightsReport,
      ),
      DashboardSection.onec => switch (result as List<Object>) {
        [
          final onec as OneCReconcileReport,
          final targets as List<OneCTarget>,
        ] =>
          state.copyWith(onec: onec, onecTargets: targets),
        _ => state,
      },
    };
  }

  Future<void> _onSetFinanceReportPeriod(
    SetFinanceReportPeriod event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final current = state as DashboardLoaded;
    final clearDates = event.dateFrom == null && event.dateTo == null;
    final reload = <DashboardSection>{
      if (current.pnl != null) DashboardSection.pnl,
      if (current.breakEven != null) DashboardSection.breakEven,
      if (current.abc != null) DashboardSection.abc,
    };
    emit(
      current.copyWith(
        clearReportDates: clearDates,
        reportDateFrom: event.dateFrom,
        reportDateTo: event.dateTo,
        loadingSections: Set<DashboardSection>.from(current.loadingSections)
          ..addAll(reload),
      ),
    );
    if (reload.isEmpty) return;

    try {
      final results = await Future.wait([
        if (reload.contains(DashboardSection.pnl))
          _repository.getPnlReport(
            dateFrom: event.dateFrom,
            dateTo: event.dateTo,
          ),
        if (reload.contains(DashboardSection.breakEven))
          _repository.getBreakEvenAnalysis(
            dateFrom: event.dateFrom,
            dateTo: event.dateTo,
          ),
        if (reload.contains(DashboardSection.abc))
          _repository.getAbcAnalysis(
            AbcDimensions.toApi(
              current.abc?.dimension ?? AbcDimensions.category,
            ),
            dateFrom: event.dateFrom,
            dateTo: event.dateTo,
          ),
      ]);
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      var i = 0;
      var next = latest;
      if (reload.contains(DashboardSection.pnl)) {
        final pnl = results[i++] as PnlReport;
        _basePnl = pnl;
        next = _applySectionCurrency(
          next.copyWith(pnl: pnl),
          DashboardSection.pnl,
        );
      }
      if (reload.contains(DashboardSection.breakEven)) {
        final breakEven = results[i++] as BreakEvenAnalysis;
        _baseBreakEven = breakEven;
        next = _applySectionCurrency(
          next.copyWith(breakEven: breakEven),
          DashboardSection.breakEven,
        );
      }
      if (reload.contains(DashboardSection.abc)) {
        final abc = results[i++] as AbcAnalysis;
        _baseAbc = abc;
        next = _applySectionCurrency(
          next.copyWith(abc: abc),
          DashboardSection.abc,
        );
      }
      emit(
        next.copyWith(
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..removeAll(reload),
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..removeAll(reload),
          sectionErrors: {
            ...latest.sectionErrors,
            for (final section in reload)
              section: userFacingError(e, fallback: ErrorKeys.loadFailed),
          },
        ),
      );
    }
  }

  Future<void> _onSetPlanFactPeriod(
    SetPlanFactPeriod event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final current = state as DashboardLoaded;
    emit(
      current.copyWith(
        planPeriod: event.period,
        loadingSections: Set<DashboardSection>.from(current.loadingSections)
          ..add(DashboardSection.planFact),
      ),
    );
    try {
      final report = await _repository.getPlanFactReport(period: event.period);
      if (state is! DashboardLoaded) return;
      _basePlanFact = report;
      final latest = state as DashboardLoaded;
      emit(
        _applySectionCurrency(
          latest.copyWith(
            planFact: report,
            loadingSections: Set<DashboardSection>.from(latest.loadingSections)
              ..remove(DashboardSection.planFact),
          ),
          DashboardSection.planFact,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..remove(DashboardSection.planFact),
          sectionErrors: {
            ...latest.sectionErrors,
            DashboardSection.planFact: userFacingError(
              e,
              fallback: ErrorKeys.loadFailed,
            ),
          },
        ),
      );
    }
  }

  Future<void> _onChangeCurrency(
    ChangeCurrency event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final current = state as DashboardLoaded;
    if (current.currency == event.currency) return;

    ExchangeRatesReport? rates = current.rates;
    double factor = 1.0;

    if (event.currency != 'TJS') {
      if (rates == null) {
        try {
          rates = await _repository.getExchangeRates();
        } catch (e) {
          if (state is! DashboardLoaded) return;
          final latest = state as DashboardLoaded;
          emit(latest.copyWith(overviewError: ErrorKeys.loadFailed));
          return;
        }
      }

      final rateRow = rates.rates.firstWhere(
        (r) => r.code == event.currency,
        orElse: () => RateRow(code: '', rate: 0, rateDate: DateTime(2000)),
      );

      if (rateRow.rate <= 0) {
        if (state is! DashboardLoaded) return;
        final latest = state as DashboardLoaded;
        emit(latest.copyWith(overviewError: ErrorKeys.loadFailed));
        return;
      }

      factor = 1.0 / rateRow.rate;
    }

    if (state is! DashboardLoaded) return;
    final latest = state as DashboardLoaded;
    if (latest.currency == event.currency) return;

    final baseMetrics = _baseMetrics ?? latest.metrics;
    final baseHistory = _baseHistory ?? latest.history;
    final basePnl = _basePnl ?? latest.pnl;
    final baseBreakEven = _baseBreakEven ?? latest.breakEven;
    final baseAbc = _baseAbc ?? latest.abc;
    final basePlanFact = _basePlanFact ?? latest.planFact;
    final baseAi = _baseAiInsights ?? latest.aiInsights;

    final convertedMetrics = factor == 1.0
        ? baseMetrics
        : _convertMetricsWithFactor(baseMetrics, factor);
    final convertedHistory = factor == 1.0
        ? baseHistory
        : _convertHistoryWithFactor(baseHistory, factor);
    final convertedPnl = basePnl == null
        ? null
        : (factor == 1.0 ? basePnl : _convertPnlWithFactor(basePnl, factor));
    final convertedBreakEven = baseBreakEven == null
        ? null
        : (factor == 1.0
              ? baseBreakEven
              : _convertBreakEvenWithFactor(baseBreakEven, factor));
    final convertedAbc = baseAbc == null
        ? null
        : (factor == 1.0 ? baseAbc : _convertAbcWithFactor(baseAbc, factor));
    final convertedPlanFact = basePlanFact == null
        ? null
        : (factor == 1.0
              ? basePlanFact
              : _convertPlanFactWithFactor(basePlanFact, factor));
    final convertedAi = baseAi == null
        ? null
        : (factor == 1.0
              ? baseAi
              : _convertAiInsightsWithFactor(baseAi, factor));

    emit(
      latest.copyWith(
        currency: event.currency,
        rates: rates,
        metrics: convertedMetrics,
        history: convertedHistory,
        pnl: convertedPnl,
        breakEven: convertedBreakEven,
        abc: convertedAbc,
        planFact: convertedPlanFact,
        aiInsights: convertedAi,
        clearOverviewError: true,
      ),
    );
  }

  Future<void> _onChangeAbcDimension(
    ChangeAbcDimension event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final current = state as DashboardLoaded;
    final dimension = AbcDimensions.toApi(event.dimension);
    final currentDimension = current.abc?.dimension;
    final alreadyShowing =
        currentDimension != null &&
        AbcDimensions.toApi(currentDimension) == dimension &&
        !current.loadingSections.contains(DashboardSection.abc);
    if (alreadyShowing) return;

    final loading = Set<DashboardSection>.from(current.loadingSections)
      ..add(DashboardSection.abc);
    final errors = Map<DashboardSection, String>.from(current.sectionErrors)
      ..remove(DashboardSection.abc);

    emit(
      current.copyWith(
        loadingSections: loading,
        sectionErrors: errors,
        abc: AbcAnalysis(dimension: dimension, rows: const [], total: 0),
      ),
    );

    try {
      final abc = await _repository.getAbcAnalysis(
        dimension,
        dateFrom: current.reportDateFrom,
        dateTo: current.reportDateTo,
      );
      if (state is! DashboardLoaded) return;
      _baseAbc = abc;
      final latest = state as DashboardLoaded;
      emit(
        _applySectionCurrency(
          latest.copyWith(
            abc: abc,
            loadingSections: Set<DashboardSection>.from(latest.loadingSections)
              ..remove(DashboardSection.abc),
          ),
          DashboardSection.abc,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      final updatedErrors =
          Map<DashboardSection, String>.from(latest.sectionErrors)
            ..[DashboardSection.abc] = userFacingError(
              e,
              fallback: ErrorKeys.loadFailed,
            );
      emit(
        latest.copyWith(
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..remove(DashboardSection.abc),
          sectionErrors: updatedErrors,
        ),
      );
    }
  }

  Future<void> _onCreatePlan(
    CreatePlanRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    final initialPeriod = (state as DashboardLoaded).planPeriod;
    try {
      await _repository.createPlan(
        period: event.period,
        category: event.category,
        type: event.type,
        plannedAmount: event.plannedAmount,
      );
      final refreshed = await _repository.getPlanFactReport(
        period: initialPeriod ?? event.period,
      );
      if (state is! DashboardLoaded) return;
      _basePlanFact = refreshed;
      final latest = state as DashboardLoaded;
      emit(
        _applySectionCurrency(
          latest.copyWith(
            planFact: refreshed,
            actionMessage: 'dashboard_plan_created',
            actionMessageNonce: ++_actionMessageNonce,
          ),
          DashboardSection.planFact,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    }
  }

  Future<void> _onCreateAccount(
    CreateAccountRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    try {
      await _repository.createAccount(
        name: event.name,
        bank: event.bank,
        number: event.number,
        currency: event.currency,
        balance: event.balance,
      );
      final refreshed = await _repository.getBankAccounts();
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          bankAccounts: refreshed,
          actionMessage: 'dashboard_account_created',
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    }
  }

  Future<void> _onDeleteAccount(
    DeleteAccountRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    try {
      await _repository.deleteAccount(event.id);
      final refreshed = await _repository.getBankAccounts();
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          bankAccounts: refreshed,
          actionMessage: 'dashboard_account_deleted',
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    }
  }

  Future<void> _onZeroOutAccount(
    ZeroOutAccountRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    try {
      await _repository.zeroOutAccount(event.id);
      final refreshed = await _repository.getBankAccounts();
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          bankAccounts: refreshed,
          actionMessage: 'dashboard_account_zeroed',
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    }
  }

  Future<void> _onRefreshRates(
    RefreshRatesRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded || _refreshingRates) return;
    _refreshingRates = true;
    try {
      await _repository.refreshRates();
      final rates = await _repository.getExchangeRates();
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(latest.copyWith(rates: rates));
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } finally {
      _refreshingRates = false;
    }
  }

  Future<void> _onSaveOneCLink(
    SaveOneCLinkRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded) return;
    try {
      await _repository.saveOneCLink(
        OneCLinkInput(
          onecName: event.onecName,
          kind: event.kind,
          targetId: event.targetId,
        ),
      );
      final refreshed = await Future.wait([
        _repository.getOneCReconcile(forceRefresh: true),
        _repository.getOneCTargets(forceRefresh: true),
      ]);
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          onec: refreshed[0] as OneCReconcileReport,
          onecTargets: refreshed[1] as List<OneCTarget>,
          actionMessage: 'dashboard_onec_link_saved',
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    }
  }

  Future<void> _onRefreshOneCReconcile(
    RefreshOneCReconcileRequested event,
    Emitter<DashboardState> emit,
  ) async {
    if (state is! DashboardLoaded || _reconcilingOneC) return;
    _reconcilingOneC = true;
    final current = state as DashboardLoaded;
    emit(
      current.copyWith(
        loadingSections: Set<DashboardSection>.from(current.loadingSections)
          ..add(DashboardSection.onec),
      ),
    );
    try {
      final refreshed = await Future.wait([
        _repository.getOneCReconcile(forceRefresh: true, day: event.day),
        _repository.getOneCTargets(forceRefresh: true),
      ]);
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          onec: refreshed[0] as OneCReconcileReport,
          onecTargets: refreshed[1] as List<OneCTarget>,
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..remove(DashboardSection.onec),
        ),
      );
    } catch (e) {
      if (state is! DashboardLoaded) return;
      final latest = state as DashboardLoaded;
      emit(
        latest.copyWith(
          loadingSections: Set<DashboardSection>.from(latest.loadingSections)
            ..remove(DashboardSection.onec),
          actionMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
          actionMessageNonce: ++_actionMessageNonce,
        ),
      );
    } finally {
      _reconcilingOneC = false;
    }
  }

  void _storeBaseSectionResult(DashboardSection section, Object? result) {
    switch (section) {
      case DashboardSection.pnl:
        _basePnl = result as PnlReport;
      case DashboardSection.planFact:
        _basePlanFact = result as PlanFactReport;
      case DashboardSection.breakEven:
        _baseBreakEven = result as BreakEvenAnalysis;
      case DashboardSection.abc:
        _baseAbc = result as AbcAnalysis;
      case DashboardSection.aiInsights:
        _baseAiInsights = result as AiInsightsReport;
      case DashboardSection.accountsRates:
      case DashboardSection.clients:
      case DashboardSection.onec:
        break;
    }
  }

  bool _sectionHasData(DashboardLoaded state, DashboardSection section) {
    return switch (section) {
      DashboardSection.pnl => state.pnl != null,
      DashboardSection.planFact => state.planFact != null,
      DashboardSection.breakEven => state.breakEven != null,
      DashboardSection.abc => state.abc != null,
      DashboardSection.accountsRates =>
        state.bankAccounts != null && state.rates != null,
      DashboardSection.clients => state.clients != null,
      DashboardSection.aiInsights => state.aiInsights != null,
      DashboardSection.onec => state.onec != null && state.onecTargets != null,
    };
  }

  bool _sectionLoading(DashboardLoaded state, DashboardSection section) {
    return state.loadingSections.contains(section);
  }

  double _rateFactor(DashboardLoaded state) {
    if (state.currency == 'TJS' || state.rates == null) return 1;
    for (final row in state.rates!.rates) {
      if (row.code == state.currency && row.rate > 0) {
        return 1.0 / row.rate;
      }
    }
    return 1;
  }

  DashboardLoaded _applySectionCurrency(
    DashboardLoaded state,
    DashboardSection section,
  ) {
    final factor = _rateFactor(state);
    if (factor == 1) return state;
    return switch (section) {
      DashboardSection.pnl when state.pnl != null => state.copyWith(
        pnl: _convertPnlWithFactor(state.pnl!, factor),
      ),
      DashboardSection.breakEven when state.breakEven != null => state.copyWith(
        breakEven: _convertBreakEvenWithFactor(state.breakEven!, factor),
      ),
      DashboardSection.abc when state.abc != null => state.copyWith(
        abc: _convertAbcWithFactor(state.abc!, factor),
      ),
      DashboardSection.planFact when state.planFact != null => state.copyWith(
        planFact: _convertPlanFactWithFactor(state.planFact!, factor),
      ),
      DashboardSection.aiInsights when state.aiInsights != null =>
        state.copyWith(
          aiInsights: _convertAiInsightsWithFactor(state.aiInsights!, factor),
        ),
      _ => state,
    };
  }

  AiInsightsReport _convertAiInsightsWithFactor(
    AiInsightsReport report,
    double factor,
  ) {
    return AiInsightsReport(
      revenue: report.revenue * factor,
      expenses: report.expenses * factor,
      balance: report.balance * factor,
      forecast: report.forecast,
      recommendations: report.recommendations,
    );
  }

  PnlReport _convertPnlWithFactor(PnlReport pnl, double factor) {
    return PnlReport(
      income: pnl.income
          .map(
            (r) => PnlRow(
              category: r.category,
              amount: r.amount * factor,
              share: r.share,
            ),
          )
          .toList(),
      expense: pnl.expense
          .map(
            (r) => PnlRow(
              category: r.category,
              amount: r.amount * factor,
              share: r.share,
            ),
          )
          .toList(),
      totalIncome: pnl.totalIncome * factor,
      totalExpense: pnl.totalExpense * factor,
      profit: pnl.profit * factor,
    );
  }

  BreakEvenAnalysis _convertBreakEvenWithFactor(
    BreakEvenAnalysis report,
    double factor,
  ) {
    return BreakEvenAnalysis(
      revenue: report.revenue * factor,
      fixedCosts: report.fixedCosts * factor,
      variableCosts: report.variableCosts * factor,
      variableRatio: report.variableRatio,
      breakEvenRevenue: report.breakEvenRevenue * factor,
      marginOfSafety: report.marginOfSafety,
    );
  }

  AbcAnalysis _convertAbcWithFactor(AbcAnalysis report, double factor) {
    return AbcAnalysis(
      dimension: report.dimension,
      rows: report.rows
          .map(
            (r) => AbcRow(
              name: r.name,
              turnover: r.turnover * factor,
              share: r.share,
              cumulative: r.cumulative,
              abcClass: r.abcClass,
            ),
          )
          .toList(),
      total: report.total * factor,
    );
  }

  PlanFactReport _convertPlanFactWithFactor(
    PlanFactReport report,
    double factor,
  ) {
    return PlanFactReport(
      period: report.period,
      rows: report.rows
          .map(
            (r) => PlanFactRow(
              category: r.category,
              type: r.type,
              planned: r.planned * factor,
              fact: r.fact * factor,
              deviation: r.deviation * factor,
              completion: r.completion,
            ),
          )
          .toList(),
      totalPlanned: report.totalPlanned * factor,
      totalFact: report.totalFact * factor,
    );
  }

  FinanceMetrics _convertMetricsWithFactor(
    FinanceMetrics metrics,
    double factor,
  ) {
    return FinanceMetrics(
      revenue: metrics.revenue * factor,
      expenses: metrics.expenses * factor,
      netProfit: metrics.netProfit * factor,
      cashBalance: metrics.cashBalance * factor,
      breakEvenPoint: metrics.breakEvenPoint != null
          ? metrics.breakEvenPoint! * factor
          : null,
      cashForecast: metrics.cashForecast != null
          ? metrics.cashForecast! * factor
          : null,
      cashBalanceDelta: metrics.cashBalanceDelta,
      revenueDelta: metrics.revenueDelta,
      expensesDelta: metrics.expensesDelta,
      netProfitDelta: metrics.netProfitDelta,
      cashForecastDelta: metrics.cashForecastDelta,
      operationsCount: metrics.operationsCount,
      avgCheck: metrics.avgCheck * factor,
      period: metrics.period,
    );
  }

  List<CashFlowPoint> _convertHistoryWithFactor(
    List<CashFlowPoint> history,
    double factor,
  ) {
    return history
        .map(
          (point) => CashFlowPoint(
            date: point.date,
            amount: point.amount * factor,
            income: point.income * factor,
            expense: point.expense * factor,
          ),
        )
        .toList();
  }
}
