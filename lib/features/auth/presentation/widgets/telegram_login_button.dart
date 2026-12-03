import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../providers/auth_provider.dart';

class TelegramLoginButton extends StatefulWidget {
  const TelegramLoginButton({
    super.key,
    this.label = 'Continue with Telegram',
    this.compact = false,
    this.returnToOrigin = false,
    this.onVerified,
  });

  final String label;
  final bool compact;
  final bool returnToOrigin;
  final VoidCallback? onVerified;

  @override
  State<TelegramLoginButton> createState() => _TelegramLoginButtonState();
}

class _TelegramLoginButtonState extends State<TelegramLoginButton> {
  bool _loading = false;

  Future<void> _startTelegramAuth() async {
    if (_loading) return;
    setState(() => _loading = true);

    final auth = context.read<AuthProvider>();
    try {
      final init = await auth.initTelegramLogin();
      if (!mounted) return;

      final uri = Uri.tryParse(init.botDeepLink);
      if (uri != null) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }

      if (!mounted) return;
      final verified = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => _TelegramWaitDialog(loginToken: init.token),
      );

      if (!mounted) return;
      if (verified == true) {
        AppSnackBar.showSuccess(context, 'Signed in with Telegram');
        if (widget.onVerified != null) {
          widget.onVerified!();
        } else if (widget.returnToOrigin) {
          Navigator.of(context).pop(true);
        } else {
          context.go(AppRoutes.customerHome);
        }
      }
    } catch (e) {
      if (mounted) {
        AppSnackBar.showError(context, extractApiMessage(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return FilledButton.icon(
        onPressed: _loading ? null : _startTelegramAuth,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF2AABEE),
          foregroundColor: Colors.white,
        ),
        icon: _loading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.telegram, size: 18),
        label: Text(widget.label),
      );
    }

    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.icon(
        onPressed: _loading ? null : _startTelegramAuth,
        style: FilledButton.styleFrom(
          backgroundColor: const Color(0xFF2AABEE),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: _loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.white),
              )
            : const Icon(Icons.telegram),
        label: Text(
          widget.label,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    );
  }
}

class _TelegramWaitDialog extends StatefulWidget {
  const _TelegramWaitDialog({required this.loginToken});

  final String loginToken;

  @override
  State<_TelegramWaitDialog> createState() => _TelegramWaitDialogState();
}

class _TelegramWaitDialogState extends State<_TelegramWaitDialog> {
  Timer? _timer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final done = await context
          .read<AuthProvider>()
          .checkTelegramLogin(widget.loginToken);
      if (!mounted) return;
      if (done) {
        _timer?.cancel();
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _error = extractApiMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.telegram, color: Color(0xFF2AABEE)),
          SizedBox(width: 8),
          Expanded(child: Text('Confirm in Telegram')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.red))
          else ...[
            const CircularProgressIndicator(),
            const SizedBox(height: 14),
            const Text(
              'Tap "Start" and "Share Phone Number" in the Telegram bot, then return here.',
              textAlign: TextAlign.center,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}
