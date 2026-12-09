import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/user_facing_error.dart';
import '../domain/strategy_models.dart';
import '../domain/strategy_repository.dart';
import 'strategy_event.dart';
import 'strategy_state.dart';

class StrategyBloc extends Bloc<StrategyEvent, StrategyState> {
  StrategyBloc(this._repository) : super(const StrategyState()) {
    on<AskWhatIfRequested>(_onAskWhatIfRequested);
    on<GenerateMarketingIdeasRequested>(_onGenerateMarketingIdeasRequested);
    on<LoadStrategicAnalyses>(_onLoadStrategicAnalyses);
    on<GenerateStrategicAnalysis>(
      _onGenerateStrategicAnalysis,
      transformer: sequential(),
    );
    on<LoadMacroIndicators>(_onLoadMacro, transformer: restartable());
    on<LoadScenarios>(_onLoadScenarios, transformer: restartable());
    on<GenerateScenariosRequested>(
      _onGenerateScenarios,
      transformer: sequential(),
    );
    on<DeleteAnalysisRequested>(_onDeleteAnalysis, transformer: sequential());
    on<DeleteScenarioRequested>(_onDeleteScenario, transformer: sequential());
    on<CreateMacroIndicatorRequested>(
      _onCreateMacro,
      transformer: sequential(),
    );
    on<DeleteMacroIndicatorRequested>(
      _onDeleteMacro,
      transformer: sequential(),
    );
    on<LoadDailySummary>(_onLoadSummary, transformer: restartable());
    on<LoadNews>(_onLoadNews, transformer: restartable());
  }

  final StrategyRepository _repository;
  final Map<String, Future<List<StrategicAnalysis>>> _analysisRequests = {};
  int _analysisGeneration = 0;

  Future<void> _onAskWhatIfRequested(
    AskWhatIfRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(isWhatIfLoading: true, clearError: true));
    try {
      final result = await _trackCancellable(
        _repository.askWhatIf(event.question),
      );
      if (emit.isDone) return;
      emit(state.copyWith(isWhatIfLoading: false, whatIfAnswer: result.answer));
    } catch (error) {
      if (_isCancelled(error) || emit.isDone) return;
      emit(
        state.copyWith(
          isWhatIfLoading: false,
          errorMessage: _errorFor(
            error,
            'Не удалось выполнить AI-сценарий. Проверьте соединение.',
          ),
        ),
      );
    }
  }

  Future<void> _onGenerateMarketingIdeasRequested(
    GenerateMarketingIdeasRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(isMarketingLoading: true, clearError: true));
    try {
      final result = await _trackCancellable(
        _repository.generateAiIdeas(event.prompt),
      );
      if (emit.isDone) return;
      emit(
        state.copyWith(isMarketingLoading: false, marketingIdeas: result.ideas),
      );
    } catch (error) {
      if (_isCancelled(error) || emit.isDone) return;
      emit(
        state.copyWith(
          isMarketingLoading: false,
          errorMessage: _errorFor(
            error,
            'Не удалось получить AI-идеи. Проверьте соединение.',
          ),
        ),
      );
    }
  }

  Future<void> _onLoadStrategicAnalyses(
    LoadStrategicAnalyses event,
    Emitter<StrategyState> emit,
  ) async {
    final generation = ++_analysisGeneration;
    emit(state.copyWith(isAnalysisLoading: true, clearError: true));

    // A forced refresh must not reuse an older (possibly cached) request.
    var request = event.forceRefresh ? null : _analysisRequests[event.type];
    if (request == null) {
      request = _repository.getAnalyses(
        event.type,
        forceRefresh: event.forceRefresh,
      );
      _analysisRequests[event.type] = request;
    }

    try {
      final result = await request;
      if (generation != _analysisGeneration || emit.isDone) return;
      emit(
        state.copyWith(
          isAnalysisLoading: false,
          analyses: result,
          latestAnalysis: result.firstOrNull,
        ),
      );
    } catch (error) {
      if (generation != _analysisGeneration || emit.isDone) return;
      emit(
        state.copyWith(
          isAnalysisLoading: false,
          errorMessage: _errorFor(
            error,
            'Не удалось загрузить стратегический анализ. Повторите попытку.',
          ),
        ),
      );
    } finally {
      if (identical(_analysisRequests[event.type], request)) {
        _analysisRequests.remove(event.type);
      }
      if (event.completion?.isCompleted == false) {
        event.completion!.complete();
      }
    }
  }

  Future<void> _onGenerateStrategicAnalysis(
    GenerateStrategicAnalysis event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(isGeneratingAnalysis: true, clearError: true));
    try {
      final result = await _trackCancellable(
        _repository.generateAnalysis(event.type, event.period),
      );
      if (emit.isDone) return;
      final updatedList = List<StrategicAnalysis>.from(state.analyses)
        ..removeWhere((analysis) => analysis.id == result.id)
        ..insert(0, result);

      emit(
        state.copyWith(
          isGeneratingAnalysis: false,
          analyses: updatedList,
          latestAnalysis: result,
        ),
      );
    } catch (error) {
      if (_isCancelled(error) || emit.isDone) return;
      emit(
        state.copyWith(
          isGeneratingAnalysis: false,
          errorMessage: _errorFor(
            error,
            'Не удалось сгенерировать анализ. Проверьте соединение.',
          ),
        ),
      );
    }
  }

  Future<void> _onLoadMacro(
    LoadMacroIndicators event,
    Emitter<StrategyState> emit,
  ) async {
    if (state.macroLoaded && !event.forceRefresh) return;
    emit(state.copyWith(isMacroLoading: true, clearError: true));
    try {
      final rows = await _repository.getMacroIndicators();
      if (emit.isDone) return;
      emit(
        state.copyWith(macro: rows, macroLoaded: true, isMacroLoading: false),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isMacroLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onLoadScenarios(
    LoadScenarios event,
    Emitter<StrategyState> emit,
  ) async {
    if (state.scenariosLoaded && !event.forceRefresh) return;
    emit(state.copyWith(isScenariosLoading: true, clearError: true));
    try {
      final rows = await _repository.getScenarios(quarter: event.quarter);
      if (emit.isDone) return;
      emit(
        state.copyWith(
          scenarios: rows,
          scenariosLoaded: true,
          isScenariosLoading: false,
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isScenariosLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onGenerateScenarios(
    GenerateScenariosRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(isScenariosLoading: true, clearError: true));
    try {
      final rows = await _repository.generateScenarios(event.quarter);
      if (emit.isDone) return;
      emit(
        state.copyWith(
          scenarios: rows,
          scenariosLoaded: true,
          isScenariosLoading: false,
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isScenariosLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onDeleteAnalysis(
    DeleteAnalysisRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(clearError: true));
    try {
      await _repository.deleteAnalysis(event.id);
      if (emit.isDone) return;
      final remaining = state.analyses
          .where((analysis) => analysis.id != event.id)
          .toList();
      emit(
        state.copyWith(
          analyses: remaining,
          latestAnalysis: remaining.firstOrNull,
          clearLatestAnalysis: remaining.isEmpty,
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          errorMessage: userFacingError(error, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onDeleteScenario(
    DeleteScenarioRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(clearError: true));
    try {
      await _repository.deleteScenario(event.id);
      if (emit.isDone) return;
      emit(
        state.copyWith(
          scenarios: state.scenarios
              .where((scenario) => scenario.id != event.id)
              .toList(),
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          errorMessage: userFacingError(error, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onCreateMacro(
    CreateMacroIndicatorRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(isMacroLoading: true, clearError: true));
    try {
      final created = await _repository.createMacroIndicator(
        name: event.name,
        value: event.value,
        unit: event.unit,
      );
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isMacroLoading: false,
          macroLoaded: true,
          macro: [created, ...state.macro],
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isMacroLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onDeleteMacro(
    DeleteMacroIndicatorRequested event,
    Emitter<StrategyState> emit,
  ) async {
    emit(state.copyWith(clearError: true));
    try {
      await _repository.deleteMacroIndicator(event.id);
      if (emit.isDone) return;
      emit(
        state.copyWith(
          macro: state.macro.where((item) => item.id != event.id).toList(),
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          errorMessage: userFacingError(error, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onLoadSummary(
    LoadDailySummary event,
    Emitter<StrategyState> emit,
  ) async {
    if (state.summaryLoaded && !event.forceRefresh) return;
    emit(state.copyWith(isSummaryLoading: true, clearError: true));
    try {
      final summary = await _repository.getDailySummary();
      if (emit.isDone) return;
      emit(
        state.copyWith(
          dailySummary: summary,
          summaryLoaded: true,
          isSummaryLoading: false,
        ),
      );
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isSummaryLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onLoadNews(LoadNews event, Emitter<StrategyState> emit) async {
    if (state.newsLoaded && !event.forceRefresh) return;
    emit(state.copyWith(isNewsLoading: true, clearError: true));
    try {
      final news = await _repository.getNews();
      if (emit.isDone) return;
      emit(state.copyWith(news: news, newsLoaded: true, isNewsLoading: false));
    } catch (error) {
      if (emit.isDone) return;
      emit(
        state.copyWith(
          isNewsLoading: false,
          errorMessage: userFacingError(error, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  /// A precise infrastructure key (offline, timeout, forbidden…) when there
  /// is one; otherwise the feature-specific [fallback] text, which is
  /// localized at runtime.
  String _errorFor(Object error, String fallback) {
    final key = userFacingError(error);
    return key == ErrorKeys.generic ? fallback : key;
  }

  int _pendingCancellable = 0;

  Future<T> _trackCancellable<T>(Future<T> request) async {
    _pendingCancellable++;
    try {
      return await request;
    } finally {
      _pendingCancellable--;
    }
  }

  bool _isCancelled(Object error) =>
      error is DioException && CancelToken.isCancel(error);

  @override
  Future<void> close() {
    final repository = _repository;
    // Shared repository: cancel only this bloc's own in-flight AI requests.
    if (_pendingCancellable > 0 &&
        repository is CancellableStrategyRepository) {
      (repository as CancellableStrategyRepository).cancelPendingRequests();
    }
    return super.close();
  }
}
