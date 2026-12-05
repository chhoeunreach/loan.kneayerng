import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_error_helper.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/pin_guard.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../providers/auth_provider.dart';
import '../../models/auth_response_model.dart';
import '../widgets/device_approval_wait_dialog.dart';
import '../widgets/login_failure_dialog.dart';
import '../widgets/login_progress_dialog.dart';
import '../widgets/login_status_box.dart';

class StaffLoginScreen extends StatefulWidget {
  const StaffLoginScreen({super.key});

  @override
  State<StaffLoginScreen> createState() => _StaffLoginScreenState();
}

class _StaffLoginScreenState extends State<StaffLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  String? _errorMessage;
  String? _statusMessage;

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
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
          .loginStaff(
            username: _usernameController.text.trim(),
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
      context.go(AppRoutes.staffDashboard);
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
      context.go(AppRoutes.staffDashboard);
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

  Future<void> _openServerSettings() async {
    final allowed = await verifyStaffPin(
      context,
      title: 'Server settings',
      message: 'PIN required to change server',
    );
    if (!mounted || !allowed) return;
    context.push(AppRoutes.settings);
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go(AppRoutes.customerLogin);
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7F6),
      body: SafeArea(
        child: Stack(
          children: [
            const _StaffBackground(),
            Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 70, 20, 24),
                children: [
                  _StaffLoginHeader(appName: t.t('appName')),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFDDE7E4)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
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
                                color: const Color(0xFFE6F5F0),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.admin_panel_settings_outlined,
                                color: Color(0xFF087464),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.t('staffLogin'),
                                    style: const TextStyle(
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Secure access for collectors and staff',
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
                          label: t.t('emailOrUsername'),
                          hint: 'Enter your username',
                          controller: _usernameController,
                          prefixIcon: const Icon(Icons.person_outline),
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
                            color: const Color(0xFF0F766E),
                            onPressed: _submit,
                          ),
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
                  const SizedBox(height: 16),
                  const _StaffSecurityNote(),
                ],
              ),
            ),
            Positioned(
              top: 8,
              left: 4,
              child: IconButton(
                tooltip: 'Back',
                onPressed: _handleBack,
                icon: const Icon(Icons.arrow_back, color: Colors.white),
              ),
            ),
            Positioned(
              top: 8,
              right: 4,
              child: IconButton(
                tooltip: 'Server Settings',
                onPressed: _openServerSettings,
                icon: const Icon(Icons.settings_outlined, color: Colors.white),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffBackground extends StatelessWidget {
  const _StaffBackground();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: Container(
        height: 284,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF102A27),
              Color(0xFF0F766E),
              Color(0xFFD7A62B),
            ],
          ),
        ),
      ),
    );
  }
}

class _StaffLoginHeader extends StatelessWidget {
  const _StaffLoginHeader({required this.appName});

  final String appName;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Hero(
          tag: 'app-logo',
          child: Container(
            width: 82,
            height: 82,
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
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                appName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  height: 1.05,
                ),
              ),
              const SizedBox(height: 7),
              Text(
                'Easy Loan Management',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Staff tools for collection, loans, and customer follow-up.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 12.5,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StaffSecurityNote extends StatelessWidget {
  const _StaffSecurityNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFDDE7E4)),
      ),
      child: const Row(
        children: [
          Icon(Icons.shield_outlined, color: Color(0xFF0F766E), size: 19),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Staff login is hidden from customers and protected by PIN entry.',
              style: TextStyle(
                color: Color(0xFF475467),
                fontSize: 12.5,
                height: 1.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
