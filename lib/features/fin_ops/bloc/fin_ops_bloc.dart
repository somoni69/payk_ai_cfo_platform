import 'dart:async';

import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/observability/app_error_reporter.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/fin_ops_repository.dart';
import '../../branches/domain/branches_repository.dart';
import 'fin_ops_event.dart';
import 'fin_ops_state.dart';

class FinOpsBloc extends Bloc<FinOpsEvent, FinOpsState> {
  final FinOpsRepository _repository;
  final BranchesRepository _branchesRepository;

  FinOpsBloc(this._repository, this._branchesRepository)
    : super(FinOpsInitial()) {
    // Loads restart (a pull-to-refresh supersedes a stale in-flight load);
    // mutations queue so two quick taps never race each other. `droppable()`
    // is avoided on purpose: it deadlocks `bloc.close()` under FakeAsync.
    on<LoadFinOpsData>(_onLoadFinOpsData, transformer: restartable());
    on<CreateEncashmentRequested>(
      (e, emit) => _mutate(
        emit,
        () => _repository.createEncashment(
          registerId: e.registerId,
          responsibleEmployeeId: e.responsibleEmployeeId,
          amount: e.amount,
          bankId: e.bankId,
          note: e.note,
        ),
      ),
      transformer: sequential(),
    );
    on<CreateStoreTransferRequested>(
      (e, emit) => _mutate(
        emit,
        () => _repository.createStoreTransfer(
          fromBranch: e.fromBranch,
          toBranch: e.toBranch,
          amount: e.amount,
        ),
      ),
      transformer: sequential(),
    );
    on<UpdateTransferStatusRequested>(
      (e, emit) => _mutate(
        emit,
        () => _repository.updateTransferStatus(
          transferId: e.transferId,
          status: e.status,
        ),
      ),
      transformer: sequential(),
    );
    on<CreateFinancialAidRequested>(
      (e, emit) => _mutate(
        emit,
        () => _repository.createFinancialAid(
          employeeId: e.employeeId,
          amount: e.amount,
          deductFromSalary: e.deductFromSalary,
          registerId: e.registerId,
        ),
      ),
      transformer: sequential(),
    );
    on<RepayFinancialAidRequested>(
      (e, emit) => _mutate(
        emit,
        () => _repository.repayFinancialAid(aidId: e.aidId, amount: e.amount),
      ),
      transformer: sequential(),
    );
    on<CreateBankRequested>(
      (e, emit) => _mutate(emit, () => _repository.createBank(name: e.name)),
      transformer: sequential(),
    );
    on<DeleteBankRequested>(
      (e, emit) => _mutate(emit, () => _repository.deleteBank(e.id)),
      transformer: sequential(),
    );
    on<CancelStoreTransferRequested>(
      (e, emit) =>
          _mutate(emit, () => _repository.cancelStoreTransfer(e.transferId)),
      transformer: sequential(),
    );
  }

  Future<List<T>> _optional<T>(Future<List<T>> Function() load) async {
    try {
      return await load();
    } catch (e, st) {
      unawaited(AppErrorReporter.capture(e, st, context: 'fin_ops_optional'));
      return const [];
    }
  }

  Future<void> _onLoadFinOpsData(
    LoadFinOpsData event,
    Emitter<FinOpsState> emit,
  ) async {
    // Keep the loaded data on screen during a refresh (no shimmer flash);
    // the shimmer is only for the very first load or a load after an error.
    if (state is! FinOpsLoaded) emit(FinOpsLoading());
    try {
      final results = await Future.wait<List<Object?>>([
        _repository.getBankAccounts(),
        _repository.getEncashments(),
        _repository.getStoreTransfers(),
        _repository.getFinancialAids(),
        _branchesRepository.getBranches(),
        // Balances and the responsible list are helpers for forms; a role
        // without them still sees its operations, so a failure there is
        // reported only.
        _optional(_repository.getBranchBalances),
        _optional(_repository.getResponsibleOptions),
      ]);
      if (emit.isDone) return;
      final previous = state;
      emit(
        FinOpsLoaded(
          bankAccounts: results[0].cast(),
          encashments: results[1].cast(),
          storeTransfers: results[2].cast(),
          financialAids: results[3].cast(),
          branches: results[4].cast(),
          branchBalances: results[5].cast(),
          responsibleOptions: results[6].cast(),
          revision: previous is FinOpsLoaded ? previous.revision + 1 : 0,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final current = state;
      if (current is FinOpsLoaded) {
        // A failed refresh must not wipe what the user is looking at.
        emit(
          current.copyWith(
            message: userFacingError(e),
            revision: current.revision + 1,
          ),
        );
      } else {
        emit(FinOpsError(userFacingError(e)));
      }
    }
  }

  Future<void> _mutate(
    Emitter<FinOpsState> emit,
    Future<Object?> Function() action,
  ) async {
    final before = state;
    if (before is FinOpsLoaded && before.message != null) {
      emit(before.copyWith(clearMessage: true));
    }
    try {
      await action();
      if (emit.isDone) return;
      add(const LoadFinOpsData(forceRefresh: true));
    } catch (e) {
      if (emit.isDone) return;
      final current = state;
      if (current is FinOpsLoaded) {
        emit(
          current.copyWith(
            message: userFacingError(e),
            revision: current.revision + 1,
          ),
        );
      } else {
        emit(FinOpsError(userFacingError(e)));
      }
    }
  }
}
