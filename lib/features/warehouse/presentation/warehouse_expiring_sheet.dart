import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../domain/warehouse_models.dart';
import '../domain/warehouse_repository.dart';

/// Сроки годности (`GET /warehouse/expiring`): что истекает, сколько под
/// риском и какую уценку предлагает сервер.
Future<void> showExpiringSheet(BuildContext context) {
  final repo = context.read<WarehouseRepository>();
  final language = context.read<LanguageCubit>();
  var days = 30;
  List<ExpiringBatch>? rows;
  Object? error;
  var requested = -1;

  return LedgerBottomSheet.show<void>(
    context: context,
    title: language.translate('warehouse_expiring_title'),
    builder: (ctx, setSheetState) {
      final colors = ctx.colors;
      final textStyles = ctx.textStyles;
      String t(String key, [Map<String, Object?> p = const {}]) =>
          language.translate(key, params: p);
      String money(double v) => formatLocalizedNumber(
        ctx,
        v,
        minimumFractionDigits: 2,
        maximumFractionDigits: 2,
      );

      if (requested != days) {
        requested = days;
        rows = null;
        error = null;
        final asked = days;
        repo
            .getExpiring(days: asked)
            .then((value) {
              if (asked != days || !ctx.mounted) return;
              setSheetState(() => rows = value);
            })
            .catchError((Object e) {
              if (asked != days || !ctx.mounted) return;
              setSheetState(() => error = e);
            });
      }

      final list = rows;
      final atRisk = list?.fold<double>(0, (s, r) => s + r.atRiskAmount) ?? 0;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 6,
            children: [
              for (final d in const [7, 14, 30, 60])
                ChoiceChip(
                  key: ValueKey('expiring-days-$d'),
                  label: Text(t('warehouse_expiring_days', {'n': d})),
                  selected: days == d,
                  onSelected: (_) => setSheetState(() => days = d),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (error != null)
            Text(
              language.resolveMessage(error.toString()),
              style: textStyles.captionSans.copyWith(color: colors.accentRed),
            )
          else if (list == null)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (list.isEmpty)
            Text(
              t('warehouse_expiring_empty'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            )
          else ...[
            Text(
              t('warehouse_expiring_at_risk', {'sum': money(atRisk)}),
              style: textStyles.bodySans.copyWith(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            for (final r in list)
              Container(
                key: ValueKey('expiring-${r.batchId}'),
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: r.expired ? colors.accentRed : colors.border,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.productName,
                      style: textStyles.bodySans.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        '${formatLocalizedNumber(ctx, r.qty, maximumFractionDigits: 3)} ${r.unit}',
                        if (r.expiryDate != null)
                          formatLocalizedDateTime(
                            ctx,
                            r.expiryDate!,
                            style: LocalizedDateTimeStyle.date,
                            convertToLocal: false,
                          ),
                        r.expired
                            ? t('warehouse_expiring_expired')
                            : t('warehouse_expiring_left', {'n': r.daysLeft}),
                      ].join(' · '),
                      style: textStyles.captionSans.copyWith(
                        color: r.expired || r.daysLeft <= 3
                            ? colors.accentRed
                            : colors.textSecondary,
                      ),
                    ),
                    if (r.discountedPrice != null)
                      Text(
                        t('warehouse_expiring_discount', {
                          'pct': r.suggestedDiscount.round(),
                          'price': money(r.discountedPrice!),
                        }),
                        style: textStyles.captionSans.copyWith(
                          color: colors.accentAmber,
                        ),
                      ),
                    Text(
                      '${t('warehouse_expiring_risk')}: ${money(r.atRiskAmount)}',
                      style: textStyles.smallMono.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      );
    },
  );
}
