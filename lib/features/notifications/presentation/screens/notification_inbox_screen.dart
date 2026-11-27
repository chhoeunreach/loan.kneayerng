import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/app_formatters.dart';
import '../../../../providers/notification_provider.dart';
import '../../../../shared/widgets/state_widgets.dart';
import '../../domain/models/loan_notification_model.dart';

class NotificationInboxScreen extends StatefulWidget {
  const NotificationInboxScreen({super.key, required this.isCustomer});

  final bool isCustomer;

  @override
  State<NotificationInboxScreen> createState() =>
      _NotificationInboxScreenState();
}

class _NotificationInboxScreenState extends State<NotificationInboxScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context
          .read<NotificationProvider>()
          .refresh(isCustomer: widget.isCustomer);
    });
  }

  IconData _iconFor(String category) {
    return switch (category) {
      'chat' => Icons.chat_bubble_outline,
      'payment' => Icons.payments_outlined,
      'reminder' => Icons.alarm,
      'location_request' => Icons.location_on_outlined,
      _ => Icons.notifications_none,
    };
  }

  Color _colorFor(String category) {
    return switch (category) {
      'chat' => Colors.blue,
      'payment' => Colors.green,
      'reminder' => Colors.orange,
      'location_request' => Colors.red,
      _ => Colors.blueGrey,
    };
  }

  Future<void> _handleTap(LoanNotificationModel item) async {
    final provider = context.read<NotificationProvider>();
    if (!item.isRead) {
      await provider.markRead(
        isCustomer: widget.isCustomer,
        notificationId: item.id,
      );
    }
    if (!mounted) return;

    final threadId = int.tryParse('${item.data['thread_id'] ?? ''}') ?? 0;
    final loanId = int.tryParse('${item.data['loan_id'] ?? ''}') ?? 0;
    final requestId = int.tryParse('${item.data['request_id'] ?? ''}') ?? 0;

    if (item.category == 'chat' && threadId > 0) {
      context.push(widget.isCustomer
          ? '/customer/chats/$threadId'
          : '/staff/chats/$threadId');
    } else if (item.category == 'payment' && loanId > 0) {
      context.push(widget.isCustomer
          ? '/customer/loans/$loanId'
          : '/staff/loans/$loanId');
    } else if (item.category == 'location_request' &&
        !widget.isCustomer &&
        requestId > 0) {
      context.push(
        AppRoutes.staffGps,
        extra: {'requestId': requestId},
      );
    } else if (item.category == 'location_request' && widget.isCustomer) {
      context.go(AppRoutes.customerHome);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<NotificationProvider>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          if (provider.unreadCount > 0)
            TextButton(
              onPressed: () =>
                  provider.markAllRead(isCustomer: widget.isCustomer),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => provider.refresh(isCustomer: widget.isCustomer),
        child: Builder(
          builder: (_) {
            if (provider.loading && provider.items.isEmpty) {
              return const Center(child: CircularProgressIndicator());
            }
            if (provider.error != null && provider.items.isEmpty) {
              return ErrorStateWidget(
                message: provider.error!,
                onRetry: () => provider.refresh(isCustomer: widget.isCustomer),
              );
            }
            if (provider.items.isEmpty) {
              return const EmptyStateWidget(message: 'No notifications yet');
            }

            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: provider.items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, index) {
                final item = provider.items[index];
                final color = _colorFor(item.category);
                return Card(
                  elevation: 0,
                  color: item.isRead ? Colors.white : Colors.blue.shade50,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: item.isRead
                          ? Colors.grey.shade200
                          : Colors.blue.shade200,
                    ),
                  ),
                  child: ListTile(
                    onTap: () => _handleTap(item),
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.14),
                      child: Icon(_iconFor(item.category), color: color),
                    ),
                    title: Text(
                      item.title,
                      style: TextStyle(
                        fontWeight:
                            item.isRead ? FontWeight.w600 : FontWeight.w800,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 2),
                        Text(item.body),
                        if (item.createdAt.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            AppFormatters.formatDate(item.createdAt),
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ],
                    ),
                    trailing: item.isRead
                        ? null
                        : const Icon(Icons.circle,
                            size: 10, color: Colors.blue),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
