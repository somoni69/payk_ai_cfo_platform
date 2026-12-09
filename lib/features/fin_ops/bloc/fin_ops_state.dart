import 'package:equatable/equatable.dart';
import '../domain/fin_ops_models.dart';
import '../../branches/domain/branch_models.dart';

abstract class FinOpsState extends Equatable {
  const FinOpsState();

  @override
  List<Object?> get props => [];
}

class FinOpsInitial extends FinOpsState {}

class FinOpsLoading extends FinOpsState {}

class FinOpsLoaded extends FinOpsState {
  final List<BankAccount> bankAccounts;
  final List<Encashment> encashments;
  final List<StoreTransfer> storeTransfers;
  final List<FinancialAid> financialAids;
  final List<Branch> branches;
  final List<BranchBalance> branchBalances;
  final List<ResponsibleOption> responsibleOptions;
  final String? message;

  /// Bumped on every completed load or mutation result so listeners (and
  /// pull-to-refresh) can tell a fresh snapshot from the previous one even
  /// when the data is identical.
  final int revision;

  const FinOpsLoaded({
    required this.bankAccounts,
    required this.encashments,
    required this.storeTransfers,
    required this.financialAids,
    required this.branches,
    this.branchBalances = const [],
    this.responsibleOptions = const [],
    this.message,
    this.revision = 0,
  });

  FinOpsLoaded copyWith({
    String? message,
    bool clearMessage = false,
    int? revision,
  }) {
    return FinOpsLoaded(
      bankAccounts: bankAccounts,
      encashments: encashments,
      storeTransfers: storeTransfers,
      financialAids: financialAids,
      branches: branches,
      branchBalances: branchBalances,
      responsibleOptions: responsibleOptions,
      message: clearMessage ? null : (message ?? this.message),
      revision: revision ?? this.revision,
    );
  }

  @override
  List<Object?> get props => [
    bankAccounts,
    encashments,
    storeTransfers,
    financialAids,
    branches,
    branchBalances,
    responsibleOptions,
    message,
    revision,
  ];
}

class FinOpsError extends FinOpsState {
  final String message;
  const FinOpsError(this.message);

  @override
  List<Object?> get props => [message];
}
