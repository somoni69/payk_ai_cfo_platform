import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/marketing_ai_models.dart';
import '../domain/marketing_repository.dart';

/// История версий медиа концепции (`GET /marketing/ai/concepts/{id}/media`).
/// Репозиторий берётся до открытия шита — контекст шита его не видит.
Future<void> showConceptMediaSheet(
  BuildContext context,
  MarketingRepository repo,
  MarketingConcept concept,
) {
  final language = context.read<LanguageCubit>();
  List<MarketingMediaAsset>? items;
  Object? error;
  var started = false;
  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('marketing_concept_media_history'),
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      final textStyles = ctx.textStyles;
      if (!started) {
        started = true;
        repo
            .getConceptMedia(concept.id)
            .then((value) {
              if (ctx.mounted) setSheetState(() => items = value);
            })
            .catchError((Object e) {
              if (ctx.mounted) setSheetState(() => error = e);
            });
      }
      final list = items;
      if (error != null) {
        return Text(
          language.resolveMessage(error.toString()),
          style: textStyles.captionSans.copyWith(color: colors.accentRed),
        );
      }
      if (list == null) {
        return const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      if (list.isEmpty) {
        return Text(
          language.translate('marketing_concept_media_empty'),
          style: textStyles.captionSans.copyWith(color: colors.textSecondary),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final m in list)
            Container(
              key: ValueKey('concept-media-row-${m.id}'),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: colors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    language.translate(
                      'marketing_concept_media_version',
                      params: {
                        'v': m.version,
                        'kind': language.translate(
                          'marketing_concept_media_kind_${m.kind}',
                        ),
                      },
                    ),
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    '${language.translate('marketing_concept_media_status_${m.status}')} · '
                    '${formatLocalizedDateTime(ctx, m.createdAt, style: LocalizedDateTimeStyle.dayMonthTime)}',
                    style: textStyles.captionSans.copyWith(
                      color: m.isRejected
                          ? colors.accentRed
                          : colors.textSecondary,
                    ),
                  ),
                  if (m.rejectReason != null)
                    Text(
                      m.rejectReason!,
                      style: textStyles.captionSans.copyWith(
                        color: colors.accentRed,
                      ),
                    ),
                  if (m.postText != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      m.postText!,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: textStyles.captionSans,
                    ),
                  ],
                ],
              ),
            ),
        ],
      );
    },
  );
}
