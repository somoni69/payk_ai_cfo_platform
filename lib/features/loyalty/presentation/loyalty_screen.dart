import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/localization/language_cubit.dart';
import '../../../core/theme/theme_extensions.dart';
import '../../auth/bloc/auth_bloc.dart';
import '../../auth/bloc/auth_state.dart';
import '../../auth/domain/app_access.dart';
import '../../permissions/cubit/permissions_cubit.dart';
import '../../permissions/domain/my_permissions.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';
import '../domain/store_chat_repository.dart';
import 'loyalty_claims.dart';
import 'loyalty_doc_checks.dart';
import 'loyalty_office.dart';
import 'loyalty_pos_tab.dart';
import 'loyalty_raffles.dart';
import 'loyalty_size_offers.dart';
import 'loyalty_store_chats.dart';

class LoyaltyScreen extends StatefulWidget {
  const LoyaltyScreen({super.key});

  @override
  State<LoyaltyScreen> createState() => _LoyaltyScreenState();
}

class _LoyaltyScreenState extends State<LoyaltyScreen> {
  var _loading = true;
  String? _error;
  LoyaltyProgramState? _state;
  var _openClaims = 0;
  var _chatUnread = 0;
  var _openDocChecks = 0;
  var _docChecksAllowed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = _state == null;
      _error = null;
    });
    try {
      final repo = context.read<LoyaltyRepository>();
      final state = await repo.program();
      if (!mounted) return;
      setState(() {
        _state = state;
        _loading = false;
      });
      _loadOpenClaims();
      _loadCareCounters();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _loadOpenClaims() async {
    final auth = context.read<AuthBloc>().state;
    final role = auth is AuthAuthenticated ? auth.role : UserRole.viewer;
    if (!role.canManage(AppCapability.loyalty)) return;
    try {
      final page = await context.read<LoyaltyRepository>().claims(
        status: 'open',
        page: 1,
      );
      if (!mounted) return;
      setState(() => _openClaims = page.open);
    } catch (_) {}
  }

  /// Вкладки «Чаты» и «Проверка документов»: счётчики и доступ.
  Future<void> _loadCareCounters() async {
    final StoreChatRepository chats;
    final LoyaltyCareRepository care;
    try {
      chats = context.read<StoreChatRepository>();
      care = context.read<LoyaltyCareRepository>();
    } catch (_) {
      return; // репозитории не подключены (тесты другого раздела)
    }
    try {
      final access = await care.docCheckAccess();
      if (mounted) {
        setState(() {
          _docChecksAllowed = access.allowed;
          _openDocChecks = access.counts.open;
        });
      }
    } catch (_) {}
    try {
      final unread = await chats.unread();
      if (mounted) setState(() => _chatUnread = unread);
    } catch (_) {}
  }

  String _counted(String label, int n) => n > 0 ? '$label ($n)' : label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final language = context.watch<LanguageCubit>();
    final auth = context.watch<AuthBloc>().state;
    final role = auth is AuthAuthenticated ? auth.role : UserRole.viewer;
    final perms = context.watch<PermissionsCubit>();
    final data = perms.state.data;
    final canPos = data == null
        ? role.canManage(AppCapability.loyalty)
        : data.isDirector || data.can('loyalty', PermAction.create);
    final office = switch (role) {
      UserRole.owner ||
      UserRole.director ||
      UserRole.manager ||
      UserRole.accountant ||
      UserRole.viewer => true,
      _ => false,
    };
    final canManage = role.canManage(AppCapability.loyalty);
    final canEdit =
        role == UserRole.owner ||
        role == UserRole.director ||
        data?.isDirector == true;
    final canEditSizes = data == null
        ? canPos
        : data.isDirector || data.can('loyalty', PermAction.edit);
    final canPurchases =
        office &&
        (data == null
            ? canManage
            : data.isDirector ||
                  data.can('loyalty-purchases', PermAction.view));

    final state = _state;
    final tabs = <_Tab>[
      if (canPos)
        _Tab(
          language.translate('loyalty_tab_pos'),
          state == null
              ? const SizedBox.shrink()
              : LoyaltyPosTab(
                  terminals: state.terminals,
                  programEnabled: state.program?.enabled ?? false,
                  canManage: switch (role) {
                    UserRole.owner ||
                    UserRole.director ||
                    UserRole.manager => true,
                    _ => false,
                  },
                  canEditSizes: canEditSizes,
                  codeDigits: state.codeDigits,
                ),
        ),
      if (office) ...[
        _Tab(
          language.translate('loyalty_tab_members'),
          LoyaltyMembersTab(
            canManage: canManage,
            canEdit: canEdit,
            canEditSizes: canEditSizes,
            canPurchases: canPurchases,
          ),
        ),
        _Tab(
          _counted(language.translate('loyalty_tab_chats'), _chatUnread),
          LoyaltyStoreChatsTab(
            canAct: canManage,
            onUnreadChanged: (n) {
              if (mounted && _chatUnread != n) {
                setState(() => _chatUnread = n);
              }
            },
          ),
        ),
        if (_docChecksAllowed)
          _Tab(
            _counted(language.translate('loyalty_tab_docs'), _openDocChecks),
            LoyaltyDocChecksTab(
              onOpenCountChanged: (n) {
                if (mounted && _openDocChecks != n) {
                  setState(() => _openDocChecks = n);
                }
              },
            ),
          ),
        _Tab(
          language.translate('loyalty_tab_birthdays'),
          const LoyaltyBirthdaysTab(),
        ),
        _Tab(
          language.translate('loyalty_tab_messages'),
          LoyaltyMessagesTab(canEdit: canEdit),
        ),
        if (canManage)
          _Tab(
            language.translate('loyalty_tab_sizes'),
            const LoyaltySizeOffersTab(),
          ),
        _Tab(
          language.translate('loyalty_tab_raffles'),
          LoyaltyRafflesTab(canEdit: canEdit),
        ),
        if (canManage)
          _Tab(
            _openClaims > 0
                ? '${language.translate('loyalty_tab_claims')} ($_openClaims)'
                : language.translate('loyalty_tab_claims'),
            LoyaltyClaimsTab(
              canPurchases: canPurchases,
              onOpenCountChanged: (n) {
                if (mounted && _openClaims != n) {
                  setState(() => _openClaims = n);
                }
              },
            ),
          ),
        _Tab(
          language.translate('loyalty_tab_reports'),
          LoyaltyReportsTab(canPurchases: canPurchases),
        ),
        _Tab(
          language.translate('loyalty_tab_settings'),
          state == null
              ? const SizedBox.shrink()
              : LoyaltySettingsTab(
                  state: state,
                  canEdit: canEdit,
                  onChanged: _load,
                ),
        ),
      ],
    ];

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          state?.program == null
              ? language.translate('loyalty_title')
              : language.translate(
                  'loyalty_title_named',
                  params: {'name': state!.program!.title},
                ),
        ),
      ),
      body: _loading && state == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && state == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(language.resolveMessage(_error!)),
                  TextButton(
                    onPressed: _load,
                    child: Text(language.translate('common_retry')),
                  ),
                ],
              ),
            )
          : tabs.isEmpty
          ? Center(child: Text(language.translate('loyalty_no_program')))
          : DefaultTabController(
              length: tabs.length,
              child: Column(
                children: [
                  if (state?.program != null && office)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                      child: Text(
                        '${language.translate('loyalty_stat_members')}: ${state!.members}',
                        style: context.textStyles.captionSans.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  if (tabs.length > 1)
                    TabBar(
                      isScrollable: true,
                      tabAlignment: TabAlignment.start,
                      tabs: [for (final tab in tabs) Tab(text: tab.label)],
                    ),
                  Expanded(
                    child: TabBarView(
                      children: [for (final tab in tabs) tab.child],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _Tab {
  const _Tab(this.label, this.child);

  final String label;
  final Widget child;
}
