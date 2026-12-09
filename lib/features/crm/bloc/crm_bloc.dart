import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/crm_models.dart';
import '../domain/crm_repository.dart';
import 'crm_event.dart';
import 'crm_state.dart';

/// Server collections a mutation can affect. Mutations refresh only what
/// they touch instead of re-fetching all nine CRM endpoints.
enum _CrmPart {
  clients,
  deals,
  stats,
  loyaltySummary,
  reactivation,
  churn,
  birthdays,
  pickClients,
  loyaltyTxns,
}

const _allCrmParts = {..._CrmPart.values};
const _clientParts = {
  _CrmPart.clients,
  _CrmPart.stats,
  _CrmPart.pickClients,
  _CrmPart.birthdays,
  _CrmPart.reactivation,
  _CrmPart.churn,
};
const _dealParts = {_CrmPart.deals, _CrmPart.stats};
const _loyaltyParts = {
  _CrmPart.clients,
  _CrmPart.pickClients,
  _CrmPart.loyaltySummary,
  _CrmPart.loyaltyTxns,
};

class CrmBloc extends Bloc<CrmEvent, CrmState> {
  final CrmRepository _repository;

  ClientListFilters _filters = const ClientListFilters(size: 50);
  static const _pickFilters = ClientListFilters(page: 1, size: 200);
  String? _loyaltyFilterClientId;
  int _loadGeneration = 0;

  CrmBloc(this._repository) : super(CrmLoading()) {
    on<LoadCrmData>(_onLoadCrmData);
    // Search/filter style events: only the latest matters.
    on<ClientFiltersChanged>(
      _onClientFiltersChanged,
      transformer: restartable(),
    );
    on<AnalyzeChurnRequested>(_onAnalyzeChurn, transformer: restartable());
    on<LoadClientDetailRequested>(
      _onLoadClientDetail,
      transformer: restartable(),
    );
    on<LoyaltyHistoryFilterChanged>(
      _onLoyaltyHistoryFilter,
      transformer: restartable(),
    );
    // Mutations queue so quick double taps cannot race each other.
    on<CreateClientRequested>(_onCreateClient, transformer: sequential());
    on<UpdateClientRequested>(_onUpdateClient, transformer: sequential());
    on<DeleteClientRequested>(_onDeleteClient, transformer: sequential());
    on<RegisterPurchaseRequested>(
      _onRegisterPurchase,
      transformer: sequential(),
    );
    on<CreateDealRequested>(_onCreateDeal, transformer: sequential());
    on<UpdateDealRequested>(_onUpdateDeal, transformer: sequential());
    on<DeleteDealRequested>(_onDeleteDeal, transformer: sequential());
    on<AddLoyaltyPointsRequested>(_onAddLoyalty, transformer: sequential());
    on<SendReactivationRequested>(
      _onSendReactivation,
      transformer: sequential(),
    );
    on<ClearClientDetail>(_onClearClientDetail);
    on<ClearCrmFeedback>(_onClearFeedback);
    on<MoveDealStageRequested>(_onMoveDealStage, transformer: sequential());
    on<SetDealStageRequested>(_onSetDealStage, transformer: sequential());
    on<LoadMoreLoyaltyTxns>(_onLoadMoreLoyalty, transformer: sequential());
  }

  static const _loyaltyPageSize = 30;

  Future<void> _onLoadCrmData(LoadCrmData event, Emitter<CrmState> emit) async {
    final generation = ++_loadGeneration;
    final previous = state is CrmLoaded ? state as CrmLoaded : null;

    if (previous != null) {
      emit(
        previous.copyWith(
          isRefreshing: true,
          clearError: true,
          clearSuccess: true,
        ),
      );
    } else {
      emit(CrmLoading());
    }

    try {
      final results = await Future.wait<Object>([
        _repository.getClients(
          filters: _filters,
          forceRefresh: event.forceRefresh,
        ),
        _repository.getDeals(forceRefresh: event.forceRefresh),
        _repository.getCrmStats(forceRefresh: event.forceRefresh),
        _repository.getLoyaltySummary(forceRefresh: event.forceRefresh),
        _repository.getReactivation(forceRefresh: event.forceRefresh),
        _repository.getChurn(forceRefresh: event.forceRefresh),
        _repository.getBirthdays(forceRefresh: event.forceRefresh),
        _repository.getClients(
          filters: _pickFilters,
          forceRefresh: event.forceRefresh,
        ),
        _repository.getLoyaltyTxns(
          clientId: _loyaltyFilterClientId,
          page: 1,
          size: _loyaltyPageSize,
        ),
      ]);

      if (generation != _loadGeneration) return;

      final page = results[0] as ClientsPage;
      final pickPage = results[7] as ClientsPage;
      final loyaltyPage = results[8] as LoyaltyTxnsPage;
      emit(
        CrmLoaded(
          clients: page.items,
          clientsTotal: page.total,
          clientsPage: page.page,
          clientsSize: page.size,
          clientFilters: _filters,
          deals: results[1] as List<CrmDeal>,
          stats: results[2] as CrmStatsData,
          loyaltySummary: results[3] as List<LoyaltySummaryRow>,
          reactivation: results[4] as List<CrmClient>,
          churn: results[5] as List<CrmClient>,
          birthdays: results[6] as List<BirthdayRow>,
          pickClients: pickPage.items,
          loyaltyTxns: loyaltyPage.items,
          loyaltyFilterClientId: _loyaltyFilterClientId,
          loyaltyTxnPage: loyaltyPage.page,
          loyaltyTxnTotal: loyaltyPage.total,
          detailClient: previous?.detailClient,
          detailDeals: previous?.detailDeals ?? const [],
          detailLoyalty: previous?.detailLoyalty ?? const [],
        ),
      );
    } catch (e) {
      if (generation != _loadGeneration) return;
      final key = userFacingError(e, fallback: 'crm_error_load');
      if (previous != null) {
        emit(
          previous.copyWith(
            isRefreshing: false,
            errorMessage: key.startsWith('error_') ? key : 'crm_error_refresh',
          ),
        );
      } else {
        emit(CrmError(key.startsWith('error_') ? key : 'crm_error_load'));
      }
    }
  }

  Future<void> _onClientFiltersChanged(
    ClientFiltersChanged event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;

    final nextQuery = event.query != null
        ? (event.query!.trim().isEmpty ? null : event.query!.trim())
        : _filters.query;
    final nextLevel = event.level != null
        ? (event.level!.isEmpty ? null : event.level)
        : _filters.level;
    final nextPage =
        event.page ??
        ((event.query != null || event.level != null) ? 1 : _filters.page);

    _filters = ClientListFilters(
      query: nextQuery,
      level: nextLevel,
      page: nextPage,
      size: _filters.size,
    );

    emit(
      current.copyWith(
        isRefreshing: true,
        clearError: true,
        clientFilters: _filters,
      ),
    );
    try {
      final page = await _repository.getClients(
        filters: _filters,
        forceRefresh: true,
      );
      if (emit.isDone) return;
      emit(
        _latest(current).copyWith(
          clients: page.items,
          clientsTotal: page.total,
          clientsPage: page.page,
          clientsSize: page.size,
          clientFilters: _filters,
          isRefreshing: false,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          isRefreshing: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_refresh',
          clientFilters: _filters,
        ),
      );
    }
  }

  /// The freshest loaded state; [snapshot] when the state changed type while
  /// a request was in flight.
  CrmLoaded _latest(CrmLoaded snapshot) {
    final current = state;
    return current is CrmLoaded ? current : snapshot;
  }

  Future<void> _reloadCore(
    Emitter<CrmState> emit,
    CrmLoaded current, {
    Set<_CrmPart> parts = _allCrmParts,
    String? successMessage,
    CrmClient? detailClient,
    bool clearDetail = false,
  }) async {
    try {
      final futures = <_CrmPart, Future<Object>>{
        if (parts.contains(_CrmPart.clients))
          _CrmPart.clients: _repository.getClients(
            filters: _filters,
            forceRefresh: true,
          ),
        if (parts.contains(_CrmPart.deals))
          _CrmPart.deals: _repository.getDeals(forceRefresh: true),
        if (parts.contains(_CrmPart.stats))
          _CrmPart.stats: _repository.getCrmStats(forceRefresh: true),
        if (parts.contains(_CrmPart.loyaltySummary))
          _CrmPart.loyaltySummary: _repository.getLoyaltySummary(
            forceRefresh: true,
          ),
        if (parts.contains(_CrmPart.reactivation))
          _CrmPart.reactivation: _repository.getReactivation(
            forceRefresh: true,
          ),
        if (parts.contains(_CrmPart.churn))
          _CrmPart.churn: _repository.getChurn(forceRefresh: true),
        if (parts.contains(_CrmPart.birthdays))
          _CrmPart.birthdays: _repository.getBirthdays(forceRefresh: true),
        if (parts.contains(_CrmPart.pickClients))
          _CrmPart.pickClients: _repository.getClients(
            filters: _pickFilters,
            forceRefresh: true,
          ),
        if (parts.contains(_CrmPart.loyaltyTxns))
          _CrmPart.loyaltyTxns: _repository.getLoyaltyTxns(
            clientId: _loyaltyFilterClientId,
            page: 1,
            size: _loyaltyPageSize,
          ),
      };
      final keys = futures.keys.toList();
      final values = await Future.wait<Object>(futures.values);
      if (emit.isDone) return;
      final r = <_CrmPart, Object>{
        for (var i = 0; i < keys.length; i++) keys[i]: values[i],
      };
      final page = r[_CrmPart.clients] as ClientsPage?;
      final pickPage = r[_CrmPart.pickClients] as ClientsPage?;
      final loyaltyPage = r[_CrmPart.loyaltyTxns] as LoyaltyTxnsPage?;
      emit(
        _latest(current).copyWith(
          clients: page?.items,
          clientsTotal: page?.total,
          clientsPage: page?.page,
          clientsSize: page?.size,
          clientFilters: _filters,
          deals: r[_CrmPart.deals] as List<CrmDeal>?,
          stats: r[_CrmPart.stats] as CrmStatsData?,
          loyaltySummary:
              r[_CrmPart.loyaltySummary] as List<LoyaltySummaryRow>?,
          reactivation: r[_CrmPart.reactivation] as List<CrmClient>?,
          churn: r[_CrmPart.churn] as List<CrmClient>?,
          birthdays: r[_CrmPart.birthdays] as List<BirthdayRow>?,
          pickClients: pickPage?.items,
          loyaltyTxns: loyaltyPage?.items,
          loyaltyFilterClientId: _loyaltyFilterClientId,
          loyaltyTxnPage: loyaltyPage?.page,
          loyaltyTxnTotal: loyaltyPage?.total,
          loyaltyTxnsLoadingMore: loyaltyPage == null ? null : false,
          detailClient: detailClient,
          clearDetail: clearDetail,
          isRefreshing: false,
          successMessage: successMessage,
          clearError: true,
          clearSuccess: successMessage == null,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          isRefreshing: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_refresh',
        ),
      );
    }
  }

  Future<void> _onCreateClient(
    CreateClientRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.createClient(event.client);
      await _reloadCore(
        emit,
        current,
        parts: _clientParts,
        successMessage: 'crm_success_client_created',
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onUpdateClient(
    UpdateClientRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      final updated = await _repository.updateClient(
        event.id,
        fullName: event.fullName,
        phone: event.phone,
        email: event.email,
        birthDate: event.birthDate,
        acquisitionCost: event.acquisitionCost,
        note: event.note,
      );
      await _reloadCore(
        emit,
        current,
        parts: _clientParts,
        successMessage: 'crm_success_client_updated',
        detailClient: current.detailClient?.id == updated.id
            ? updated
            : current.detailClient,
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onDeleteClient(
    DeleteClientRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.deleteClient(event.id);
      await _reloadCore(
        emit,
        current,
        successMessage: 'crm_success_client_deleted',
        clearDetail: current.detailClient?.id == event.id,
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onRegisterPurchase(
    RegisterPurchaseRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      final updated = await _repository.registerPurchase(
        event.clientId,
        event.amount,
        occurredAt: event.occurredAt,
      );
      await _reloadCore(
        emit,
        current,
        parts: {..._clientParts, ..._loyaltyParts},
        successMessage: 'crm_success_purchase',
        detailClient: current.detailClient?.id == updated.id
            ? updated
            : current.detailClient,
      );
      if (state is CrmLoaded &&
          (state as CrmLoaded).detailClient?.id == event.clientId) {
        add(LoadClientDetailRequested(event.clientId));
      }
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onCreateDeal(
    CreateDealRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.createDeal(
        clientId: event.clientId,
        title: event.title,
        amount: event.amount,
        stage: event.stage,
        expectedClose: event.expectedClose,
      );
      await _reloadCore(
        emit,
        current,
        parts: _dealParts,
        successMessage: 'crm_success_deal_created',
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onUpdateDeal(
    UpdateDealRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.updateDeal(
        event.id,
        title: event.title,
        amount: event.amount,
        stage: event.stage,
        expectedClose: event.expectedClose,
      );
      await _reloadCore(
        emit,
        current,
        parts: _dealParts,
        successMessage: 'crm_success_deal_updated',
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onDeleteDeal(
    DeleteDealRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.deleteDeal(event.id);
      await _reloadCore(
        emit,
        current,
        parts: _dealParts,
        successMessage: 'crm_success_deal_deleted',
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onAddLoyalty(
    AddLoyaltyPointsRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      await _repository.createLoyaltyTxn(
        clientId: event.clientId,
        points: event.points,
        reason: event.reason,
      );
      await _reloadCore(
        emit,
        current,
        parts: _loyaltyParts,
        successMessage: 'crm_success_bonus',
      );
      if (current.detailClient?.id == event.clientId) {
        add(LoadClientDetailRequested(event.clientId));
      }
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onSendReactivation(
    SendReactivationRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    try {
      final ok = await _repository.sendReactivation(event.clientId, event.text);
      if (emit.isDone) return;
      emit(
        _latest(current).copyWith(
          successMessage: ok ? 'crm_success_sms_sent' : 'crm_error_sms',
          errorMessage: ok ? null : 'crm_error_sms',
          clearError: ok,
          clearSuccess: !ok,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_sms',
        ),
      );
    }
  }

  Future<void> _onAnalyzeChurn(
    AnalyzeChurnRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    emit(
      current.copyWith(
        churnAnalyzing: true,
        clearChurnAdvice: true,
        clearError: true,
      ),
    );
    try {
      final advice = await _repository.analyzeChurn(event.clientId);
      emit(
        (state is CrmLoaded ? state as CrmLoaded : current).copyWith(
          churnAdvice: advice,
          churnAnalyzing: false,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          churnAnalyzing: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_ai',
        ),
      );
    }
  }

  Future<void> _onLoadClientDetail(
    LoadClientDetailRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    emit(current.copyWith(detailLoading: true, clearError: true));
    try {
      final results = await Future.wait<Object>([
        _repository.getClient(event.clientId),
        _repository.getDeals(clientId: event.clientId, forceRefresh: true),
        _repository.getLoyaltyTxns(clientId: event.clientId, size: 50),
      ]);
      final loyalty = results[2] as LoyaltyTxnsPage;
      if (emit.isDone) return;
      emit(
        _latest(current).copyWith(
          detailClient: results[0] as CrmClient,
          detailDeals: results[1] as List<CrmDeal>,
          detailLoyalty: loyalty.items,
          detailLoading: false,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          detailLoading: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_load',
        ),
      );
    }
  }

  void _onClearClientDetail(ClearClientDetail event, Emitter<CrmState> emit) {
    if (state is! CrmLoaded) return;
    emit((state as CrmLoaded).copyWith(clearDetail: true));
  }

  void _onClearFeedback(ClearCrmFeedback event, Emitter<CrmState> emit) {
    if (state is! CrmLoaded) return;
    emit((state as CrmLoaded).copyWith(clearError: true, clearSuccess: true));
  }

  Future<void> _onLoyaltyHistoryFilter(
    LoyaltyHistoryFilterChanged event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    final id = event.clientId?.trim();
    _loyaltyFilterClientId = (id == null || id.isEmpty) ? null : id;
    emit(
      current.copyWith(
        loyaltyTxnsLoading: true,
        loyaltyFilterClientId: _loyaltyFilterClientId,
        clearLoyaltyFilter: _loyaltyFilterClientId == null,
        clearError: true,
      ),
    );
    try {
      final page = await _repository.getLoyaltyTxns(
        clientId: _loyaltyFilterClientId,
        page: 1,
        size: _loyaltyPageSize,
      );
      if (emit.isDone) return;
      emit(
        _latest(current).copyWith(
          loyaltyTxns: page.items,
          loyaltyTxnsLoading: false,
          loyaltyTxnPage: page.page,
          loyaltyTxnTotal: page.total,
          loyaltyFilterClientId: _loyaltyFilterClientId,
          clearLoyaltyFilter: _loyaltyFilterClientId == null,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          loyaltyTxnsLoading: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_load',
          loyaltyFilterClientId: _loyaltyFilterClientId,
          clearLoyaltyFilter: _loyaltyFilterClientId == null,
        ),
      );
    }
  }

  Future<void> _onLoadMoreLoyalty(
    LoadMoreLoyaltyTxns event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    if (current.loyaltyTxnsLoadingMore || current.loyaltyTxnsLoading) return;
    if (current.loyaltyTxnPage * _loyaltyPageSize >= current.loyaltyTxnTotal) {
      return;
    }
    emit(current.copyWith(loyaltyTxnsLoadingMore: true, clearError: true));
    try {
      final nextPage = current.loyaltyTxnPage + 1;
      final page = await _repository.getLoyaltyTxns(
        clientId: _loyaltyFilterClientId,
        page: nextPage,
        size: _loyaltyPageSize,
      );
      if (emit.isDone) return;
      emit(
        _latest(current).copyWith(
          loyaltyTxns: [...current.loyaltyTxns, ...page.items],
          loyaltyTxnPage: page.page,
          loyaltyTxnTotal: page.total,
          loyaltyTxnsLoadingMore: false,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          loyaltyTxnsLoadingMore: false,
          errorMessage: key.startsWith('error_') ? key : 'crm_error_load',
        ),
      );
    }
  }

  Future<void> _applyDealStage(
    Emitter<CrmState> emit,
    CrmLoaded current,
    CrmDeal deal,
    String nextStage,
  ) async {
    if (deal.stage == nextStage) return;
    try {
      await _repository.updateDeal(deal.id, stage: nextStage);
      await _reloadCore(
        emit,
        current,
        parts: _dealParts,
        successMessage: 'crm_success_deal_updated',
      );
    } catch (e) {
      if (emit.isDone) return;
      final key = userFacingError(e, fallback: ErrorKeys.saveFailed);
      emit(
        _latest(current).copyWith(
          errorMessage: key.startsWith('error_') ? key : 'crm_error_save',
        ),
      );
    }
  }

  Future<void> _onMoveDealStage(
    MoveDealStageRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    CrmDeal? deal;
    for (final d in current.deals) {
      if (d.id == event.dealId) {
        deal = d;
        break;
      }
    }
    if (deal == null) return;
    final idx = kDealStages.indexOf(deal.stage);
    if (idx < 0) return;
    final nextIdx = idx + event.delta;
    if (nextIdx < 0 || nextIdx >= kDealStages.length) return;
    await _applyDealStage(emit, current, deal, kDealStages[nextIdx]);
  }

  Future<void> _onSetDealStage(
    SetDealStageRequested event,
    Emitter<CrmState> emit,
  ) async {
    if (state is! CrmLoaded) return;
    final current = state as CrmLoaded;
    if (!kDealStages.contains(event.stage)) return;
    CrmDeal? deal;
    for (final d in current.deals) {
      if (d.id == event.dealId) {
        deal = d;
        break;
      }
    }
    if (deal == null) return;
    await _applyDealStage(emit, current, deal, event.stage);
  }
}
