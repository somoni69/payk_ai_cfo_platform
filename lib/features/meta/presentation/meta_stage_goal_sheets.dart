import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/ledger_buttons.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/confirm_dialog.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/meta_models.dart';
import '../domain/meta_repository.dart';

const kMetaStageKinds = <String>['normal', 'won', 'lost'];
const kMetaStageColors = <String>[
  '#362CD1',
  '#17795E',
  '#B7791F',
  '#C0392B',
  '#5A6072',
];

/// Поменять местами соседние этапы и вернуть новый порядок id.
List<int> moveStageIds(List<MetaStage> stages, int index, int delta) {
  final ids = [for (final s in stages) s.id];
  final target = index + delta;
  if (target < 0 || target >= ids.length) return ids;
  final current = ids[index];
  ids[index] = ids[target];
  ids[target] = current;
  return ids;
}

/// Этапы воронки чатов: добавить, переименовать, тип, порядок, удалить.
/// Возвращает true, если что-то изменилось.
Future<bool?> showMetaStagesSheet(
  BuildContext context,
  MetaRepository repo,
  List<MetaStage> initial,
) {
  final language = context.read<LanguageCubit>();
  var stages = [...initial];
  var busy = false;
  var changed = false;
  String? error;

  return LedgerBottomSheet.show<bool>(
    context: context,
    title: language.translate('meta_stages_title'),
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      String t(String key, [Map<String, Object?> p = const {}]) =>
          language.translate(key, params: p);

      Future<void> run(Future<void> Function() action) async {
        if (busy) return;
        setSheetState(() {
          busy = true;
          error = null;
        });
        try {
          await action();
          stages = await repo.getStages();
          changed = true;
        } catch (e) {
          error = language.resolveMessage(e.toString());
        } finally {
          busy = false;
          if (ctx.mounted) setSheetState(() {});
        }
      }

      Future<void> edit([MetaStage? stage]) async {
        final result = await _askStage(ctx, language, stage);
        if (result == null) return;
        await run(() async {
          if (stage == null) {
            await repo.createStage(
              name: result.name,
              color: result.color,
              kind: result.kind,
            );
          } else {
            await repo.updateStage(
              stage.id,
              name: result.name,
              color: result.color,
              kind: result.kind,
            );
          }
        });
      }

      Future<void> remove(MetaStage stage) async {
        final ok = await showConfirmDialog(
          ctx,
          title: t('meta_stages_delete_title'),
          message: t('meta_stages_delete_msg', {'name': stage.name}),
        );
        if (ok) await run(() => repo.deleteStage(stage.id));
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(error!, style: TextStyle(color: colors.accentRed)),
            ),
          for (var i = 0; i < stages.length; i++)
            ListTile(
              key: ValueKey('meta-stage-${stages[i].id}'),
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 8,
                backgroundColor: _hex(stages[i].color, colors.brand),
              ),
              title: Text(stages[i].name),
              subtitle: Text(t('meta_stage_kind_${stages[i].kind}')),
              onTap: busy ? null : () => edit(stages[i]),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: t('common_previous'),
                    onPressed: busy || i == 0
                        ? null
                        : () => run(
                            () =>
                                repo.reorderStages(moveStageIds(stages, i, -1)),
                          ),
                    icon: const Icon(TablerIcons.arrow_up, size: 18),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: t('common_next'),
                    onPressed: busy || i == stages.length - 1
                        ? null
                        : () => run(
                            () =>
                                repo.reorderStages(moveStageIds(stages, i, 1)),
                          ),
                    icon: const Icon(TablerIcons.arrow_down, size: 18),
                  ),
                  IconButton(
                    key: ValueKey('meta-stage-delete-${stages[i].id}'),
                    visualDensity: VisualDensity.compact,
                    tooltip: t('common_delete'),
                    onPressed: busy || stages.length <= 1
                        ? null
                        : () => remove(stages[i]),
                    icon: Icon(
                      TablerIcons.trash,
                      size: 18,
                      color: colors.accentRed,
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('meta-stage-add'),
            onPressed: busy ? null : () => edit(),
            icon: const Icon(TablerIcons.plus),
            label: Text(t('meta_stages_add')),
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(ctx, changed),
            child: Text(t('common_close')),
          ),
        ],
      );
    },
  );
}

Color _hex(String value, Color fallback) {
  final hex = value.replaceFirst('#', '');
  final parsed = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
  return parsed == null ? fallback : Color(parsed);
}

Future<({String name, String color, String kind})?> _askStage(
  BuildContext context,
  LanguageCubit language,
  MetaStage? stage,
) {
  final name = TextEditingController(text: stage?.name ?? '');
  var color = stage?.color ?? kMetaStageColors.first;
  var kind = stage?.kind ?? 'normal';
  return LedgerBottomSheet.show<({String name, String color, String kind})>(
    context: context,
    title: language.translate(
      stage == null ? 'meta_stages_add' : 'meta_stages_edit',
    ),
    disposables: [name],
    builder: (ctx, setSheetState) {
      String t(String key) => language.translate(key);
      final valid = name.text.trim().isNotEmpty;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('meta-stage-name'),
            controller: name,
            maxLength: 60,
            onChanged: (_) => setSheetState(() {}),
            decoration: InputDecoration(labelText: t('meta_stages_name')),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final c in kMetaStageColors)
                ChoiceChip(
                  label: CircleAvatar(
                    radius: 8,
                    backgroundColor: _hex(c, ctx.colors.brand),
                  ),
                  selected: color == c,
                  onSelected: (_) => setSheetState(() => color = c),
                ),
            ],
          ),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: [
              for (final k in kMetaStageKinds)
                ButtonSegment(value: k, label: Text(t('meta_stage_kind_$k'))),
            ],
            selected: {kind},
            onSelectionChanged: (v) => setSheetState(() => kind = v.first),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              key: const ValueKey('meta-stage-save'),
              onPressed: valid
                  ? () => Navigator.pop(ctx, (
                      name: name.text.trim(),
                      color: color,
                      kind: kind,
                    ))
                  : null,
              child: Text(t('common_save')),
            ),
          ),
        ],
      );
    },
  );
}

/// Планы успешных диалогов в месяц по сотрудникам (`/meta/analytics/goals`).
Future<void> showMetaGoalsSheet(BuildContext context, MetaRepository repo) {
  final language = context.read<LanguageCubit>();
  final bag = _ControllerBag();
  final controllers = bag.controllers;
  List<MetaStaff>? staff;
  Object? error;
  var started = false;
  var saving = false;

  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('meta_goals_title'),
    disposables: [bag],
    builder: (ctx, setSheetState) {
      String t(String key) => language.translate(key);
      final colors = ctx.colors;
      if (!started) {
        started = true;
        Future.wait<Object>([repo.getStaff(), repo.getGoals()])
            .then((r) {
              final people = r[0] as List<MetaStaff>;
              final plans = r[1] as Map<int, int>;
              for (final p in people) {
                controllers[p.id] = TextEditingController(
                  text: plans[p.id] == null ? '' : '${plans[p.id]}',
                );
              }
              if (ctx.mounted) setSheetState(() => staff = people);
            })
            .catchError((Object e) {
              if (ctx.mounted) setSheetState(() => error = e);
            });
      }
      final people = staff;
      if (error != null) {
        return Text(
          language.resolveMessage(error.toString()),
          style: TextStyle(color: colors.accentRed),
        );
      }
      if (people == null) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            t('meta_goals_hint'),
            style: ctx.textStyles.captionSans.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                key: ValueKey('meta-goal-${p.id}'),
                controller: controllers[p.id],
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(labelText: p.fullName),
              ),
            ),
          const SizedBox(height: 8),
          SizedBox(
            height: kLedgerModalButtonHeight,
            child: ElevatedButton(
              key: const ValueKey('meta-goals-save'),
              onPressed: saving
                  ? null
                  : () async {
                      setSheetState(() => saving = true);
                      final plans = <int, int>{
                        for (final e in controllers.entries)
                          e.key: int.tryParse(e.value.text) ?? 0,
                      };
                      try {
                        await repo.saveGoals(plans);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) {
                          setSheetState(() {
                            saving = false;
                            error = e;
                          });
                        }
                      }
                    },
              child: Text(t('common_save')),
            ),
          ),
        ],
      );
    },
  );
}

/// Контроллеры создаются после загрузки сотрудников; шит освобождает их
/// вместе с собой (после анимации закрытия).
class _ControllerBag extends ChangeNotifier {
  final controllers = <int, TextEditingController>{};

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }
}
