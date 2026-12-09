import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/branch_models.dart';
import '../domain/branches_repository.dart';
import 'branches_event.dart';
import 'branches_state.dart';

class BranchesBloc extends Bloc<BranchesEvent, BranchesState> {
  final BranchesRepository _repository;

  BranchesBloc(this._repository) : super(BranchesInitial()) {
    on<LoadBranches>(_onLoadBranches, transformer: restartable());
    // Mutations queue: a double tap cannot create two branches in parallel.
    on<CreateBranchRequested>(
      _onCreateBranchRequested,
      transformer: sequential(),
    );
    on<UpdateBranchRequested>(
      _onUpdateBranchRequested,
      transformer: sequential(),
    );
    on<DeleteBranchRequested>(
      _onDeleteBranchRequested,
      transformer: sequential(),
    );
  }

  int _nonce = 0;

  /// A failed mutation keeps the list on screen and reports the error.
  void _emitMutationError(Emitter<BranchesState> emit, Object error) {
    if (emit.isDone) return;
    final message = userFacingError(error, fallback: ErrorKeys.saveFailed);
    final current = state;
    if (current is BranchesLoaded) {
      emit(
        BranchesLoaded(
          branches: current.branches,
          message: message,
          isError: true,
          messageNonce: ++_nonce,
        ),
      );
    } else {
      emit(BranchesError(message));
    }
  }

  void _emitSuccess(
    Emitter<BranchesState> emit,
    List<Branch> branches,
    String message,
  ) {
    if (emit.isDone) return;
    emit(
      BranchesLoaded(
        branches: branches,
        message: message,
        messageNonce: ++_nonce,
      ),
    );
  }

  Future<void> _onLoadBranches(
    LoadBranches event,
    Emitter<BranchesState> emit,
  ) async {
    if (state is! BranchesLoaded || event.forceRefresh) {
      emit(BranchesLoading());
    }
    try {
      final branches = await _repository.getBranches();
      if (emit.isDone) return;
      emit(BranchesLoaded(branches: branches));
    } catch (e) {
      if (emit.isDone) return;
      emit(BranchesError(userFacingError(e)));
    }
  }

  Future<void> _onCreateBranchRequested(
    CreateBranchRequested event,
    Emitter<BranchesState> emit,
  ) async {
    try {
      final created = await _repository.createBranch(
        name: event.name,
        code: event.code,
        address: event.address,
        phone: event.phone,
      );
      // The create endpoint has no status field: apply "inactive" right after.
      if (!event.isActive) {
        await _repository.updateBranch(
          id: created.id,
          name: event.name,
          code: event.code,
          address: event.address,
          phone: event.phone,
          isActive: false,
        );
      }
      final branches = await _repository.getBranches();
      _emitSuccess(emit, branches, 'branches_created');
    } catch (e) {
      _emitMutationError(emit, e);
    }
  }

  Future<void> _onUpdateBranchRequested(
    UpdateBranchRequested event,
    Emitter<BranchesState> emit,
  ) async {
    try {
      await _repository.updateBranch(
        id: event.id,
        name: event.name,
        code: event.code,
        address: event.address,
        phone: event.phone,
        isActive: event.isActive,
      );
      final branches = await _repository.getBranches();
      _emitSuccess(emit, branches, 'branches_updated');
    } catch (e) {
      _emitMutationError(emit, e);
    }
  }

  Future<void> _onDeleteBranchRequested(
    DeleteBranchRequested event,
    Emitter<BranchesState> emit,
  ) async {
    try {
      await _repository.deleteBranch(event.id);
      final branches = await _repository.getBranches();
      _emitSuccess(emit, branches, 'branches_deleted');
    } catch (e) {
      _emitMutationError(emit, e);
    }
  }
}
