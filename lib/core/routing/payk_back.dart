import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/bloc/auth_bloc.dart';
import '../../features/auth/bloc/auth_state.dart';
import '../../features/auth/domain/app_access.dart';
import '../../features/permissions/cubit/permissions_cubit.dart';
import '../../features/permissions/domain/my_permissions.dart';

/// Возвращает домашний маршрут текущего пользователя («Панель» `/dashboard`,
/// либо доступную замену по роли / `/network` для владельца в корне сети).
String? resolveHomeFallback(BuildContext context) {
  AuthState auth;
  try {
    auth = context.read<AuthBloc>().state;
  } catch (_) {
    return '/dashboard';
  }
  if (auth is! AuthAuthenticated) return null;
  if (auth.role == UserRole.owner && auth.storeId == null) {
    return '/network';
  }

  MyPermissions? effective;
  var permissionsUnavailable = false;
  try {
    final perms = context.read<PermissionsCubit>();
    effective = perms.state.data;
    permissionsUnavailable = effective == null && perms.state.error != null;
  } catch (_) {
    // Fallback to static role matrix when PermissionsCubit is not in tree.
  }

  if (AppAccess.canOpenEffective(
    auth.role,
    '/dashboard',
    effective: effective,
    permissionsUnavailable: permissionsUnavailable,
  )) {
    return '/dashboard';
  }
  return AppAccess.deniedTarget(
    auth.role,
    effective,
    permissionsUnavailable: permissionsUnavailable,
  );
}

/// Назад по стеку. Если экрана под текущим нет, уходим на [fallback],
/// а не закрываем приложение. Без [fallback] с корня стека приложение закрывается
/// (без выхода из аккаунта).
void paykBack(BuildContext context, {String? fallback}) {
  final router = GoRouter.of(context);
  if (router.canPop()) {
    router.pop();
    return;
  }
  final path = router.state.uri.path;
  if (fallback != null && path != fallback) {
    router.go(fallback);
    return;
  }
  SystemNavigator.pop();
}

/// Перехватывает системный жест «назад».
///
/// [nested] — экран внутри нижней панели. Жест там не видит страницу
/// на корневом навигаторе и закрывает приложение. Тогда снимаем верхнюю
/// страницу корня сами.
class PaykBackScope extends StatefulWidget {
  const PaykBackScope({
    super.key,
    required this.child,
    this.fallback,
    this.nested = false,
  });

  final Widget child;
  final String? fallback;
  final bool nested;

  @override
  State<PaykBackScope> createState() => _PaykBackScopeState();
}

class _PaykBackScopeState extends State<PaykBackScope> {
  var _busy = false;

  void _onPop(bool didPop) {
    if (didPop || _busy) return;
    _busy = true;
    if (widget.nested) {
      final root = Navigator.of(context, rootNavigator: true);
      if (root.canPop()) {
        root.pop();
      } else if (widget.fallback != null) {
        GoRouter.of(context).go(widget.fallback!);
      } else {
        SystemNavigator.pop();
      }
    } else {
      paykBack(context, fallback: widget.fallback);
    }
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final canPop = widget.nested ? false : GoRouter.of(context).canPop();
    return PopScope(
      canPop: canPop,
      onPopInvokedWithResult: (didPop, _) => _onPop(didPop),
      child: widget.child,
    );
  }
}

/// Обёртка для корневых модульных маршрутов: при наличии стека работает
/// стандартный pop, а при прямом открытии (например, из пуша) «Назад» сначала
/// возвращает на «Панель», а не закрывает приложение.
class PaykHomeBackScope extends StatelessWidget {
  const PaykHomeBackScope({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return PaykBackScope(fallback: resolveHomeFallback(context), child: child);
  }
}

class PaykBackButton extends StatelessWidget {
  const PaykBackButton({super.key, this.fallback});

  final String? fallback;

  @override
  Widget build(BuildContext context) {
    final show = GoRouter.of(context).canPop() || fallback != null;
    if (!show) return const SizedBox.shrink();
    return IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      onPressed: () => paykBack(context, fallback: fallback),
      icon: const BackButtonIcon(),
    );
  }
}
