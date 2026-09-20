import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/utils/app_formatters.dart';
import '../../../../providers/customer_providers.dart';
import '../../../../shared/widgets/state_widgets.dart';

class CustomerProfileScreen extends StatelessWidget {
  const CustomerProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<CustomerProfileProvider>();

    return Scaffold(
      appBar: AppBar(title: const Text('My Profile')),
      body: RefreshIndicator(
        onRefresh: () => provider.refresh(),
        child: Builder(
          builder: (context) {
            if (provider.loading && provider.data == null) {
              return const Center(child: CircularProgressIndicator());
            }
            if (provider.error != null && provider.data == null) {
              return ErrorStateWidget(message: provider.error!, onRetry: provider.refresh);
            }
            final profile = provider.data;
            if (profile == null) {
              return const EmptyStateWidget(message: 'No profile data');
            }

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (provider.usingSampleData)
                  SampleDataBanner(message: provider.warning, onRetry: provider.refresh),
                Center(
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundImage: profile.photo.isNotEmpty ? NetworkImage(profile.photo) : null,
                        child: profile.photo.isEmpty ? const Icon(Icons.person, size: 50) : null,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        profile.name,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        profile.khmerName,
                        style: const TextStyle(fontSize: 18, color: Colors.grey),
                      ),
                      const SizedBox(height: 8),
                      Chip(
                        label: Text(profile.status.toUpperCase()),
                        backgroundColor: profile.status == 'active' ? Colors.green.shade100 : Colors.red.shade100,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _buildSection('Personal Information', [
                  _buildInfoTile('Customer Code', profile.customerCode),
                  _buildInfoTile('Username', profile.username),
                  _buildInfoTile('Email', profile.email),
                  _buildInfoTile('Phone', profile.phone),
                  _buildInfoTile('Alternate Phone', profile.alternatePhone),
                  _buildInfoTile('Gender', profile.gender),
                  _buildInfoTile('Date of Birth', profile.dob),
                ]),
                const SizedBox(height: 24),
                _buildSection('Identity & Income', [
                  _buildInfoTile('ID Card Number', profile.idCardNumber),
                  _buildInfoTile('Passport Number', profile.passportNumber),
                  _buildInfoTile('Monthly Income', AppFormatters.formatMoney(profile.monthlyIncome, 'USD')),
                  _buildInfoTile('Workplace', profile.workplace),
                ]),
                const SizedBox(height: 24),
                _buildSection('Address', [
                  _buildInfoTile('Province', profile.province),
                  _buildInfoTile('District', profile.district),
                  _buildInfoTile('Commune', profile.commune),
                  _buildInfoTile('Village', profile.village),
                  _buildInfoTile('Detailed Address', profile.address),
                ]),
                const SizedBox(height: 24),
                _buildSection('Settings', [
                  _buildInfoTile('GPS Tracking Allowed', profile.gpsAllowed ? 'Yes' : 'No'),
                  _buildInfoTile('Last Login', AppFormatters.formatDateTime(profile.lastLogin)),
                ]),
                const SizedBox(height: 32),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildSection(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.blue),
          ),
        ),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: Colors.grey.shade200),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildInfoTile(String label, String value) {
    return ListTile(
      title: Text(label, style: const TextStyle(fontSize: 14, color: Colors.grey)),
      trailing: Text(
        value.isEmpty ? 'N/A' : value,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
    );
  }
}
