import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';

/// Общие мелочи UI разделов, перенесённых из веба.

String careMoney(BuildContext context, double value) => formatLocalizedNumber(
  context,
  value,
  minimumFractionDigits: 2,
  maximumFractionDigits: 2,
);

/// «2026-12-10» → «10.12.2026»; дата со временем → «10.12 14:05» (местное).
String careDate(String? raw, {bool withTime = false}) {
  if (raw == null || raw.trim().isEmpty) return '—';
  final value = raw.trim();
  final parsed = DateTime.tryParse(value);
  if (parsed == null) return value;
  String two(int n) => n.toString().padLeft(2, '0');
  final hasTime = value.length > 10;
  if (!hasTime) {
    return '${two(parsed.day)}.${two(parsed.month)}.${parsed.year}';
  }
  final local = parsed.toLocal();
  final date = '${two(local.day)}.${two(local.month)}';
  if (!withTime) return '$date.${local.year}';
  return '$date ${two(local.hour)}:${two(local.minute)}';
}

/// «ГГГГ-ММ-ДД» для запросов.
String isoDay(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class CareLoading extends StatelessWidget {
  const CareLoading({super.key, this.rows = 3});

  final int rows;

  @override
  Widget build(BuildContext context) {
    return LedgerShimmer(
      child: Column(
        children: [
          for (var i = 0; i < rows; i++) ...[
            const LedgerCardShimmer(height: 56),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class CareError extends StatelessWidget {
  const CareError({super.key, required this.error, this.onRetry});

  final String error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final language = context.watch<LanguageCubit>();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            language.resolveMessage(error),
            style: TextStyle(color: context.colors.accentRed),
          ),
          if (onRetry != null)
            TextButton(
              onPressed: onRetry,
              child: Text(language.translate('common_retry')),
            ),
        ],
      ),
    );
  }
}

class CareEmpty extends StatelessWidget {
  const CareEmpty({super.key, required this.title, this.hint});

  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final text = context.textStyles;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Text(title, style: text.bodySans, textAlign: TextAlign.center),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(
              hint!,
              textAlign: TextAlign.center,
              style: text.captionSans.copyWith(
                color: context.colors.textSecondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Плашка-подсказка (подарок, предупреждение).
class CareNote extends StatelessWidget {
  const CareNote({
    super.key,
    required this.child,
    this.tone = CareTone.info,
    this.icon,
  });

  final Widget child;
  final CareTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = switch (tone) {
      CareTone.info => colors.brand,
      CareTone.ok => colors.accentGreen,
      CareTone.warn => colors.accentAmber,
      CareTone.bad => colors.accentRed,
      CareTone.muted => colors.textSecondary,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.25)),
      ),
      child: icon == null
          ? child
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(child: child),
              ],
            ),
    );
  }
}

enum CareTone { info, ok, warn, bad, muted }

void careSnack(BuildContext context, String message) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  messenger?.showSnackBar(SnackBar(content: Text(message)));
}

/// Небольшая метка-пилюля.
class CarePill extends StatelessWidget {
  const CarePill(this.label, {super.key, this.tone = CareTone.info});

  final String label;
  final CareTone tone;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = switch (tone) {
      CareTone.info => colors.brand,
      CareTone.ok => colors.accentGreen,
      CareTone.warn => colors.accentAmber,
      CareTone.bad => colors.accentRed,
      CareTone.muted => colors.textSecondary,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: context.textStyles.smallSans.copyWith(
          color: accent,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
