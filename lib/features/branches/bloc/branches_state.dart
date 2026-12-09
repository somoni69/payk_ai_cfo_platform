import 'package:equatable/equatable.dart';
import '../domain/branch_models.dart';

abstract class BranchesState extends Equatable {
  const BranchesState();

  @override
  List<Object?> get props => [];
}

class BranchesInitial extends BranchesState {}

class BranchesLoading extends BranchesState {}

class BranchesLoaded extends BranchesState {
  final List<Branch> branches;
  final String? message;

  /// True when [message] reports a failed mutation (the list stays visible).
  final bool isError;

  /// Bumped per message so an identical repeated message is still shown.
  final int messageNonce;

  const BranchesLoaded({
    required this.branches,
    this.message,
    this.isError = false,
    this.messageNonce = 0,
  });

  @override
  List<Object?> get props => [branches, message, isError, messageNonce];
}

class BranchesError extends BranchesState {
  final String message;
  const BranchesError(this.message);

  @override
  List<Object?> get props => [message];
}
