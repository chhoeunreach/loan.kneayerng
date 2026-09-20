import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../../core/utils/app_router.dart';

class LoginTypeScreen extends StatelessWidget {
  const LoginTypeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(t.t('selectLoginType'))),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => context.go(AppRoutes.staffLogin),
              child: Text(t.t('staffLogin')),
            ),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: () => context.go(AppRoutes.customerLogin),
              child: Text(t.t('customerLogin')),
            ),
          ],
        ),
      ),
    );
  }
}

