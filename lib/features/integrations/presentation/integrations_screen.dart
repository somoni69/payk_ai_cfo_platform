import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_tabler_icons/flutter_tabler_icons.dart';
import '../../../core/localization/locale_date_time_format.dart';
import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../auth/bloc/auth_state.dart';
import '../../../features/integrations/bloc/integrations_bloc.dart';
import '../../../features/integrations/bloc/integrations_event.dart';
import '../../../features/integrations/bloc/integrations_state.dart';
import '../../../features/integrations/domain/integrations_models.dart';
import '../../../features/integrations/domain/integrations_repository.dart';
import '../../../presentation/widgets/ledger_bottom_sheet.dart';
import '../../../presentation/widgets/ledger_shimmer.dart';
import 'sms_log_section.dart';

class IntegrationsScreen extends StatelessWidget {
  const IntegrationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<IntegrationsBloc>(
      create: (context) =>
          IntegrationsBloc(context.read<IntegrationsRepository>())
            ..add(LoadIntegrationsData()),
      child: const IntegrationsView(),
    );
  }
}

class IntegrationsView extends StatefulWidget {
  const IntegrationsView({super.key});

  @override
  State<IntegrationsView> createState() => _IntegrationsViewState();
}

class _IntegrationsViewState extends State<IntegrationsView> {
  static const _logPageSize = 50;

  final ScrollController _scrollController = ScrollController();
  int _visibleLogs = _logPageSize;
  int _smsLogRefreshToken = 0;

  bool _isSmsLogAdmin(BuildContext context) {
    try {
      final authState = BlocProvider.of<AuthBloc>(context, listen: true).state;
      return authState is AuthAuthenticated &&
          (authState.role == UserRole.owner ||
              authState.role == UserRole.director);
    } catch (_) {
      return false;
    }
  }

  String _formatSmsTestResult(LanguageCubit locale, SmsTestResult result) {
    if (result.ok) {
      return locale.translate('integrations_sms_test_sent');
    }
    if (result.reason == 'not_configured') {
      return locale.translate('integrations_sms_not_configured');
    }
    final extra = (result.detail != null && result.detail!.trim().isNotEmpty)
        ? result.detail!.trim()
        : (result.reason ?? '').trim();
    final base = locale.translate('integrations_sms_test_rejected');
    return extra.isEmpty ? base : '$base: $extra';
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_revealMoreLogs);
  }

  void _revealMoreLogs() {
    if (!_scrollController.hasClients ||
        _scrollController.position.extentAfter > 600) {
      return;
    }
    final total = context.read<IntegrationsBloc>().state.logs.length;
    if (_visibleLogs >= total) return;
    final next = _visibleLogs + _logPageSize;
    setState(() => _visibleLogs = next < total ? next : total);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_revealMoreLogs)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textStyles = context.textStyles;
    final localeCubit = context.watch<LanguageCubit>();
    final isAdmin = _isSmsLogAdmin(context);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          localeCubit.translate('integrations_title'),
          style: textStyles.h2Sans.copyWith(
            fontSize: 19,
            fontWeight: FontWeight.w600,
            color: colors.textPrimary,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: colors.border),
        ),
      ),
      body: MultiBlocListener(
        listeners: [
          BlocListener<IntegrationsBloc, IntegrationsState>(
            // Only newly set messages: rebuilds must not replay old toasts.
            listenWhen: (previous, current) =>
                (current.errorMessage != null &&
                    current.errorMessage != previous.errorMessage) ||
                (current.syncMessage != null &&
                    current.syncMessage != previous.syncMessage),
            listener: (context, state) {
              if (state.errorMessage != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      localeCubit.translateMessage(state.errorMessage!),
                    ),
                    backgroundColor: colors.accentRed,
                  ),
                );
              }
              if (state.syncMessage != null) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      localeCubit.translateMessage(state.syncMessage!),
                    ),
                    backgroundColor: colors.accentGreen,
                  ),
                );
              }
            },
          ),
          BlocListener<IntegrationsBloc, IntegrationsState>(
            listenWhen: (previous, current) =>
                previous.smsResult != current.smsResult &&
                current.smsResult != null,
            listener: (context, state) {
              if (mounted) {
                setState(() => _smsLogRefreshToken++);
              }
            },
          ),
        ],
        child: BlocBuilder<IntegrationsBloc, IntegrationsState>(
          buildWhen: (previous, current) =>
              previous.integrations != current.integrations ||
              previous.logs != current.logs ||
              previous.isLoading != current.isLoading ||
              previous.isSyncing != current.isSyncing,
          builder: (context, state) {
            if (state.isLoading &&
                state.integrations.isEmpty &&
                state.logs.isEmpty) {
              return const IntegrationsOverviewShimmer();
            }

            final visibleLogCount = _visibleLogs < state.logs.length
                ? _visibleLogs
                : state.logs.length;
            final toolsIndex = state.integrations.length + 1;
            final smsLogIndex = isAdmin ? toolsIndex + 1 : -1;
            final logsHeaderIndex = toolsIndex + (isAdmin ? 2 : 1);
            final logItemCount = state.logs.isEmpty ? 1 : visibleLogCount;

            return RefreshIndicator(
              onRefresh: () async {
                if (isAdmin && mounted) {
                  setState(() => _smsLogRefreshToken++);
                }
                await context.read<IntegrationsBloc>().reload();
              },
              child: ListView.builder(
                controller: _scrollController,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: logsHeaderIndex + 1 + logItemCount,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        localeCubit.translate('integrations_connected_systems'),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: colors.textPrimary,
                        ),
                      ),
                    );
                  }

                  if (index <= state.integrations.length) {
                    final integration = state.integrations[index - 1];
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12.0),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  integration.name,
                                  style: textStyles.bodySans.copyWith(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 15,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        color: integration.available
                                            ? colors.accentGreen
                                            : colors.textSecondary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      localeCubit.translate(
                                        integration.available
                                            ? 'integrations_status_active'
                                            : 'integrations_status_inactive',
                                      ),
                                      style: textStyles.captionSans.copyWith(
                                        color: colors.textSecondary,
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                            if (integration.canSync)
                              ElevatedButton.icon(
                                onPressed: state.isSyncing
                                    ? null
                                    : () {
                                        context.read<IntegrationsBloc>().add(
                                          TriggerSyncRequested(
                                            integration.system,
                                          ),
                                        );
                                      },
                                icon: const Icon(TablerIcons.refresh),
                                label: Text(
                                  localeCubit.translate('integrations_sync'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }

                  // Раздел "Диагностика и инструменты"
                  if (index == toolsIndex) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            localeCubit.translate('integrations_tools_title'),
                            style: textStyles.bodySans.copyWith(
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () => _showSmsTestModal(context),
                                icon: const Icon(TablerIcons.message_2),
                                label: Text(
                                  localeCubit.translate(
                                    'integrations_sms_test_btn',
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () => _showAiTestModal(context),
                                icon: const Icon(TablerIcons.sparkles),
                                label: Text(
                                  localeCubit.translate(
                                    'integrations_ai_test_btn',
                                  ),
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _showTelegramLinkModal(context),
                                icon: const Icon(TablerIcons.brand_telegram),
                                label: Text(
                                  localeCubit.translate(
                                    'integrations_telegram_btn',
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }

                  if (isAdmin && index == smsLogIndex) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 16),
                      child: SmsLogSection(refreshToken: _smsLogRefreshToken),
                    );
                  }

                  if (index == logsHeaderIndex) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8, bottom: 12),
                      child: Text(
                        localeCubit.translate('integrations_sync_logs'),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: colors.textPrimary,
                        ),
                      ),
                    );
                  }

                  if (state.logs.isEmpty) {
                    return Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        localeCubit.translate('integrations_empty_logs'),
                        style: textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    );
                  }

                  final logIndex = index - logsHeaderIndex - 1;
                  final log = state.logs[logIndex];
                  final isSuccess = log.success;
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10.0),
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: colors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                log.system.toUpperCase(),
                                style: textStyles.bodySans.copyWith(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14.5,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: isSuccess
                                      ? colors.accentGreen.withValues(
                                          alpha: 0.12,
                                        )
                                      : colors.accentRed.withValues(
                                          alpha: 0.12,
                                        ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  localeCubit.translate(
                                    isSuccess
                                        ? 'integrations_success'
                                        : 'integrations_error',
                                  ),
                                  style: textStyles.captionSans.copyWith(
                                    color: isSuccess
                                        ? colors.accentGreen
                                        : colors.accentRed,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (log.message != null) ...[
                            const SizedBox(height: 6),
                            Text(
                              localeCubit.translateMessage(log.message!),
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          const Divider(height: 1),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                localeCubit.translatePlural(
                                  'integrations_records_imported',
                                  log.records,
                                ),
                                style: textStyles.captionSans.copyWith(
                                  color: colors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                              Text(
                                formatLocalizedDateTime(
                                  context,
                                  log.createdAt,
                                  style: LocalizedDateTimeStyle.dayMonthTime,
                                ),
                                style: textStyles.captionSans.copyWith(
                                  color: colors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }

  void _showSmsTestModal(BuildContext context) {
    final bloc = context.read<IntegrationsBloc>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.read<LanguageCubit>();
    final phoneController = TextEditingController(text: '992');

    LedgerBottomSheet.show<void>(
      context: context,
      // Disposed after the close animation; `whenComplete` fired on pop and
      // the still-animating TextField used a disposed controller.
      disposables: [phoneController],
      title: locale.translate('integrations_sms_modal_title'),
      builder: (sheetCtx, setSheetState) {
        return BlocProvider.value(
          value: bloc,
          child: BlocBuilder<IntegrationsBloc, IntegrationsState>(
            builder: (ctx, state) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: InputDecoration(
                      labelText: locale.translate(
                        'integrations_sms_phone_label',
                      ),
                      prefixIcon: const Icon(TablerIcons.phone, size: 18),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    locale.translate('integrations_sms_test_hint'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 11.5,
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (state.smsResult != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: state.smsResult!.ok
                            ? colors.accentGreen.withValues(alpha: 0.1)
                            : colors.accentRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: state.smsResult!.ok
                              ? colors.accentGreen.withValues(alpha: 0.3)
                              : colors.accentRed.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            state.smsResult!.ok
                                ? TablerIcons.check
                                : TablerIcons.alert_circle,
                            color: state.smsResult!.ok
                                ? colors.accentGreen
                                : colors.accentRed,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _formatSmsTestResult(locale, state.smsResult!),
                              style: textStyles.captionSans.copyWith(
                                fontWeight: FontWeight.w600,
                                color: state.smsResult!.ok
                                    ? colors.accentGreen
                                    : colors.accentRed,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: state.isTestingSms
                          ? null
                          : () {
                              final raw = phoneController.text.trim();
                              if (raw.isEmpty) return;
                              final normalized =
                                  normalizeSmsTestPhone(raw) ?? raw;
                              bloc.add(TestSmsRequested(normalized));
                            },
                      icon: state.isTestingSms
                          ? SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: colors.onBrand,
                              ),
                            )
                          : const Icon(TablerIcons.send, size: 16),
                      label: Text(
                        locale.translate('integrations_sms_send_btn'),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showAiTestModal(BuildContext context) {
    final bloc = context.read<IntegrationsBloc>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.read<LanguageCubit>();

    bloc.add(const TestAiRequested());

    LedgerBottomSheet.show<void>(
      context: context,
      title: locale.translate('integrations_ai_modal_title'),
      builder: (sheetCtx, setSheetState) {
        return BlocProvider.value(
          value: bloc,
          child: BlocBuilder<IntegrationsBloc, IntegrationsState>(
            builder: (ctx, state) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (state.isTestingAi)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 8),
                      child: LedgerShimmer(child: LedgerTextBlockShimmer()),
                    )
                  else if (state.aiResult != null) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: state.aiResult!.ok
                            ? colors.accentGreen.withValues(alpha: 0.1)
                            : colors.accentRed.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: state.aiResult!.ok
                              ? colors.accentGreen.withValues(alpha: 0.3)
                              : colors.accentRed.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                state.aiResult!.ok
                                    ? TablerIcons.circle_check
                                    : TablerIcons.alert_triangle,
                                color: state.aiResult!.ok
                                    ? colors.accentGreen
                                    : colors.accentRed,
                                size: 22,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  state.aiResult!.ok
                                      ? locale.translate(
                                          'integrations_ai_status_ok',
                                        )
                                      : (state.aiResult!.error ?? "Ошибка"),
                                  style: textStyles.bodySans.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: state.aiResult!.ok
                                        ? colors.accentGreen
                                        : colors.accentRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (state.aiResult!.model != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              '${locale.translate('integrations_ai_model')}: ${state.aiResult!.model}',
                              style: textStyles.captionSans.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: state.isTestingAi
                          ? null
                          : () => bloc.add(const TestAiRequested()),
                      icon: const Icon(TablerIcons.refresh, size: 16),
                      label: Text(
                        locale.translate('dashboard_retry'),
                        style: textStyles.bodySans.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.brand,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showTelegramLinkModal(BuildContext context) {
    final bloc = context.read<IntegrationsBloc>();
    final colors = context.colors;
    final textStyles = context.textStyles;
    final locale = context.read<LanguageCubit>();

    bloc.add(const LoadTelegramLinkRequested());

    LedgerBottomSheet.show<void>(
      context: context,
      title: locale.translate('integrations_telegram_title'),
      builder: (sheetCtx, setSheetState) {
        return BlocProvider.value(
          value: bloc,
          child: BlocBuilder<IntegrationsBloc, IntegrationsState>(
            builder: (ctx, state) {
              final link = state.telegramLink;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    locale.translate('integrations_telegram_desc'),
                    style: textStyles.captionSans.copyWith(
                      color: colors.textSecondary,
                      fontSize: 12.5,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (state.isLoadingTelegramLink)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (link != null) ...[
                    if (link.connected)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.accentGreen.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              TablerIcons.circle_check,
                              color: colors.accentGreen,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                locale.translate(
                                  'integrations_telegram_connected',
                                ),
                                style: textStyles.bodySans.copyWith(
                                  color: colors.accentGreen,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.surfaceNested,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: colors.border),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: SelectableText(
                                '/start ${link.token}',
                                style: textStyles.bodyMono.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                Clipboard.setData(
                                  ClipboardData(text: '/start ${link.token}'),
                                );
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      locale.translate(
                                        'integrations_telegram_copy_token',
                                      ),
                                    ),
                                  ),
                                );
                              },
                              icon: const Icon(TablerIcons.copy, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                  const SizedBox(height: 16),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
