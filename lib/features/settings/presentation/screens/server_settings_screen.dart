import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/utils/pin_guard.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/app_text_field.dart';
import '../../../../providers/auth_provider.dart';
import '../../../../providers/server_provider.dart';

class ServerSettingsScreen extends StatefulWidget {
  const ServerSettingsScreen({super.key});

  @override
  State<ServerSettingsScreen> createState() => _ServerSettingsScreenState();
}

class _ServerSettingsScreenState extends State<ServerSettingsScreen> {
  late final TextEditingController _urlController;
  bool _saving = false;
  bool _testing = false;
  _ConnectionStatus _status = _ConnectionStatus.none;

  @override
  void initState() {
    super.initState();
    final server = context.read<ServerProvider>();
    _urlController = TextEditingController(text: server.baseUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  String _normalizeUrl(String url) {
    var trimmed = url.trim();
    if (trimmed.isNotEmpty &&
        !trimmed.startsWith('http://') &&
        !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    return trimmed;
  }

  Future<void> _testConnection() async {
    if (_testing) return;
    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      AppSnackBar.showError(context, 'Please enter a server URL');
      return;
    }

    final url = _normalizeUrl(rawUrl);
    final parsed = Uri.tryParse(url);
    if (parsed == null || !parsed.hasScheme || !parsed.hasAuthority) {
      AppSnackBar.showError(context, 'Invalid URL format');
      return;
    }

    setState(() {
      _testing = true;
      _status = _ConnectionStatus.testing;
    });

    try {
      final dio = Dio(BaseOptions(
        baseUrl: url,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Accept': 'application/json'},
      ));
      final response =
          await dio.get<dynamic>('/api/loan-management/app-settings');
      if (!mounted) return;
      setState(() {
        _status = response.statusCode != null && response.statusCode! < 500
            ? _ConnectionStatus.success
            : _ConnectionStatus.failed;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      if (e.response != null &&
          e.response!.statusCode != null &&
          e.response!.statusCode! < 500) {
        setState(() => _status = _ConnectionStatus.success);
      } else {
        setState(() => _status = _ConnectionStatus.failed);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _ConnectionStatus.failed);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _connect() async {
    if (_saving) return;
    final allowed = await verifyStaffPin(
      context,
      title: 'Change server',
      message: 'PIN required to save server',
    );
    if (!mounted || !allowed) return;

    final rawUrl = _urlController.text.trim();
    if (rawUrl.isEmpty) {
      AppSnackBar.showError(context, 'Please enter a server URL');
      return;
    }

    final url = _normalizeUrl(rawUrl);
    final parsed = Uri.tryParse(url);
    if (parsed == null || !parsed.hasScheme || !parsed.hasAuthority) {
      AppSnackBar.showError(context, 'Invalid URL format');
      return;
    }

    setState(() {
      _saving = true;
      _status = _ConnectionStatus.testing;
    });

    try {
      final dio = Dio(BaseOptions(
        baseUrl: url,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'Accept': 'application/json'},
      ));
      final response =
          await dio.get<dynamic>('/api/loan-management/app-settings');
      final connected =
          response.statusCode != null && response.statusCode! < 500;

      if (!mounted) return;

      if (connected) {
        await context.read<ServerProvider>().setBaseUrl(url);
        if (!mounted) return;
        setState(() => _status = _ConnectionStatus.success);
        AppSnackBar.showSuccess(context, 'Connected and saved');
        FocusScope.of(context).unfocus();
      } else {
        setState(() => _status = _ConnectionStatus.failed);
        AppSnackBar.showError(
            context, 'Server returned error ${response.statusCode}');
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final msg = e.response?.data is Map
          ? (e.response!.data['message'] ??
              e.response!.data['error'] ??
              e.message)
          : e.message;
      setState(() => _status = _ConnectionStatus.failed);
      AppSnackBar.showError(context, 'Connection failed: $msg');
    } catch (e) {
      if (!mounted) return;
      setState(() => _status = _ConnectionStatus.failed);
      AppSnackBar.showError(context, 'Connection failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetToDefault() async {
    if (_saving) return;
    final allowed = await verifyStaffPin(
      context,
      title: 'Reset server',
      message: 'PIN required to reset server',
    );
    if (!mounted || !allowed) return;

    setState(() => _saving = true);
    try {
      final server = context.read<ServerProvider>();
      await server.resetToDefault();
      _urlController.text = server.baseUrl;
      setState(() => _status = _ConnectionStatus.none);
      if (!mounted) return;
      AppSnackBar.showSuccess(context, 'Reset to default server');
    } catch (e) {
      if (mounted) AppSnackBar.showError(context, 'Failed to reset: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Color _statusColor() => switch (_status) {
        _ConnectionStatus.success => Colors.green.shade700,
        _ConnectionStatus.failed => Colors.red.shade700,
        _ConnectionStatus.testing => Colors.orange.shade700,
        _ConnectionStatus.none => Colors.grey,
      };

  IconData _statusIcon() => switch (_status) {
        _ConnectionStatus.success => Icons.check_circle_outline,
        _ConnectionStatus.failed => Icons.error_outline,
        _ConnectionStatus.testing => Icons.sync,
        _ConnectionStatus.none => Icons.dns_outlined,
      };

  String _statusText(ServerProvider server) => switch (_status) {
        _ConnectionStatus.success => 'Connected to server',
        _ConnectionStatus.failed => 'Connection failed',
        _ConnectionStatus.testing => 'Testing connection...',
        _ConnectionStatus.none =>
          server.isUsingCustom ? 'Using custom server' : 'Using default server',
      };

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }

    final session = context.read<AuthProvider>().session;
    if (session?.userType == 'staff') {
      context.go(AppRoutes.staffDashboard);
    } else if (session?.userType == 'customer') {
      context.go(AppRoutes.customerHome);
    } else {
      context.go(AppRoutes.customerLogin);
    }
  }

  @override
  Widget build(BuildContext context) {
    final server = context.watch<ServerProvider>();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _handleBack,
          icon: const Icon(Icons.arrow_back),
        ),
        title: const Text('Server Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Icon(_statusIcon(), size: 64, color: _statusColor()),
          const SizedBox(height: 16),
          const Text(
            'API Server',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            _statusText(server),
            style: TextStyle(
              color: _statusColor(),
              fontWeight: FontWeight.w500,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 32),
          AppTextField(
            label: 'Server URL',
            hint: 'https://example.com',
            controller: _urlController,
            keyboardType: TextInputType.url,
            prefixIcon: const Icon(Icons.link),
            suffixIcon: IconButton(
              onPressed: _testing ? null : _testConnection,
              icon: _testing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_find),
              tooltip: 'Test connection',
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Default: ${server.defaultBaseUrl}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            ),
          ),
          const SizedBox(height: 24),
          AppButton(
            text: 'Connect to Server',
            isLoading: _saving,
            onPressed: _connect,
          ),
          const SizedBox(height: 12),
          AppButton(
            text: 'Reset to Default',
            isOutlined: true,
            isLoading: _saving,
            color: Colors.red,
            onPressed: server.isUsingCustom ? _resetToDefault : null,
          ),
        ],
      ),
    );
  }
}

enum _ConnectionStatus { none, testing, success, failed }
