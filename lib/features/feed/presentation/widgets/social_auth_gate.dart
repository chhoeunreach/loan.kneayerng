import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../providers/auth_provider.dart';
import '../../../auth/presentation/screens/customer_login_screen.dart';
import '../../../auth/presentation/screens/customer_register_screen.dart';
import '../../../auth/presentation/widgets/telegram_login_button.dart';

/// Centralized Authentication Gate for Social Platform interactive actions.
///
/// Guests can browse all public social content freely. Any restricted action
/// (create post, react, comment, reply, share, bookmark, follow, report, block)
/// passes through [guard], preserving screen & scroll context and continuing
/// once the user authenticates.
class SocialAuthGate {
  SocialAuthGate._();

  static bool isAuthenticated(BuildContext context) {
    final auth = context.read<AuthProvider>();
    return auth.isAuthenticated;
  }

  /// Ensures the current user is authenticated before running [onAuthorized].
  /// Returns `true` when authenticated and [onAuthorized] completes; `false`
  /// when the guest chooses to continue browsing.
  static Future<bool> guard(
    BuildContext context, {
    String? actionLabel,
    FutureOr<void> Function()? onAuthorized,
  }) async {
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) {
      if (onAuthorized != null) {
        await onAuthorized();
      }
      return true;
    }

    final authenticated = await showAuthModal(
      context,
      actionLabel: actionLabel,
    );
    if (!authenticated || !context.mounted) {
      return false;
    }

    if (!context.read<AuthProvider>().isAuthenticated) {
      return false;
    }

    if (onAuthorized != null) {
      await onAuthorized();
    }
    return true;
  }

  static Future<bool> showAuthModal(
    BuildContext context, {
    String? actionLabel,
  }) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) => _SocialAuthGateSheet(actionLabel: actionLabel),
    );
    return result == true;
  }
}

class _SocialAuthGateSheet extends StatelessWidget {
  const _SocialAuthGateSheet({this.actionLabel});

  final String? actionLabel;

  Future<void> _openLogin(BuildContext sheetContext) async {
    final ok = await Navigator.of(sheetContext).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CustomerLoginScreen(returnToOrigin: true),
      ),
    );
    if (ok == true && sheetContext.mounted) {
      Navigator.of(sheetContext).pop(true);
    }
  }

  Future<void> _openRegister(BuildContext sheetContext) async {
    final ok = await Navigator.of(sheetContext).push<bool>(
      MaterialPageRoute(
        builder: (_) => const CustomerRegisterScreen(returnToOrigin: true),
      ),
    );
    if (ok == true && sheetContext.mounted) {
      Navigator.of(sheetContext).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4.5,
              decoration: BoxDecoration(
                color: const Color(0xFFD0D5DD),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFFE7F3FF),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  color: Color(0xFF1877F2),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.t('authGateTitle'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF101828),
                      ),
                    ),
                    if (actionLabel != null && actionLabel!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          actionLabel!,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF1877F2),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(false),
                icon: const Icon(Icons.close_rounded, color: Color(0xFF667085)),
                tooltip: t.t('continueBrowsing'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            t.t('authGateDescription'),
            style: const TextStyle(
              fontSize: 14,
              height: 1.45,
              color: Color(0xFF475467),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF1877F2),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _openLogin(context),
              icon: const Icon(Icons.login_rounded, size: 20),
              label: Text(
                t.t('login'),
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 48,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF101828),
                side: const BorderSide(color: Color(0xFFD0D5DD)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => _openRegister(context),
              icon: const Icon(Icons.person_add_outlined, size: 20),
              label: Text(
                t.t('createAccount'),
                style:
                    const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
          ),
          const SizedBox(height: 10),
          TelegramLoginButton(
            label: t.t('continueWithTelegram'),
            returnToOrigin: true,
            onVerified: () {
              if (context.mounted) {
                Navigator.of(context).pop(true);
              }
            },
          ),
          const SizedBox(height: 6),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              t.t('continueBrowsing'),
              style: const TextStyle(
                color: Color(0xFF667085),
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
