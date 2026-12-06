import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_routes.dart';
import '../../data/repositories/auth_repository.dart';
import '../../data/repositories/trade_repository.dart';
import '../onboarding/providers/onboarding_provider.dart';

/// Busy/error state and post-sign-in navigation shared by the auth forms.
mixin AuthFormMixin<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool busy = false;
  String? errorMessage;

  /// Runs [action], showing a spinner and turning failures into a message.
  /// Returns `true` on success.
  Future<bool> runAuth(Future<void> Function() action) async {
    if (busy) return false;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      errorMessage = null;
    });
    try {
      await action();
      return true;
    } on AuthException catch (e) {
      if (mounted) setState(() => errorMessage = e.message);
      return false;
    } on TradeException catch (e) {
      if (mounted) setState(() => errorMessage = e.message);
      return false;
    } catch (_) {
      if (mounted) {
        setState(
          () => errorMessage = 'Something went wrong. Please try again.',
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Marks onboarding done and leaves the auth flow for [redirectTo].
  Future<void> finishSignIn(String? redirectTo) async {
    await ref.read(onboardingProvider.notifier).complete();
    if (!mounted) return;
    context.go(safeRedirect(redirectTo));
  }
}

/// Only in-app paths are accepted as redirect targets.
String safeRedirect(String? from) =>
    (from != null && from.startsWith('/') && !from.startsWith('//'))
    ? from
    : AppRoutes.home;
