import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/localization/locale_number_format.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../../presentation/widgets/ledger_card.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../auth/bloc/auth_state.dart';
import '../../permissions/cubit/permissions_cubit.dart';
import '../../permissions/domain/my_permissions.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import 'loyalty_format.dart';

bool _canViewLoyalty(BuildContext context) {
  final perms = context.read<PermissionsCubit>().state.data;
  if (perms != null) {
    return perms.isDirector || perms.can('loyalty', PermAction.view);
  }
  final auth = context.read<AuthBloc>().state;
  if (auth is! AuthAuthenticated) return false;
  return switch (auth.role) {
    UserRole.owner ||
    UserRole.director ||
    UserRole.manager ||
    UserRole.accountant ||
    UserRole.viewer => true,
    _ => false,
  };
}

/// Блок программы «ПАЙК» в карточке клиента CRM (`GET /loyalty/by-client/{id}`).
class LoyaltyClientBlock extends StatefulWidget {
  const LoyaltyClientBlock({super.key, required this.clientId});

  final int clientId;

  @override
  State<LoyaltyClientBlock> createState() => _LoyaltyClientBlockState();
}

class _LoyaltyClientBlockState extends State<LoyaltyClientBlock> {
  var _done = false;
  var _hidden = false;
  var _loadSeq = 0;
  LoyaltyMember? _member;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LoyaltyClientBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clientId != widget.clientId) {
      _done = false;
      _hidden = false;
      _member = null;
      _load();
    }
  }

  Future<void> _load() async {
    final seq = ++_loadSeq;
    if (!_canViewLoyalty(context)) {
      _hidden = true;
      return;
    }
    try {
      final member = await context.read<LoyaltyRepository>().memberByClient(
        widget.clientId,
      );
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _member = member;
        _done = true;
      });
    } catch (_) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _hidden = true;
        _done = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden || !_done) return const SizedBox.shrink();
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final member = _member;

    String money(double v) => formatLocalizedNumber(
      context,
      v,
      minimumFractionDigits: 2,
      maximumFractionDigits: 2,
    );

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(TablerIcons.award, size: 16, color: colors.brand),
              const SizedBox(width: 6),
              Text(
                language.translate('loyalty_title'),
                style: textStyles.bodySans.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (member != null)
                Text(
                  loyaltyStatusLabel(language, member.status),
                  style: textStyles.captionSans.copyWith(
                    color: colors.brand,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (member == null)
            Text(
              language.translate('loyalty_crm_not_member'),
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            )
          else ...[
            _row(
              context,
              language.translate('loyalty_balance'),
              '${money(member.balance)} TJS',
            ),
            _row(
              context,
              language.translate('loyalty_spend_month'),
              '${money(member.spendMonth)} TJS',
            ),
            if (member.debt > 0)
              _row(
                context,
                language.translate('loyalty_debt'),
                '${money(member.debt)} TJS',
                valueColor: colors.accentRed,
              ),
          ],
        ],
      ),
    );
  }

  Widget _row(
    BuildContext context,
    String label,
    String value, {
    Color? valueColor,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: textStyles.smallMono.copyWith(
              fontWeight: FontWeight.w500,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Карточка затрат и обязательств «ПАЙК» на главном экране финансов (`GET /loyalty/reports/finance`).
class LoyaltyFinanceCard extends StatefulWidget {
  const LoyaltyFinanceCard({super.key});

  @override
  State<LoyaltyFinanceCard> createState() => _LoyaltyFinanceCardState();
}

class _LoyaltyFinanceCardState extends State<LoyaltyFinanceCard> {
  LoyaltyFinanceSummary? _summary;
  var _hidden = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_canViewLoyalty(context)) {
      _hidden = true;
      return;
    }
    try {
      final summary = await context.read<LoyaltyRepository>().financeSummary();
      if (!mounted) return;
      setState(() => _summary = summary);
    } catch (_) {
      if (!mounted) return;
      setState(() => _hidden = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _summary;
    if (_hidden || s == null) return const SizedBox.shrink();
    final language = context.watch<LanguageCubit>();
    final colors = context.colors;
    final textStyles = context.textStyles;

    String money(double v) =>
        '${formatLocalizedNumber(context, v, minimumFractionDigits: 2, maximumFractionDigits: 2)} TJS';
    final over = s.pct != null && s.threshold > 0 && s.pct! > s.threshold;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: LedgerCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(TablerIcons.award, size: 18, color: colors.brand),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${language.translate('loyalty_finance_title')} · ${s.month}',
                    style: textStyles.bodySans.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (s.pct != null)
                  Text(
                    '${(s.pct! * 100).toStringAsFixed(1)}%',
                    style: textStyles.bodyMono.copyWith(
                      color: over ? colors.accentRed : colors.accentGreen,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _line(
              context,
              language.translate('loyalty_rep_cost'),
              money(s.cost),
            ),
            _line(
              context,
              language.translate('loyalty_reports_burned'),
              money(s.burned),
            ),
            _line(
              context,
              language.translate('loyalty_reports_liability'),
              money(s.balance),
            ),
            if (s.onHold > 0)
              _line(
                context,
                language.translate('loyalty_on_hold'),
                money(s.onHold),
              ),
            if (s.debt > 0)
              _line(
                context,
                language.translate('loyalty_debt'),
                money(s.debt),
                color: colors.accentRed,
              ),
          ],
        ),
      ),
    );
  }

  Widget _line(
    BuildContext context,
    String label,
    String value, {
    Color? color,
  }) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: textStyles.captionSans.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
          Text(
            value,
            style: textStyles.smallMono.copyWith(
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
