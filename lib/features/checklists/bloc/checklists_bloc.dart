import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/checklist_models.dart';
import '../data/api_checklists_repository.dart' show checklistItemsDiff;
import '../domain/checklists_repository.dart';
import 'checklists_event.dart';
import 'checklists_state.dart';

class ChecklistsBloc extends Bloc<ChecklistsEvent, ChecklistsState> {
  final ChecklistsRepository _repository;

  ChecklistsBloc(this._repository) : super(ChecklistsInitial()) {
    on<LoadChecklists>(_onLoadChecklists, transformer: restartable());
    // Mutations queue so quick taps on checkboxes never race each other.
    on<ToggleEntryRequested>(
      _onToggleEntryRequested,
      transformer: sequential(),
    );
    on<AddEntryRequested>(_onAddEntryRequested, transformer: sequential());
    on<DeleteEntryRequested>(
      _onDeleteEntryRequested,
      transformer: sequential(),
    );
    on<CreateTemplateRequested>(_onCreateTemplate, transformer: sequential());
    on<DeleteTemplateRequested>(_onDeleteTemplate, transformer: sequential());
    on<UpdateTemplateRequested>(_onUpdateTemplate, transformer: sequential());
  }

  Future<void> _onLoadChecklists(
    LoadChecklists event,
    Emitter<ChecklistsState> emit,
  ) async {
    // Keep loaded data on screen during a refresh: the shimmer is only for
    // the first load (or after an error).
    if (state is! ChecklistsLoaded) emit(ChecklistsLoading());
    try {
      final results = await Future.wait([
        _repository.getTodayRuns(),
        _repository.getTemplates(),
        _repository.getSummary(),
      ]);
      emit(
        ChecklistsLoaded(
          todayRuns: results[0] as List<ChecklistRun>,
          templates: results[1] as List<ChecklistTemplate>,
          summary: results[2] as List<ChecklistSummaryRow>,
        ),
      );
    } catch (e) {
      if (emit.isDone) return;
      final current = state;
      if (current is ChecklistsLoaded) {
        // A failed refresh keeps the checklist on screen.
        emit(
          current.copyWith(
            actionMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
            actionIsError: true,
          ),
        );
      } else {
        emit(
          ChecklistsError(userFacingError(e, fallback: ErrorKeys.loadFailed)),
        );
      }
    } finally {
      final completion = event.completion;
      if (completion != null && !completion.isCompleted) completion.complete();
    }
  }

  /// Re-fetches in parallel; templates only when they may have changed.
  Future<void> _reload(
    Emitter<ChecklistsState> emit, {
    String? msg,
    bool templates = true,
  }) async {
    final results = await Future.wait<Object>([
      _repository.getTodayRuns(),
      _repository.getSummary(),
      if (templates) _repository.getTemplates(),
    ]);
    if (emit.isDone) return;
    final current = state;
    final base = current is ChecklistsLoaded
        ? current
        : const ChecklistsLoaded(todayRuns: []);
    emit(
      base.copyWith(
        todayRuns: results[0] as List<ChecklistRun>,
        summary: results[1] as List<ChecklistSummaryRow>,
        templates: templates ? results[2] as List<ChecklistTemplate> : null,
        actionMessage: msg,
        clearAction: msg == null,
      ),
    );
  }

  /// A failed mutation keeps the loaded data and reports the error on top of
  /// it, instead of replacing the whole screen with an error state.
  void _emitFailure(Emitter<ChecklistsState> emit, Object error) {
    if (emit.isDone) return;
    final message = userFacingError(error, fallback: ErrorKeys.saveFailed);
    final current = state;
    if (current is ChecklistsLoaded) {
      emit(current.copyWith(actionMessage: message, actionIsError: true));
    } else {
      emit(ChecklistsError(message));
    }
  }

  Future<void> _onToggleEntryRequested(
    ToggleEntryRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    final before = state;
    // Optimistic: the checkbox flips at once instead of after 4 requests.
    if (before is ChecklistsLoaded) {
      emit(
        before.copyWith(
          todayRuns: [
            for (final run in before.todayRuns)
              run.id == event.runId
                  ? run.copyWith(
                      entries: [
                        for (final entry in run.entries)
                          entry.id == event.entryId
                              ? entry.copyWith(isDone: event.isDone)
                              : entry,
                      ],
                    )
                  : run,
          ],
          clearAction: true,
        ),
      );
    }
    try {
      await _repository.toggleEntry(
        runId: event.runId,
        entryId: event.entryId,
        isDone: event.isDone,
      );
      await _reload(emit, templates: false);
    } catch (e) {
      if (emit.isDone) return;
      if (before is ChecklistsLoaded && state is ChecklistsLoaded) {
        // Roll the checkbox back.
        emit(
          (state as ChecklistsLoaded).copyWith(
            todayRuns: before.todayRuns,
            actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
            actionIsError: true,
          ),
        );
      } else {
        _emitFailure(emit, e);
      }
    }
  }

  Future<void> _onAddEntryRequested(
    AddEntryRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    try {
      await _repository.addRunEntry(runId: event.runId, text: event.text);
      await _reload(emit, templates: false);
    } catch (e) {
      _emitFailure(emit, e);
    }
  }

  Future<void> _onDeleteEntryRequested(
    DeleteEntryRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    try {
      await _repository.deleteRunEntry(
        runId: event.runId,
        entryId: event.entryId,
      );
      await _reload(emit, templates: false);
    } catch (e) {
      _emitFailure(emit, e);
    }
  }

  Future<void> _onCreateTemplate(
    CreateTemplateRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    try {
      await _repository.createTemplate(
        name: event.name,
        description: event.description,
        regulationText: event.regulationText,
        regulationUrl: event.regulationUrl,
        branchId: event.branchId,
        items: event.items,
      );
      await _reload(emit, msg: 'checklists_toast_template_created');
    } catch (e) {
      _emitFailure(emit, e);
    }
  }

  Future<void> _onDeleteTemplate(
    DeleteTemplateRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    try {
      await _repository.deleteTemplate(event.id);
      await _reload(emit, msg: 'checklists_toast_template_deleted');
    } catch (e) {
      _emitFailure(emit, e);
    }
  }

  Future<void> _onUpdateTemplate(
    UpdateTemplateRequested event,
    Emitter<ChecklistsState> emit,
  ) async {
    try {
      final id = event.template.id;
      await _repository.updateTemplate(
        id: id,
        name: event.name,
        regulationText: event.regulationText,
        regulationUrl: event.regulationUrl,
        branchId: event.branchId,
      );
      final diff = checklistItemsDiff(event.template.items, event.items);
      // Item changes are independent: send them in parallel, not N+1.
      await Future.wait<void>([
        for (final itemId in diff.remove)
          _repository.deleteTemplateItem(itemId),
        for (final item in diff.add)
          _repository
              .addTemplateItem(
                templateId: id,
                text: item.text,
                position: item.position,
              )
              .then((_) {}),
      ]);
      await _reload(emit, msg: 'checklists_toast_template_updated');
    } catch (e) {
      _emitFailure(emit, e);
    }
  }
}
