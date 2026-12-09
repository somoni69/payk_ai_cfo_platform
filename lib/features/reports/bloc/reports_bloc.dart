import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/user_facing_error.dart';

import '../domain/report_models.dart';
import '../domain/reports_repository.dart';
import 'reports_event.dart';
import 'reports_state.dart';

class ReportsBloc extends Bloc<ReportsEvent, ReportsState> {
  final ReportsRepository _repository;
  DailyReportFilters _filters = const DailyReportFilters();

  ReportsBloc(this._repository) : super(ReportsInitial()) {
    // Filter changes restart the load; mutations queue (no double submit).
    on<LoadReportsData>(_onLoad, transformer: restartable());
    on<CreateDailyReportRequested>(_onCreate, transformer: sequential());
    on<UpdateDailyReportRequested>(_onUpdate, transformer: sequential());
    on<DeleteDailyReportRequested>(_onDelete, transformer: sequential());
  }

  DailyReportFilters get filters => _filters;

  Future<void> _onLoad(
    LoadReportsData event,
    Emitter<ReportsState> emit,
  ) async {
    _filters = event.filters;
    if (state is! ReportsLoaded || event.forceRefresh) {
      emit(ReportsLoading());
    }
    try {
      final reports = await _repository.getDailyReports(
        filters: _filters,
        forceRefresh: event.forceRefresh,
      );
      if (emit.isDone) return;
      emit(ReportsLoaded(dailyReports: reports, filters: _filters));
    } catch (e) {
      if (emit.isDone) return;
      emit(ReportsError(userFacingError(e, fallback: ErrorKeys.loadFailed)));
    }
  }

  Future<void> _onCreate(
    CreateDailyReportRequested event,
    Emitter<ReportsState> emit,
  ) async {
    final current = state;
    if (current is ReportsLoaded) {
      emit(current.copyWith(actionInProgress: true, clearActionMessages: true));
    }
    try {
      await _repository.createDailyReport(event.input);
      final reports = await _repository.getDailyReports(filters: _filters);
      if (emit.isDone) return;
      emit(
        ReportsLoaded(
          dailyReports: reports,
          filters: _filters,
          actionSuccess: 'reports_toast_created',
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final message = userFacingError(e, fallback: ErrorKeys.saveFailed);
      // Re-read: a reload may have replaced the list while we waited.
      final latest = state is ReportsLoaded ? state as ReportsLoaded : current;
      if (latest is ReportsLoaded) {
        emit(latest.copyWith(actionInProgress: false, actionError: message));
      } else {
        emit(ReportsError(message));
      }
    }
  }

  Future<void> _onUpdate(
    UpdateDailyReportRequested event,
    Emitter<ReportsState> emit,
  ) async {
    final current = state;
    if (current is ReportsLoaded) {
      emit(current.copyWith(actionInProgress: true, clearActionMessages: true));
    }
    try {
      await _repository.updateDailyReport(event.id, event.input);
      final reports = await _repository.getDailyReports(filters: _filters);
      if (emit.isDone) return;
      emit(
        ReportsLoaded(
          dailyReports: reports,
          filters: _filters,
          actionSuccess: 'reports_toast_updated',
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final message = userFacingError(e, fallback: ErrorKeys.saveFailed);
      // Re-read: a reload may have replaced the list while we waited.
      final latest = state is ReportsLoaded ? state as ReportsLoaded : current;
      if (latest is ReportsLoaded) {
        emit(latest.copyWith(actionInProgress: false, actionError: message));
      } else {
        emit(ReportsError(message));
      }
    }
  }

  Future<void> _onDelete(
    DeleteDailyReportRequested event,
    Emitter<ReportsState> emit,
  ) async {
    final current = state;
    if (current is ReportsLoaded) {
      emit(current.copyWith(actionInProgress: true, clearActionMessages: true));
    }
    try {
      await _repository.deleteDailyReport(event.id);
      final reports = await _repository.getDailyReports(filters: _filters);
      if (emit.isDone) return;
      emit(
        ReportsLoaded(
          dailyReports: reports,
          filters: _filters,
          actionSuccess: 'reports_toast_deleted',
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final message = userFacingError(e, fallback: ErrorKeys.saveFailed);
      // Re-read: a reload may have replaced the list while we waited.
      final latest = state is ReportsLoaded ? state as ReportsLoaded : current;
      if (latest is ReportsLoaded) {
        emit(latest.copyWith(actionInProgress: false, actionError: message));
      } else {
        emit(ReportsError(message));
      }
    }
  }
}
