import 'package:equatable/equatable.dart';
import '../domain/checklist_models.dart';

abstract class ChecklistsState extends Equatable {
  const ChecklistsState();

  @override
  List<Object?> get props => [];
}

class ChecklistsInitial extends ChecklistsState {}

class ChecklistsLoading extends ChecklistsState {}

class ChecklistsLoaded extends ChecklistsState {
  final List<ChecklistRun> todayRuns;
  final List<ChecklistTemplate> templates;
  final List<ChecklistSummaryRow> summary;
  final String? actionMessage;

  /// Bumped with every new [actionMessage] so the same text can be shown
  /// twice and rebuilds never replay an old one.
  final int actionNonce;

  /// Whether [actionMessage] reports a failure.
  final bool actionIsError;

  const ChecklistsLoaded({
    required this.todayRuns,
    this.templates = const [],
    this.summary = const [],
    this.actionMessage,
    this.actionNonce = 0,
    this.actionIsError = false,
  });

  ChecklistsLoaded copyWith({
    List<ChecklistRun>? todayRuns,
    List<ChecklistTemplate>? templates,
    List<ChecklistSummaryRow>? summary,
    String? actionMessage,
    bool clearAction = false,
    bool actionIsError = false,
  }) {
    return ChecklistsLoaded(
      todayRuns: todayRuns ?? this.todayRuns,
      templates: templates ?? this.templates,
      summary: summary ?? this.summary,
      actionMessage: clearAction ? null : (actionMessage ?? this.actionMessage),
      actionNonce: actionMessage != null ? actionNonce + 1 : actionNonce,
      actionIsError: actionMessage != null
          ? actionIsError
          : (clearAction ? false : this.actionIsError),
    );
  }

  @override
  List<Object?> get props => [
    todayRuns,
    templates,
    summary,
    actionMessage,
    actionNonce,
    actionIsError,
  ];
}

class ChecklistsError extends ChecklistsState {
  final String message;
  const ChecklistsError(this.message);

  @override
  List<Object?> get props => [message];
}
