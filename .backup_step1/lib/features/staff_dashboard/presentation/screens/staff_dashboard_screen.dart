import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/lang/app_localizations.dart';
import '../../../auth/providers/auth_provider.dart';

class StaffDashboardScreen extends ConsumerWidget {
  const StaffDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = AppLocalizations.of(context);
    final session = ref.watch(authProvider).session;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Dashboard'),
        actions: [
          IconButton(
            tooltip: t.t('logout'),
            onPressed: () => ref.read(authProvider).logout(),
            icon: const Icon(Icons.logout),
          )
        ],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Hello, ${session?.user.name ?? ''}'),
            const SizedBox(height: 12),
            const Text('Next: implement staff modules (customers, loans, payments, visits, GPS, chat).'),
          ],
        ),
      ),
    );
  }
}

