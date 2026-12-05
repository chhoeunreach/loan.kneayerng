import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/lang/app_localizations.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/notifications/domain/models/loan_notification_model.dart';
import 'providers/app_control_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/locale_provider.dart';
import 'providers/notification_provider.dart';

class KneaYerngLoanApp extends StatefulWidget {
  const KneaYerngLoanApp({super.key});

  @override
  State<KneaYerngLoanApp> createState() => _KneaYerngLoanAppState();
}

class _KneaYerngLoanAppState extends State<KneaYerngLoanApp>
    with WidgetsBindingObserver {
  String _lastChimedAlertKey = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _chimeForAlert(LoanNotificationModel? alert) {
    if (alert == null) return;
    final key = '${alert.id}:${alert.createdAt}';
    if (_lastChimedAlertKey == key) return;
    _lastChimedAlertKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !mounted) return;
    context.read<AppControlProvider>().checkAppControl();
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) {
      auth.verifyDeviceSession();
      context.read<NotificationProvider>().refresh(
            isCustomer: auth.session?.isCustomer ?? true,
            silent: true,
          );
    }
  }

  Future<void> _openUpdateUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || !uri.hasScheme) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final router = context.watch<GoRouter>();
    final locale = context.watch<LocaleProvider>().locale;
    final appControl = context.watch<AppControlProvider>();
    final notifications = context.watch<NotificationProvider>();
    final auth = context.watch<AuthProvider>();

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
      builder: (builderContext, child) {
        final controlState = appControl.state;
        final l10n = AppLocalizations.of(builderContext);
        final activeAlert = notifications.activeAlert;

        if (controlState.maintenanceMode || controlState.updateRequired) {
          return _AppBlockingGate(
            isMaintenance: controlState.maintenanceMode,
            state: controlState,
            l10n: l10n,
            checking: appControl.checking,
            onRetry: () => appControl.checkAppControl(force: true),
            onUpdate: controlState.updateUrl.isEmpty
                ? null
                : () => _openUpdateUrl(controlState.updateUrl),
          );
        }

        return Stack(
          children: [
            Column(
              children: [
                if (appControl.shouldShowOptionalBanner)
                  _OptionalUpdateBanner(
                    l10n: l10n,
                    latestVersion: controlState.latestVersion,
                    hasUrl: controlState.updateUrl.isNotEmpty,
                    onUpdate: () => _openUpdateUrl(controlState.updateUrl),
                    onDismiss: appControl.dismissOptionalUpdate,
                  ),
                Expanded(child: child ?? const SizedBox.shrink()),
              ],
            ),
            if (activeAlert != null) ...[
              Builder(builder: (overlayContext) {
                _chimeForAlert(activeAlert);
                final tid = activeAlert.threadId;
                return _AdminAlertOverlay(
                  alert: activeAlert,
                  l10n: l10n,
                  onOpenChat: (tid != null && tid > 0 && auth.isAuthenticated)
                      ? () {
                          final isCust = auth.session?.isCustomer ?? true;
                          notifications.dismissAlert(isCustomer: isCust);
                          final route = isCust
                              ? AppRoutes.customerChatDetail
                              : AppRoutes.staffChatDetail;
                          router.push(route.replaceAll(':id', '$tid'));
                        }
                      : null,
                  onDismiss: () => notifications.dismissAlert(
                    isCustomer: auth.session?.isCustomer ?? true,
                  ),
                );
              }),
            ],
          ],
        );
      },
    );
  }
}

class _OptionalUpdateBanner extends StatelessWidget {
  const _OptionalUpdateBanner({
    required this.l10n,
    required this.latestVersion,
    required this.hasUrl,
    required this.onUpdate,
    required this.onDismiss,
  });

  final AppLocalizations l10n;
  final String latestVersion;
  final bool hasUrl;
  final VoidCallback onUpdate;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFF1E3A8A),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.system_update, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${l10n.t('optionalUpdateTitle')} (v$latestVersion)',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (hasUrl)
                TextButton(
                  onPressed: onUpdate,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.amberAccent,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 28),
                  ),
                  child: Text(l10n.t('updateNowLabel')),
                ),
              IconButton(
                onPressed: onDismiss,
                icon: const Icon(Icons.close, color: Colors.white70, size: 18),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AppBlockingGate extends StatelessWidget {
  const _AppBlockingGate({
    required this.isMaintenance,
    required this.state,
    required this.l10n,
    required this.checking,
    required this.onRetry,
    this.onUpdate,
  });

  final bool isMaintenance;
  final AppControlState state;
  final AppLocalizations l10n;
  final bool checking;
  final VoidCallback onRetry;
  final VoidCallback? onUpdate;

  @override
  Widget build(BuildContext context) {
    final title = isMaintenance
        ? l10n.t('maintenanceTitle')
        : l10n.t('forceUpdateTitle');
    final fallbackSubtitle = isMaintenance
        ? l10n.t('maintenanceSubtitle')
        : l10n.t('forceUpdateSubtitle');
    final body = state.updateMessage.isNotEmpty
        ? state.updateMessage
        : fallbackSubtitle;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Card(
                elevation: 2,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircleAvatar(
                        radius: 34,
                        backgroundColor: isMaintenance
                            ? Colors.orange.shade50
                            : Colors.blue.shade50,
                        child: Icon(
                          isMaintenance
                              ? Icons.build_circle_outlined
                              : Icons.system_update_outlined,
                          size: 36,
                          color: isMaintenance
                              ? Colors.orange.shade700
                              : const Color(0xFF1E56A0),
                        ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        body,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.grey.shade700,
                          height: 1.45,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'v${state.currentVersion} → v${state.latestVersion}',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 22),
                      if (!isMaintenance && onUpdate != null) ...[
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: onUpdate,
                            icon: const Icon(Icons.download_outlined),
                            label: Text(l10n.t('updateNowLabel')),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: checking ? null : onRetry,
                          icon: checking
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.refresh),
                          label: Text(l10n.t('retryLabel')),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminAlertOverlay extends StatelessWidget {
  const _AdminAlertOverlay({
    required this.alert,
    required this.l10n,
    required this.onDismiss,
    this.onOpenChat,
  });

  final LoanNotificationModel alert;
  final AppLocalizations l10n;
  final VoidCallback onDismiss;
  final VoidCallback? onOpenChat;

  @override
  Widget build(BuildContext context) {
    final isChat = alert.isChatMessage;
    final severity = alert.severity;
    final (Color accent, IconData icon, String badgeText) = isChat
        ? (
            const Color(0xFF059669),
            Icons.chat_bubble_outline_rounded,
            l10n.t('chatMessageAlertLabel'),
          )
        : switch (severity) {
            'urgent' => (
                Colors.red.shade700,
                Icons.notification_important,
                l10n.t('alertUrgentLabel'),
              ),
            'warning' => (
                Colors.orange.shade700,
                Icons.warning_amber_rounded,
                l10n.t('alertWarningLabel'),
              ),
            'promo' => (
                const Color(0xFF7C3AED),
                Icons.campaign_outlined,
                l10n.t('alertInfoLabel'),
              ),
            _ => (
                const Color(0xFF1E56A0),
                Icons.notifications_active_outlined,
                l10n.t('alertInfoLabel'),
              ),
          };

    return Material(
      color: Colors.black54,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: Card(
              elevation: 8,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 16, color: accent),
                          const SizedBox(width: 6),
                          Text(
                            badgeText,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      alert.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      alert.body,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        color: Colors.grey.shade700,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 20),
                    if (onOpenChat != null) ...[
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          style:
                              FilledButton.styleFrom(backgroundColor: accent),
                          onPressed: onOpenChat,
                          icon: const Icon(Icons.chat_rounded, size: 18),
                          label: Text(l10n.t('openChatLabel')),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: onDismiss,
                          child: Text(l10n.t('alertDialogDismiss')),
                        ),
                      ),
                    ] else
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style:
                              FilledButton.styleFrom(backgroundColor: accent),
                          onPressed: onDismiss,
                          child: Text(l10n.t('alertDialogDismiss')),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
