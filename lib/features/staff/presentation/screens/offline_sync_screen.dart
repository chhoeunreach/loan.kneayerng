import 'package:flutter/material.dart';
import '../../../../core/widgets/app_button.dart';

class OfflineSyncScreen extends StatelessWidget {
  const OfflineSyncScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final pendingSync = [
      {'type': 'Payment', 'desc': 'Sok Sombo - \$150.00', 'time': '10:30 AM'},
      {'type': 'Visit', 'desc': 'Keo Pich - Follow up', 'time': '11:15 AM'},
      {'type': 'GPS', 'desc': 'Location data - 45 points', 'time': 'Last hour'},
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Offline Sync')),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            color: Colors.blue.shade50,
            child: Row(
              children: [
                const Icon(Icons.cloud_off, size: 48, color: Colors.blue),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${pendingSync.length} Items Pending',
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const Text('Connect to internet to sync your data to the server.'),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              itemCount: pendingSync.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final item = pendingSync[index];
                return ListTile(
                  leading: const Icon(Icons.history),
                  title: Text(item['desc'] as String),
                  subtitle: Text('${item['type']} • ${item['time']}'),
                  trailing: const Icon(Icons.sync_problem, color: Colors.orange),
                );
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24),
            child: AppButton(
              text: 'Sync All Now',
              onPressed: () {
                // TODO: Implement Hive to Server sync
              },
            ),
          ),
        ],
      ),
    );
  }
}
