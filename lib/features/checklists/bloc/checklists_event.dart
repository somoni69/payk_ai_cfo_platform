import 'dart:async';

import 'package:equatable/equatable.dart';

import '../domain/checklist_models.dart';

abstract class ChecklistsEvent extends Equatable {
  const ChecklistsEvent();

  @override
  List<Object?> get props => [];
}

class LoadChecklists extends ChecklistsEvent {
  final bool forceRefresh;

  /// Completed when this load settles (success or failure): lets
  /// pull-to-refresh spin for exactly as long as the request takes.
  final Completer<void>? completion;

  const LoadChecklists({this.forceRefresh = false, this.completion});

  @override
  List<Object?> get props => [forceRefresh];
}

class ToggleEntryRequested extends ChecklistsEvent {
  final String runId;
  final String entryId;
  final bool isDone;

  const ToggleEntryRequested({
    required this.runId,
    required this.entryId,
    required this.isDone,
  });

  @override
  List<Object?> get props => [runId, entryId, isDone];
}

class AddEntryRequested extends ChecklistsEvent {
  final String runId;
  final String text;

  const AddEntryRequested({required this.runId, required this.text});

  @override
  List<Object?> get props => [runId, text];
}

class DeleteEntryRequested extends ChecklistsEvent {
  final String runId;
  final String entryId;

  const DeleteEntryRequested({required this.runId, required this.entryId});

  @override
  List<Object?> get props => [runId, entryId];
}

class CreateTemplateRequested extends ChecklistsEvent {
  final String name;
  final String? description;
  final String? regulationText;
  final String? regulationUrl;
  final String? branchId;
  final List<String> items;

  const CreateTemplateRequested({
    required this.name,
    this.description,
    this.regulationText,
    this.regulationUrl,
    this.branchId,
    this.items = const [],
  });

  @override
  List<Object?> get props => [
    name,
    description,
    regulationText,
    regulationUrl,
    branchId,
    items,
  ];
}

class DeleteTemplateRequested extends ChecklistsEvent {
  final String id;

  const DeleteTemplateRequested(this.id);

  @override
  List<Object?> get props => [id];
}

/// Edit an existing template: fields, removed and added items.
class UpdateTemplateRequested extends ChecklistsEvent {
  final ChecklistTemplate template;
  final String name;
  final String? regulationText;
  final String? regulationUrl;
  final String? branchId;
  final List<({String? id, String text})> items;

  const UpdateTemplateRequested({
    required this.template,
    required this.name,
    this.regulationText,
    this.regulationUrl,
    this.branchId,
    this.items = const [],
  });

  @override
  List<Object?> get props => [
    template,
    name,
    regulationText,
    regulationUrl,
    branchId,
    items,
  ];
}
