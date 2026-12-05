import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/pin_guard.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../providers/auth_provider.dart';
import '../../../feed/presentation/screens/video_download_playlists_screen.dart';
import '../../models/auth_response_model.dart';
import '../widgets/device_approval_wait_dialog.dart';
import '../widgets/login_failure_dialog.dart';
import '../widgets/login_progress_dialog.dart';
import '../widgets/login_status_box.dart';
import '../widgets/telegram_login_button.dart';

import 'customer_register_screen.dart';

class CustomerLoginScreen extends StatefulWidget {
  const CustomerLoginScreen({super.key, this.returnToOrigin = false});

  final bool returnToOrigin;

  @override
  State<CustomerLoginScreen> createState() => _CustomerLoginScreenState();
}

class _CustomerLoginScreenState extends State<CustomerLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _staffPinController = TextEditingController();
  bool _loading = false;
  String? _errorMessage;
  String? _statusMessage;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _staffPinController.dispose();
    super.dispose();
  }

  Future<void> _requestStaffPin() async {
    _staffPinController.clear();
    final allowed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Staff access'),
        content: TextField(
          controller: _staffPinController,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          maxLength: 4,
          decoration: const InputDecoration(
            labelText: 'PIN',
            counterText: '',
          ),
          onSubmitted: (_) => Navigator.of(context)
              .pop(_staffPinController.text.trim() == staffAccessPin),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context)
                .pop(_staffPinController.text.trim() == staffAccessPin),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (allowed == true) {
      context.push(AppRoutes.staffLogin);
    } else if (allowed == false) {
      AppSnackBar.showError(context, 'Incorrect staff PIN');
    }
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (!_formKey.currentState!.validate()) {
      setState(() => _errorMessage = 'Please fill required fields');
      AppSnackBar.showError(context, 'Please fill required fields');
      return;
    }
    setState(() {
      _loading = true;
      _errorMessage = null;
      _statusMessage = 'Signing in...';
    });
    AppSnackBar.showInfo(context, 'Signing in...');
    unawaited(showLoginProgressDialog(context));
    final auth = context.read<AuthProvider>();
    try {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await auth
          .loginCustomer(
            identifier: _identifierController.text.trim(),
            password: _passwordController.text,
          )
          .timeout(
            const Duration(seconds: 15),
            onTimeout: () => throw ApiException(
              message:
                  'Login timed out. Check the server URL and network connection.',
            ),
          );
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      setState(() => _statusMessage = 'Login successful');
      AppSnackBar.showSuccess(context, 'Login successful');
      if (widget.returnToOrigin) {
        Navigator.of(context).pop(true);
      } else {
        context.go(AppRoutes.customerHome);
      }
    } on PendingDeviceApprovalException {
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      final approved = await showDeviceApprovalWaitDialog(context, auth: auth);
      if (!mounted || !approved) {
        setState(() => _statusMessage = null);
        return;
      }
      setState(() => _statusMessage = 'Login successful');
      AppSnackBar.showSuccess(context, 'Login successful');
      if (widget.returnToOrigin) {
        Navigator.of(context).pop(true);
      } else {
        context.go(AppRoutes.customerHome);
      }
    } catch (e) {
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        final message = extractApiMessage(e);
        setState(() {
          _errorMessage = message;
          _statusMessage = null;
        });
        AppSnackBar.showError(context, message);
        await showLoginFailureDialog(context, message: message);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF6F1E7),
      body: SafeArea(
        child: Stack(
          children: [
            const _HeaderBackground(),
            Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 72, 20, 24),
                children: [
                  _HeroPanel(
                    appName: t.t('appName'),
                    onSubtitleLongPress: _requestStaffPin,
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFBF3),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE9D9AD)),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5B3404).withValues(alpha: 0.1),
                          blurRadius: 28,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF4D4),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.lock_person_outlined,
                                color: Color(0xFF9B6A00),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.t('customerLogin'),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Access your loan and payment details',
                                    style: TextStyle(
                                      color: Color(0xFF667085),
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 22),
                        AppTextField(
                          label: t.t('phoneOrId'),
                          hint: 'Phone number or customer ID',
                          controller: _identifierController,
                          keyboardType: TextInputType.text,
                          prefixIcon: const Icon(Icons.phone_android_outlined),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                        const SizedBox(height: 16),
                        AppTextField(
                          label: t.t('password'),
                          hint: 'Enter your password',
                          controller: _passwordController,
                          isPassword: true,
                          prefixIcon: const Icon(Icons.lock_outline),
                          validator: (v) =>
                              (v == null || v.isEmpty) ? 'Required' : null,
                        ),
                        const SizedBox(height: 22),
                        SizedBox(
                          height: 52,
                          child: AppButton(
                            text: t.t('login'),
                            isLoading: _loading,
                            color: const Color(0xFF111827),
                            onPressed: _submit,
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Expanded(child: Divider()),
                            Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: Text('OR',
                                  style: TextStyle(
                                      fontSize: 12, color: Colors.grey)),
                            ),
                            Expanded(child: Divider()),
                          ],
                        ),
                        const SizedBox(height: 14),
                        TelegramLoginButton(
                          label: t.t('continueWithTelegram'),
                          returnToOrigin: widget.returnToOrigin,
                          onVerified: widget.returnToOrigin
                              ? () {
                                  if (mounted) Navigator.of(context).pop(true);
                                }
                              : null,
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            if (widget.returnToOrigin) {
                              final navigator = Navigator.of(context);
                              final registered = await navigator.push<bool>(
                                MaterialPageRoute(
                                  builder: (_) => const CustomerRegisterScreen(
                                    returnToOrigin: true,
                                  ),
                                ),
                              );
                              if (!mounted) return;
                              if (registered == true) {
                                navigator.pop(true);
                              }
                            } else {
                              context.push(AppRoutes.customerRegister);
                            }
                          },
                          icon: const Icon(Icons.person_add_outlined),
                          label: Text(t.t('createAccount')),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextButton.icon(
                                onPressed: () {
                                  if (widget.returnToOrigin) {
                                    Navigator.of(context).pop(false);
                                  } else {
                                    context.go(AppRoutes.publicFeed);
                                  }
                                },
                                icon: const Icon(Icons.dynamic_feed_outlined,
                                    size: 18),
                                label: Text(
                                  t.t('browsePublicFeed'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                            Expanded(
                              child: TextButton.icon(
                                onPressed: () =>
                                    openPlaylistsWithPolicy(context),
                                icon: const Icon(
                                    Icons.download_for_offline_outlined,
                                    size: 18),
                                label: Text(
                                  t.t('webDownloaderTitle'),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (_statusMessage != null) ...[
                          const SizedBox(height: 16),
                          LoginStatusBox(
                              message: _statusMessage!, isError: false),
                        ],
                        if (_errorMessage != null) ...[
                          const SizedBox(height: 16),
                          LoginStatusBox(
                              message: _errorMessage!, isError: true),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderBackground extends StatelessWidget {
  const _HeaderBackground();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        height: 270,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF2B071B),
              Color(0xFF8F5D0B),
              Color(0xFFE2B534),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({
    required this.appName,
    required this.onSubtitleLongPress,
  });

  final String appName;
  final VoidCallback onSubtitleLongPress;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Hero(
          tag: 'app-logo',
          child: Container(
            width: 86,
            height: 86,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.18),
                  blurRadius: 20,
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
        ),
        const SizedBox(height: 16),
        Text(
          appName,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w900,
            height: 1.05,
          ),
        ),
        const SizedBox(height: 8),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: onSubtitleLongPress,
          child: Text(
            'Easy Loan Management',
            style: TextStyle(
              color: Colors.white.withValues(alpha: 0.92),
              fontSize: 15,
              height: 1.35,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Check schedules, payments, and loan status in one secure place.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.82),
            fontSize: 13,
            height: 1.35,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
