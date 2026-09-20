import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/lang/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'core/utils/app_router.dart';

class KneaYerngLoanApp extends ConsumerWidget {
  const KneaYerngLoanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'KneaYerng Loan',
      theme: AppTheme.light(),
      routerConfig: router,
      supportedLocales: const [
        AppLocale.en,
        AppLocale.km,
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
      ],
    );
  }
}

