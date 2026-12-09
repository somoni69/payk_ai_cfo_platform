import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';

/// Тон бейджа статуса — как `VACANCY_STATUS_TONE` веба.
enum JobsTone { neutral, brand, good, bad, warn, muted }

JobsTone vacancyStatusTone(String status) => switch (status) {
  'published' => JobsTone.good,
  'moderation' => JobsTone.brand,
  'expired' || 'hidden' => JobsTone.bad,
  'paused' => JobsTone.neutral,
  _ => JobsTone.muted,
};

class JobsBadge extends StatelessWidget {
  const JobsBadge(this.label, {super.key, this.tone = JobsTone.neutral});

  final String label;
  final JobsTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = switch (tone) {
      JobsTone.good => colors.accentGreen,
      JobsTone.bad => colors.accentRed,
      JobsTone.warn => colors.accentAmber,
      JobsTone.brand => colors.brand,
      JobsTone.neutral => colors.textPrimary,
      JobsTone.muted => colors.textSecondary,
    };
    final bg = tone == JobsTone.neutral || tone == JobsTone.muted
        ? colors.surfaceNested
        : fg.withValues(alpha: 0.12);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: context.textStyles.smallSans.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

/// Сплошная карточка Ledger: белый фон и граница 1px.
class JobsCard extends StatelessWidget {
  const JobsCard({super.key, required this.child, this.onTap});

  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.border),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Плашка-предупреждение (amber/red) или подсказка.
class JobsBanner extends StatelessWidget {
  const JobsBanner(this.text, {super.key, this.tone = JobsTone.warn});

  final String text;
  final JobsTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final fg = switch (tone) {
      JobsTone.bad => colors.accentRed,
      JobsTone.good => colors.accentGreen,
      JobsTone.brand => colors.brand,
      JobsTone.warn => colors.accentAmber,
      _ => colors.textSecondary,
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: fg.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: fg.withValues(alpha: 0.3)),
      ),
      child: Text(
        text,
        style: context.textStyles.captionSans.copyWith(color: fg),
      ),
    );
  }
}

/// Загрузка / ошибка с «Повторить» / пусто — общий каркас списков.
class JobsAsync extends StatelessWidget {
  const JobsAsync({
    super.key,
    required this.loading,
    required this.error,
    required this.onRetry,
    required this.child,
  });

  final bool loading;
  final String? error;
  final Future<void> Function() onRetry;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final error = this.error;
    if (error != null) {
      final language = context.watch<LanguageCubit>();
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                language.resolveMessage(error),
                textAlign: TextAlign.center,
                style: context.textStyles.bodySans.copyWith(
                  color: context.colors.textSecondary,
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: onRetry,
                child: Text(language.translate('common_retry')),
              ),
            ],
          ),
        ),
      );
    }
    return child;
  }
}

class JobsEmpty extends StatelessWidget {
  const JobsEmpty({super.key, required this.title, this.text});

  final String title;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      child: Column(
        children: [
          Text(
            title,
            textAlign: TextAlign.center,
            style: context.textStyles.bodySans.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (text != null) ...[
            const SizedBox(height: 6),
            Text(
              text!,
              textAlign: TextAlign.center,
              style: context.textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Тост с переводом ключа или текста сервера.
void jobsToast(BuildContext context, String message) {
  final language = context.read<LanguageCubit>();
  ScaffoldMessenger.maybeOf(
    context,
  )?.showSnackBar(SnackBar(content: Text(language.resolveMessage(message))));
}

String jobsDate(
  BuildContext context,
  DateTime? value, {
  LocalizedDateTimeStyle style = LocalizedDateTimeStyle.date,
}) =>
    value == null ? '—' : formatLocalizedDateTime(context, value, style: style);

/// Текст причины/заметки — общий лист с полем ввода. null — отменено.
Future<String?> askJobsText(
  BuildContext context, {
  required String title,
  required String label,
  required String submit,
  String? hint,
  String? message,
  String initial = '',
  bool required = true,
  bool danger = false,
}) {
  final language = context.read<LanguageCubit>();
  final controller = TextEditingController(text: initial);
  return LedgerBottomSheet.show<String>(
    context: context,
    title: title,
    disposables: [controller],
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      final value = controller.text.trim();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null) ...[
            Text(
              message,
              style: ctx.textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            key: const ValueKey('jobs-text-sheet-field'),
            controller: controller,
            autofocus: true,
            minLines: 2,
            maxLines: 5,
            onChanged: (_) => setSheetState(() {}),
            decoration: InputDecoration(labelText: label, hintText: hint),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(language.translate('common_cancel')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton(
                  key: const ValueKey('jobs-text-sheet-submit'),
                  style: danger
                      ? ElevatedButton.styleFrom(
                          backgroundColor: colors.accentRed,
                          foregroundColor: colors.surface,
                        )
                      : null,
                  onPressed: required && value.isEmpty
                      ? null
                      : () => Navigator.pop(ctx, value),
                  child: Text(submit),
                ),
              ),
            ],
          ),
        ],
      );
    },
  );
}
