import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/pin_guard.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../feed/presentation/screens/video_download_playlists_screen.dart';

class LoginTypeScreen extends StatefulWidget {
  const LoginTypeScreen({super.key});

  @override
  State<LoginTypeScreen> createState() => _LoginTypeScreenState();
}

class _LoginTypeScreenState extends State<LoginTypeScreen> {
  final _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _requestStaffPin() async {
    _pinController.clear();
    final allowed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Staff access'),
        content: TextField(
          controller: _pinController,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: 'PIN',
            counterText: '',
          ),
          onSubmitted: (_) => Navigator.of(context)
              .pop(_pinController.text.trim() == staffAccessPin),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context)
                .pop(_pinController.text.trim() == staffAccessPin),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (allowed == true) {
      context.push(AppRoutes.staffLogin);
      return;
    }
    if (allowed == false) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            backgroundColor: Colors.red.shade700,
            content: const Text('Incorrect staff PIN'),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Container(
                width: 112,
                height: 112,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.12),
                      blurRadius: 22,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    'assets/images/logo.png',
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                t.t('appName'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onLongPress: _requestStaffPin,
                child: const Text(
                  'Easy Loan Management',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.grey),
                ),
              ),
              const Spacer(),
              const Text(
                'Customer Login',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              AppButton(
                text: t.t('customerLogin'),
                onPressed: () => context.push(AppRoutes.customerLogin),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => openPlaylistsWithPolicy(context),
                icon: const Icon(Icons.download_for_offline_outlined),
                label: Text(t.t('webDownloaderTitle')),
              ),
              const Spacer(),
              IconButton(
                onPressed: () async {
                  final allowed = await verifyStaffPin(
                    context,
                    title: 'Server settings',
                    message: 'PIN required to change server',
                  );
                  if (!context.mounted || !allowed) return;
                  context.push(AppRoutes.settings);
                },
                icon: const Icon(Icons.settings_outlined, color: Colors.grey),
                tooltip: 'Server Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
