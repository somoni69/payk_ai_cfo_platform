import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/network_models.dart';
import '../domain/network_repository.dart';
import 'network_event.dart';
import 'network_state.dart';

class NetworkBloc extends Bloc<NetworkEvent, NetworkState> {
  final NetworkRepository _repository;
  final Map<NetworkPeriod, List<StoreSummaryRow>> _summaryCache = {};

  NetworkBloc(this._repository) : super(const NetworkLoading()) {
    on<LoadNetworkData>(_onLoadNetworkData, transformer: restartable());
    // Mutations queue: entering/leaving a store or saving twice must never
    // race (the second response would overwrite the first).
    on<CreateStoreRequested>(
      _onCreateStoreRequested,
      transformer: sequential(),
    );
    on<UpdateStoreRequested>(
      _onUpdateStoreRequested,
      transformer: sequential(),
    );
    on<DeleteStoreRequested>(
      _onDeleteStoreRequested,
      transformer: sequential(),
    );
    on<ResetDirectorPasswordRequested>(
      _onResetDirectorPasswordRequested,
      transformer: sequential(),
    );
    on<EnterStoreRequested>(_onEnterStoreRequested, transformer: sequential());
    on<LeaveStoreRequested>(_onLeaveStoreRequested, transformer: sequential());
  }

  /// The freshest loaded state after an `await` (a refresh may have landed).
  NetworkLoaded _latest(NetworkLoaded snapshot) {
    final current = state;
    return current is NetworkLoaded ? current : snapshot;
  }

  (DateTime?, DateTime?) _dateRangeFor(NetworkPeriod period) {
    final now = DateTime.now();
    switch (period) {
      case NetworkPeriod.today:
        final today = DateTime(now.year, now.month, now.day);
        return (today, today);
      case NetworkPeriod.month:
        final startOfMonth = DateTime(now.year, now.month, 1);
        final today = DateTime(now.year, now.month, now.day);
        return (startOfMonth, today);
      case NetworkPeriod.all:
        return (null, null);
    }
  }

  Future<void> _onLoadNetworkData(
    LoadNetworkData event,
    Emitter<NetworkState> emit,
  ) async {
    final previous = state is NetworkLoaded ? state as NetworkLoaded : null;

    if (event.forceRefresh) {
      _summaryCache.clear();
    }

    if (previous != null && !event.forceRefresh) {
      final cachedSummary = _summaryCache[event.period];
      if (cachedSummary != null) {
        emit(
          previous.copyWith(
            period: event.period,
            summary: cachedSummary,
            isSummaryLoading: false,
          ),
        );
        return;
      }

      if (previous.period == event.period && !previous.isSummaryLoading) {
        return;
      }

      emit(previous.copyWith(period: event.period, isSummaryLoading: true));

      try {
        final (from, to) = _dateRangeFor(event.period);
        final summary = await _repository.fetchSummary(
          dateFrom: from,
          dateTo: to,
        );
        _summaryCache[event.period] = summary;

        if (state is! NetworkLoaded) return;
        final current = state as NetworkLoaded;
        if (current.period == event.period) {
          emit(current.copyWith(summary: summary, isSummaryLoading: false));
        }
      } catch (e) {
        if (state is! NetworkLoaded) return;
        emit(
          (state as NetworkLoaded).copyWith(
            isSummaryLoading: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.loadFailed),
          ),
        );
      }
      return;
    }

    if (previous != null && event.forceRefresh) {
      emit(previous.copyWith(period: event.period, isSummaryLoading: true));
    }

    if (previous == null) {
      emit(const NetworkLoading());
    }

    try {
      final (from, to) = _dateRangeFor(event.period);
      final results = await Future.wait([
        _repository.fetchStores(),
        _repository.fetchSummary(dateFrom: from, dateTo: to),
        _repository.getActingStore(),
      ]);

      final stores = results[0] as List<NetworkStore>;
      final summary = results[1] as List<StoreSummaryRow>;
      final acting = results[2] as ActingStore?;

      _summaryCache[event.period] = summary;

      emit(
        NetworkLoaded(
          stores: stores,
          summary: summary,
          period: event.period,
          actingStore: acting,
        ),
      );
    } catch (e) {
      final msg = userFacingError(e, fallback: ErrorKeys.loadFailed);
      if (state is NetworkLoaded) {
        emit(
          (state as NetworkLoaded).copyWith(
            isSummaryLoading: false,
            actionFailed: true,
            actionMessage: () => msg,
          ),
        );
      } else if (previous != null) {
        emit(previous.copyWith(actionFailed: true, actionMessage: () => msg));
      } else {
        emit(NetworkError(msg));
      }
    }
  }

  Future<void> _onCreateStoreRequested(
    CreateStoreRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      final newStore = await _repository.createStore(event.input);
      if (current != null) {
        final updatedStores = [..._latest(current).stores, newStore];
        emit(
          _latest(current).copyWith(
            stores: updatedStores,
            isSubmitting: false,
            actionMessage: () => 'network_store_created',
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }

  Future<void> _onUpdateStoreRequested(
    UpdateStoreRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      final updated = await _repository.updateStore(
        event.storeId,
        name: event.name,
        location: event.location,
        isActive: event.isActive,
        moduleIds: event.moduleIds,
      );

      if (current != null) {
        final updatedStores = _latest(
          current,
        ).stores.map((s) => s.id == updated.id ? updated : s).toList();
        emit(
          _latest(current).copyWith(
            stores: updatedStores,
            isSubmitting: false,
            actionMessage: () => 'network_store_updated',
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }

  Future<void> _onDeleteStoreRequested(
    DeleteStoreRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      final result = await _repository.deleteStore(event.storeId);
      _summaryCache.clear();

      if (current != null) {
        final updatedStores = result.deleted
            ? _latest(
                current,
              ).stores.where((s) => s.id != event.storeId).toList()
            : _latest(current).stores.map((s) {
                if (s.id == event.storeId) {
                  return s.copyWith(isActive: false);
                }
                return s;
              }).toList();

        emit(
          _latest(current).copyWith(
            stores: updatedStores,
            isSubmitting: false,
            actionMessage: () => result.deleted
                ? 'network_store_deleted'
                : (result.message.isNotEmpty
                      ? result.message
                      : 'network_store_deactivated'),
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }

  Future<void> _onResetDirectorPasswordRequested(
    ResetDirectorPasswordRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      await _repository.resetDirectorPassword(
        event.storeId,
        username: event.username,
        password: event.password,
      );

      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionMessage: () => 'network_director_password_reset',
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }

  Future<void> _onEnterStoreRequested(
    EnterStoreRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      final acting = await _repository.enterStore(event.storeId);
      if (current != null) {
        emit(
          _latest(current).copyWith(
            actingStore: () => acting,
            isSubmitting: false,
            actionMessage: () => 'network_entered',
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }

  Future<void> _onLeaveStoreRequested(
    LeaveStoreRequested event,
    Emitter<NetworkState> emit,
  ) async {
    final current = state is NetworkLoaded ? state as NetworkLoaded : null;
    if (current != null) {
      emit(current.copyWith(isSubmitting: true));
    }

    try {
      await _repository.leaveStore();
      if (current != null) {
        emit(
          _latest(current).copyWith(
            actingStore: () => null,
            isSubmitting: false,
            actionMessage: () => 'network_left',
          ),
        );
      }
    } catch (e) {
      if (current != null) {
        emit(
          _latest(current).copyWith(
            isSubmitting: false,
            actionFailed: true,
            actionMessage: () =>
                userFacingError(e, fallback: ErrorKeys.saveFailed),
          ),
        );
      }
    }
  }
}
