import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/user_facing_error.dart';
import '../../../core/observability/app_error_reporter.dart';
import '../domain/audit_models.dart';
import '../domain/audit_repository.dart';
import 'audit_event.dart';
import 'audit_state.dart';

class AuditBloc extends Bloc<AuditEvent, AuditState> {
  final AuditRepository _repository;

  AuditBloc(this._repository) : super(AuditInitial()) {
    on<LoadAuditData>(_onLoadAuditData, transformer: restartable());
    on<RunAnomalyDetectorsRequested>(
      _onRunAnomalyDetectorsRequested,
      transformer: sequential(),
    );
    on<ResolveAlertRequested>(_onResolveAlert, transformer: sequential());
    // Only the last selected week matters.
    on<LoadWeeklyReport>(_onLoadWeeklyReport, transformer: restartable());
  }

  Future<void> _onLoadAuditData(
    LoadAuditData event,
    Emitter<AuditState> emit,
  ) async {
    // Read the selected week *before* emitting AuditLoading, otherwise a
    // pull-to-refresh always jumped back to the current week.
    final previous = state;
    final weeksAgo = previous is AuditLoaded ? previous.weeksAgo : 0;
    if (previous is! AuditLoaded || event.forceRefresh) {
      emit(AuditLoading());
    }
    try {
      // The weekly card is optional: logs and alerts still show without it.
      final weeklyFuture = _repository
          .getWeeklyReport(weeksAgo: weeksAgo)
          .then<WeeklyAuditReport?>(
            (value) => value,
            onError: (Object e, StackTrace st) {
              unawaited(
                AppErrorReporter.capture(e, st, context: 'audit_weekly'),
              );
              return null;
            },
          );
      final results = await Future.wait<Object>([
        _repository.getAuditLogs(),
        _repository.getAuditAlerts(),
      ]);
      final weekly = await weeklyFuture;
      if (emit.isDone) return;
      final logs = results[0] as List<AuditLog>;
      final alerts = results[1] as List<AuditAlert>;
      emit(
        AuditLoaded(
          logs: logs,
          alerts: alerts,
          weekly: weekly,
          weeksAgo: weeksAgo,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      emit(AuditError(userFacingError(e)));
    }
  }

  Future<void> _onRunAnomalyDetectorsRequested(
    RunAnomalyDetectorsRequested event,
    Emitter<AuditState> emit,
  ) async {
    final previous = state is AuditLoaded ? state as AuditLoaded : null;
    if (previous != null) {
      emit(previous.copyWith(isRunningDetectors: true, message: null));
    }
    try {
      final alerts = await _repository.runAnomalyDetectors();
      final logs = await _repository.getAuditLogs();
      if (emit.isDone) return;
      final latest = state is AuditLoaded ? state as AuditLoaded : previous;
      emit(
        AuditLoaded(
          logs: logs,
          alerts: alerts,
          isRunningDetectors: false,
          message: 'audit_detectors_done',
          weekly: latest?.weekly,
          weeksAgo: latest?.weeksAgo ?? 0,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      emit(AuditError(userFacingError(e)));
    }
  }

  Future<void> _onResolveAlert(
    ResolveAlertRequested event,
    Emitter<AuditState> emit,
  ) async {
    if (state is! AuditLoaded) return;
    try {
      final updated = await _repository.resolveAlert(
        event.id,
        isResolved: event.isResolved,
      );
      // The state may have changed while the request was in flight.
      final current = state;
      if (emit.isDone || current is! AuditLoaded) return;
      emit(
        current.copyWith(
          alerts: current.alerts
              .map((a) => a.id == updated.id ? updated : a)
              .toList(),
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      emit(AuditError(userFacingError(e)));
    }
  }

  Future<void> _onLoadWeeklyReport(
    LoadWeeklyReport event,
    Emitter<AuditState> emit,
  ) async {
    if (state is! AuditLoaded) return;
    try {
      final weekly = await _repository.getWeeklyReport(
        weeksAgo: event.weeksAgo,
      );
      if (emit.isDone || state is! AuditLoaded) return;
      emit(
        (state as AuditLoaded).copyWith(
          weekly: weekly,
          weeksAgo: event.weeksAgo,
        ),
      );
    } catch (e) {
      // Keep the previous week *and* its numbers together: showing the new
      // week label over the old figures would be misleading.
      if (emit.isDone || state is! AuditLoaded) return;
      emit(
        (state as AuditLoaded).copyWith(
          message: userFacingError(e, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }
}
