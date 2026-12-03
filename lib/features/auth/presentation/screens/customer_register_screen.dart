import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/locale_provider.dart';
import '../widgets/telegram_login_button.dart';

class CustomerRegisterScreen extends StatefulWidget {
  const CustomerRegisterScreen({
    super.key,
    this.returnToOrigin = false,
  });

  final bool returnToOrigin;

  @override
  State<CustomerRegisterScreen> createState() => _CustomerRegisterScreenState();
}

class _CustomerRegisterScreenState extends State<CustomerRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _errorMessage = null;
    });

    final auth = context.read<AuthProvider>();
    final t = AppLocalizations.of(context);

    try {
      await auth.registerCustomer(
        name: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        password: _passwordController.text,
      );
      if (!mounted) return;
      AppSnackBar.showSuccess(context, t.t('registrationSuccess'));
      if (widget.returnToOrigin) {
        Navigator.of(context).pop(true);
      } else {
        context.go(AppRoutes.publicFeed);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _errorMessage = e.message);
      AppSnackBar.showError(context, e.message);
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      setState(() => _errorMessage = msg);
      AppSnackBar.showError(context, msg);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    final localeProvider = context.watch<LocaleProvider>();

    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          t.t('createAccount'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        actions: [
          TextButton(
            onPressed: () => localeProvider.toggleLanguage(),
            child: Text(
              t.t('switchLanguageLabel'),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFFE7F3FF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(
                          Icons.person_add_alt_1_rounded,
                          color: Color(0xFF1877F2),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.t('createAccount'),
                              style: const TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              t.t('registerSubtitle'),
                              style: const TextStyle(
                                color: Color(0xFF667085),
                                fontSize: 12.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  AppTextField(
                    label: t.t('fullName'),
                    hint: t.t('fullName'),
                    controller: _nameController,
                    keyboardType: TextInputType.name,
                    prefixIcon: const Icon(Icons.person_outline_rounded),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? t.t('requiredField')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    label: t.t('phoneNumber'),
                    hint: '012 345 678',
                    controller: _phoneController,
                    keyboardType: TextInputType.phone,
                    prefixIcon: const Icon(Icons.phone_android_rounded),
                    validator: (v) => (v == null || v.trim().length < 6)
                        ? t.t('requiredField')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    label: t.t('password'),
                    hint: t.t('password'),
                    controller: _passwordController,
                    isPassword: true,
                    prefixIcon: const Icon(Icons.lock_outline_rounded),
                    validator: (v) => (v == null || v.length < 6)
                        ? t.t('passwordMin6')
                        : null,
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    label: t.t('confirmPassword'),
                    hint: t.t('confirmPassword'),
                    controller: _confirmPasswordController,
                    isPassword: true,
                    prefixIcon: const Icon(Icons.verified_user_outlined),
                    validator: (v) {
                      if (v == null || v.isEmpty) return t.t('requiredField');
                      if (v != _passwordController.text) {
                        return t.t('passwordsDoNotMatch');
                      }
                      return null;
                    },
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF3F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECDCA)),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: const TextStyle(
                          color: Color(0xFFB42318),
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    height: 50,
                    child: AppButton(
                      text: t.t('register'),
                      isLoading: _loading,
                      color: const Color(0xFF1877F2),
                      onPressed: _submit,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TelegramLoginButton(
                    label: t.t('continueWithTelegram'),
                    returnToOrigin: widget.returnToOrigin,
                    onVerified: widget.returnToOrigin
                        ? () {
                            if (context.mounted) Navigator.of(context).pop(true);
                          }
                        : null,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      if (widget.returnToOrigin) {
                        Navigator.of(context).pop(false);
                      } else {
                        context.go(AppRoutes.customerLogin);
                      }
                    },
                    child: Text(t.t('alreadyHaveAccount')),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
