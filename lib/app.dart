import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/lang/app_localizations.dart';
import 'core/theme/app_theme.dart';
import 'providers/locale_provider.dart';

class KneaYerngLoanApp extends StatelessWidget {
  const KneaYerngLoanApp({super.key});

  @override
  Widget build(BuildContext context) {
    final router = context.watch<GoRouter>();
    final locale = context.watch<LocaleProvider>().locale;

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'KNEAYERNG LOAN',
      theme: AppTheme.light(),
      routerConfig: router,
      locale: locale,
      supportedLocales: const [
        AppLocale.km,
        AppLocale.en,
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) {
        // Top-level banner for "sample data" mode can be inserted later.
        return child ?? const SizedBox.shrink();
      },
    );
  }
}
