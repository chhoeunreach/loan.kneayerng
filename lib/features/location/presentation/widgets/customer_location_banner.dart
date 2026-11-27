import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/network/api_error_helper.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../providers/location_request_provider.dart';
import '../../domain/models/location_request_model.dart';

class CustomerLocationBanner extends StatelessWidget {
  const CustomerLocationBanner({super.key});

  Future<void> _showConsentDialog(
    BuildContext context,
    LocationRequestModel request,
  ) async {
    final provider = context.read<LocationRequestProvider>();
    final decision = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_on, color: Colors.red),
            SizedBox(width: 8),
            Expanded(child: Text('Location Sharing Request')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              request.mode == 'live'
                  ? 'Shop staff requested live location updates for ${request.durationMinutes} minutes.'
                  : 'Shop staff requested your current location once.',
            ),
            if (request.reason.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Reason: ${request.reason}',
                style: TextStyle(color: Colors.grey.shade700),
              ),
            ],
            const SizedBox(height: 10),
            const Text(
              'You can stop sharing at any time.',
              style: TextStyle(fontSize: 12, color: Colors.grey),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'reject'),
            child: const Text('Decline', style: TextStyle(color: Colors.red)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'approve'),
            child: const Text('Allow & Share'),
          ),
        ],
      ),
    );

    if (decision == null || !context.mounted) return;
    try {
      if (decision == 'approve') {
        await provider.approveRequest(request);
        if (context.mounted) {
          AppSnackBar.showSuccess(context, 'Location shared with shop staff');
        }
      } else {
        await provider.rejectRequest(request);
        if (context.mounted) {
          AppSnackBar.showSuccess(context, 'Location request declined');
        }
      }
    } catch (e) {
      if (context.mounted) {
        AppSnackBar.showError(context, extractApiMessage(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<LocationRequestProvider>();
    final activeLive = provider.activeLiveShare;
    final pending = provider.firstPendingRequest;

    if (activeLive == null && pending == null) {
      return const SizedBox.shrink();
    }

    if (activeLive != null) {
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            const Icon(Icons.my_location, color: Colors.red),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Sharing live location with shop staff',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Colors.red,
                ),
              ),
            ),
            TextButton(
              onPressed: () => provider.stopActiveSharing(),
              child: const Text('Stop'),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Row(
        children: [
          const Icon(Icons.location_searching, color: Colors.orange),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pending!.reason.isNotEmpty
                  ? pending.reason
                  : 'Shop requested your location',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          FilledButton(
            onPressed: () => _showConsentDialog(context, pending),
            child: const Text('Review'),
          ),
        ],
      ),
    );
  }
}
