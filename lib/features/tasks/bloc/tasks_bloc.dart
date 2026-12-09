import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/network/user_facing_error.dart';
import '../domain/task_model.dart';
import '../domain/tasks_repository.dart';
import 'tasks_event.dart';
import 'tasks_state.dart';

class TasksBloc extends Bloc<TasksEvent, TasksState> {
  final TasksRepository _repository;

  TasksBloc(this._repository) : super(TasksLoading()) {
    on<LoadTasks>(_onLoadTasks, transformer: restartable());
    on<LoadTaskAnalytics>(_onLoadTaskAnalytics);
    on<UpdateTaskStatusRequested>(_onUpdateTaskStatusRequested);
    on<CreateTaskRequested>(_onCreateTaskRequested);
    on<UpdateTaskRequested>(_onUpdateTaskRequested, transformer: sequential());
    on<DeleteTaskRequested>(_onDeleteTaskRequested, transformer: sequential());
    on<LoadMyTasks>(_onLoadMyTasks);
    on<CreatePersonalTaskRequested>(_onCreatePersonalTask);
    on<UpdatePersonalTaskRequested>(
      _onUpdatePersonalTask,
      transformer: sequential(),
    );
    on<DeletePersonalTaskRequested>(
      _onDeletePersonalTask,
      transformer: sequential(),
    );
    on<AcknowledgeTaskRequested>(_onAcknowledgeTask, transformer: sequential());
    on<SubmitTaskRequested>(_onSubmitTask, transformer: sequential());
    on<AcceptTaskRequested>(_onAcceptTask, transformer: sequential());
    on<RejectTaskRequested>(_onRejectTask, transformer: sequential());
    on<CreateProjectRequested>(_onCreateProject, transformer: sequential());
    on<UpdateProjectRequested>(_onUpdateProject, transformer: sequential());
    on<DeleteProjectRequested>(_onDeleteProject, transformer: sequential());
  }

  Future<void> _onLoadTasks(LoadTasks event, Emitter<TasksState> emit) async {
    final current = (!event.clearCache && state is TasksLoaded)
        ? state as TasksLoaded
        : null;
    if (current != null) {
      emit(current.copyWith(isRefreshing: true, clearLoadError: true));
    } else {
      emit(TasksLoading());
    }

    try {
      final reloadMeta =
          current == null || event.forceRefresh || event.clearCache;
      final Future<List<Task>> tasksFuture = _repository.getTasks();
      final Future<List<TaskProject>> projectsFuture = reloadMeta
          ? _repository.getProjects()
          : Future.value(current.projects);
      final Future<List<TaskAssignee>> assigneesFuture = reloadMeta
          ? _repository.getAssignees()
          : Future.value(current.assignees);

      final results = await Future.wait<Object>([
        tasksFuture,
        projectsFuture,
        assigneesFuture,
      ]);

      final tasks = (results[0] as List).cast<Task>();
      final projects = (results[1] as List).cast<TaskProject>();
      final assignees = (results[2] as List).cast<TaskAssignee>();
      final latest = (!event.clearCache && state is TasksLoaded)
          ? state as TasksLoaded
          : current;

      emit(
        TasksLoaded(
          tasks: tasks,
          projects: projects,
          assignees: assignees,
          overloaded: event.clearCache
              ? const []
              : (latest?.overloaded ?? const []),
          criticalPath: event.clearCache
              ? const []
              : (latest?.criticalPath ?? const []),
          myTasks: event.clearCache ? const [] : (latest?.myTasks ?? const []),
          assignedToMe: event.clearCache
              ? const []
              : (latest?.assignedToMe ?? const []),
          myTasksLoaded: event.clearCache
              ? false
              : (latest?.myTasksLoaded ?? false),
          isMyTasksLoading: event.clearCache
              ? false
              : (latest?.isMyTasksLoading ?? false),
          pendingStatusTaskIds: event.clearCache
              ? const {}
              : (latest?.pendingStatusTaskIds ?? const {}),
          lastStatusUpdateResult: event.clearCache
              ? null
              : latest?.lastStatusUpdateResult,
          isAnalyticsLoading: event.clearCache
              ? false
              : (latest?.isAnalyticsLoading ?? false),
          analyticsLoaded: event.clearCache
              ? false
              : (latest?.analyticsLoaded ?? false),
          analyticsError: event.clearCache ? null : latest?.analyticsError,
        ),
      );
    } catch (e) {
      final message = userFacingError(e, fallback: 'tasks_err_load');
      final latest = (!event.clearCache && state is TasksLoaded)
          ? state as TasksLoaded
          : current;
      if (latest != null) {
        emit(latest.copyWith(isRefreshing: false, loadError: message));
      } else {
        emit(TasksError(message));
      }
    }
  }

  Future<void> _onLoadTaskAnalytics(
    LoadTaskAnalytics event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    final current = state as TasksLoaded;
    if (current.isAnalyticsLoading) return;
    emit(current.copyWith(isAnalyticsLoading: true, clearAnalyticsError: true));

    try {
      final results = await Future.wait<Object>([
        _repository.getOverloadedAssignees(),
        _repository.getCriticalPath(),
      ]);

      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          overloaded: (results[0] as List).cast<TaskOverload>(),
          criticalPath: (results[1] as List).cast<TaskCriticalPath>(),
          isAnalyticsLoading: false,
          analyticsLoaded: true,
        ),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          isAnalyticsLoading: false,
          analyticsError: userFacingError(e, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onUpdateTaskStatusRequested(
    UpdateTaskStatusRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    final current = state as TasksLoaded;

    final targetIndex = current.tasks.indexWhere((t) => t.id == event.taskId);
    if (targetIndex == -1) return;
    final previousStatus = current.tasks[targetIndex].status;

    final pending = Set<String>.from(current.pendingStatusTaskIds)
      ..add(event.taskId);
    final optimisticTasks = List<Task>.from(current.tasks)
      ..[targetIndex] = current.tasks[targetIndex].copyWith(
        status: event.status,
      );

    emit(
      current.copyWith(
        tasks: optimisticTasks,
        pendingStatusTaskIds: pending,
        clearActionMessage: true,
      ),
    );

    try {
      final updated = await _repository.updateTaskStatus(
        event.taskId,
        event.status,
      );
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final finalTasks = [
        for (final t in latest.tasks) t.id == updated.id ? updated : t,
      ];
      final finalMyTasks = [
        for (final t in latest.myTasks) t.id == updated.id ? updated : t,
      ];
      final finalAssigned = [
        for (final t in latest.assignedToMe) t.id == updated.id ? updated : t,
      ];
      final finalPending = Set<String>.from(latest.pendingStatusTaskIds)
        ..remove(event.taskId);

      emit(
        latest.copyWith(
          tasks: finalTasks,
          myTasks: finalMyTasks,
          assignedToMe: finalAssigned,
          pendingStatusTaskIds: finalPending,
          lastStatusUpdateResult: TaskStatusUpdateResult(
            operationId: DateTime.now().millisecondsSinceEpoch.toString(),
            taskId: event.taskId,
            previousStatus: previousStatus,
            newStatus: event.status,
          ),
        ),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final rollbackPending = Set<String>.from(latest.pendingStatusTaskIds)
        ..remove(event.taskId);
      final revertedTasks = [
        for (final t in latest.tasks)
          t.id == event.taskId ? t.copyWith(status: previousStatus) : t,
      ];
      emit(
        latest.copyWith(
          tasks: revertedTasks,
          pendingStatusTaskIds: rollbackPending,
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onCreateTaskRequested(
    CreateTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    final current = state as TasksLoaded;
    try {
      final created = await _repository.createTask(event.task);
      final latest = state is TasksLoaded ? state as TasksLoaded : current;
      final existingIndex = latest.tasks.indexWhere((t) => t.id == created.id);
      final updatedTasks = existingIndex >= 0
          ? (List<Task>.from(latest.tasks)..[existingIndex] = created)
          : [created, ...latest.tasks];
      emit(
        latest.copyWith(tasks: updatedTasks, actionMessage: 'tasks_created'),
      );
    } catch (e) {
      final latest = state is TasksLoaded ? state as TasksLoaded : current;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onUpdateTaskRequested(
    UpdateTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.updateTask(event.task);
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        _updateSingleTask(
          latest,
          updated,
        ).copyWith(actionMessage: 'tasks_saved'),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onDeleteTaskRequested(
    DeleteTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      await _repository.deleteTask(event.taskId);
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          tasks: latest.tasks
              .where((t) => t.id != event.taskId)
              .toList(growable: false),
          myTasks: latest.myTasks
              .where((t) => t.id != event.taskId)
              .toList(growable: false),
          assignedToMe: latest.assignedToMe
              .where((t) => t.id != event.taskId)
              .toList(growable: false),
          actionMessage: 'tasks_deleted',
        ),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onLoadMyTasks(
    LoadMyTasks event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    final current = state as TasksLoaded;
    if (current.isMyTasksLoading) return;
    if (!event.forceRefresh && current.myTasksLoaded) return;
    emit(current.copyWith(isMyTasksLoading: true));

    try {
      final results = await Future.wait<Object>([
        _repository.getMyTasks(),
        _repository.getAssignedToMe(),
      ]);

      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          myTasks: (results[0] as List).cast<Task>(),
          assignedToMe: (results[1] as List).cast<Task>(),
          myTasksLoaded: true,
          isMyTasksLoading: false,
        ),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          isMyTasksLoading: false,
          actionMessage: userFacingError(e, fallback: ErrorKeys.loadFailed),
        ),
      );
    }
  }

  Future<void> _onCreatePersonalTask(
    CreatePersonalTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final created = await _repository.createPersonalTask(event.input);
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          myTasks: [created, ...latest.myTasks],
          actionMessage: 'tasks_created',
        ),
      );
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onUpdatePersonalTask(
    UpdatePersonalTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.updatePersonalTask(
        event.taskId,
        event.input,
      );
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final myTasks = [
        for (final t in latest.myTasks) t.id == updated.id ? updated : t,
      ];
      emit(latest.copyWith(myTasks: myTasks, actionMessage: 'tasks_saved'));
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onDeletePersonalTask(
    DeletePersonalTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      await _repository.deletePersonalTask(event.taskId);
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final myTasks = latest.myTasks
          .where((t) => t.id != event.taskId)
          .toList(growable: false);
      emit(latest.copyWith(myTasks: myTasks, actionMessage: 'tasks_deleted'));
    } catch (e) {
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(
        latest.copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onAcknowledgeTask(
    AcknowledgeTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.acknowledgeTask(event.taskId);
      if (state is! TasksLoaded) return;
      emit(_updateSingleTask(state as TasksLoaded, updated));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onSubmitTask(
    SubmitTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.submitTask(event.taskId);
      if (state is! TasksLoaded) return;
      emit(_updateSingleTask(state as TasksLoaded, updated));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onAcceptTask(
    AcceptTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.acceptTask(event.taskId);
      if (state is! TasksLoaded) return;
      emit(_updateSingleTask(state as TasksLoaded, updated));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onRejectTask(
    RejectTaskRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.rejectTask(
        event.taskId,
        reason: event.reason,
      );
      if (state is! TasksLoaded) return;
      emit(_updateSingleTask(state as TasksLoaded, updated));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onCreateProject(
    CreateProjectRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final project = await _repository.createProject(
        event.name,
        description: event.description,
      );
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      emit(latest.copyWith(projects: [...latest.projects, project]));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onUpdateProject(
    UpdateProjectRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      final updated = await _repository.updateProject(
        event.projectId,
        name: event.name,
        description: event.description,
      );
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final projects = [
        for (final p in latest.projects) p.id == updated.id ? updated : p,
      ];
      emit(latest.copyWith(projects: projects));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  Future<void> _onDeleteProject(
    DeleteProjectRequested event,
    Emitter<TasksState> emit,
  ) async {
    if (state is! TasksLoaded) return;
    try {
      await _repository.deleteProject(event.projectId);
      if (state is! TasksLoaded) return;
      final latest = state as TasksLoaded;
      final projects = latest.projects
          .where((p) => p.id != event.projectId)
          .toList(growable: false);
      emit(latest.copyWith(projects: projects));
    } catch (e) {
      if (state is! TasksLoaded) return;
      emit(
        (state as TasksLoaded).copyWith(
          actionMessage: userFacingError(e, fallback: ErrorKeys.saveFailed),
        ),
      );
    }
  }

  TasksLoaded _updateSingleTask(TasksLoaded state, Task updated) {
    final tasks = [
      for (final t in state.tasks) t.id == updated.id ? updated : t,
    ];
    final myTasks = [
      for (final t in state.myTasks) t.id == updated.id ? updated : t,
    ];
    final assignedToMe = [
      for (final t in state.assignedToMe) t.id == updated.id ? updated : t,
    ];

    return state.copyWith(
      tasks: tasks,
      myTasks: myTasks,
      assignedToMe: assignedToMe,
    );
  }
}
