import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../providers/auth_provider.dart';

Future<bool> showDeviceApprovalWaitDialog(
  BuildContext context, {
  required AuthProvider auth,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (dialogContext) => _DeviceApprovalWaitDialog(auth: auth),
  );
  return result == true;
}

class _DeviceApprovalWaitDialog extends StatefulWidget {
  const _DeviceApprovalWaitDialog({required this.auth});

  final AuthProvider auth;

  @override
  State<_DeviceApprovalWaitDialog> createState() =>
      _DeviceApprovalWaitDialogState();
}

class _DeviceApprovalWaitDialogState extends State<_DeviceApprovalWaitDialog> {
  Timer? _timer;
  bool _polling = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _poll());
    unawaited(_poll());
  }

  Future<void> _poll() async {
    if (_polling || !mounted) return;
    _polling = true;
    try {
      final approved = await widget.auth.pollPendingApproval();
      if (!mounted) return;
      if (approved) {
        _timer?.cancel();
        Navigator.of(context).pop(true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      _timer?.cancel();
      setState(() => _error = e.toString());
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isRejected = _error != null;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Row(
        children: [
          Icon(
            isRejected ? Icons.gpp_bad_outlined : Icons.verified_user_outlined,
            color: isRejected ? Colors.red.shade700 : const Color(0xFF1E56A0),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              isRejected
                  ? l10n.t('approvalRejectedMessage')
                  : l10n.t('pendingApprovalTitle'),
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!isRejected) ...[
            const SizedBox(height: 8),
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              l10n.t('pendingApprovalSubtitle'),
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700, height: 1.4),
            ),
          ] else ...[
            Text(
              _error!,
              style: TextStyle(color: Colors.red.shade700, height: 1.4),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            widget.auth.clearPendingApproval();
            Navigator.of(context).pop(false);
          },
          child: Text(l10n.t('cancelWaitLabel')),
        ),
      ],
    );
  }
}
