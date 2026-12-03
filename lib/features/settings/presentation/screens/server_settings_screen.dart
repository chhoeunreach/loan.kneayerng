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
  String? _statusDetail;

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
    var trimmed = url.trim().replaceFirst(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty &&
        !trimmed.startsWith('http://') &&
        !trimmed.startsWith('https://')) {
      trimmed = 'http://$trimmed';
    }
    return trimmed;
  }

  String? _validateUrl(String rawUrl) {
    if (rawUrl.trim().isEmpty) {
      AppSnackBar.showError(context, 'Please enter a server URL');
      return null;
    }
    final url = _normalizeUrl(rawUrl);
    final parsed = Uri.tryParse(url);
    if (parsed == null ||
        !parsed.hasScheme ||
        !parsed.hasAuthority ||
        (parsed.scheme != 'http' && parsed.scheme != 'https')) {
      AppSnackBar.showError(context, 'Invalid URL format');
      return null;
    }
    return url;
  }

  Future<_ProbeResult> _probeServer(String url) async {
    final stopwatch = Stopwatch()..start();
    final dio = Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 10),
      headers: {'Accept': 'application/json'},
    ));

    try {
      final response =
          await dio.get<dynamic>('$url/api/loan-management/app-settings');
      stopwatch.stop();

      if (response.statusCode != 200 || response.data is! Map) {
        return _ProbeResult(
          success: false,
          message:
              'Invalid server response (HTTP ${response.statusCode ?? 'unknown'})',
        );
      }

      final body = Map<String, dynamic>.from(response.data as Map);
      final data = body['data'] is Map
          ? Map<String, dynamic>.from(body['data'] as Map)
          : const <String, dynamic>{};
      final isLoanApi = body['success'] == true ||
          data['app_name']?.toString() == 'LoanManagement';

      if (!isLoanApi) {
        return const _ProbeResult(
          success: false,
          message: 'Host is reachable, but is not a Loan Management API server',
        );
      }

      var socialOk = false;
      try {
        final socialRes = await dio.get<dynamic>('$url/api/social/health');
        if (socialRes.statusCode == 200 && socialRes.data is Map) {
          final socialBody = Map<String, dynamic>.from(socialRes.data as Map);
          final socialData = socialBody['data'] is Map
              ? Map<String, dynamic>.from(socialBody['data'] as Map)
              : const <String, dynamic>{};
          socialOk = socialBody['success'] == true ||
              (socialData['connected'] == true &&
                  socialData['tables_ready'] == true);
        }
      } catch (_) {
        socialOk = false;
      }

      if (!socialOk) {
        try {
          final feedRes = await dio.get<dynamic>(
            '$url/api/social/public/feed',
            queryParameters: {'limit': 1},
          );
          socialOk = feedRes.statusCode == 200 && feedRes.data is Map;
        } catch (_) {
          socialOk = false;
        }
      }

      final ms = stopwatch.elapsedMilliseconds;
      final feedNote = socialOk
          ? 'Social Module (social DB) OK'
          : 'Social Module unavailable';
      return _ProbeResult(
        success: true,
        message: 'Connected ($ms ms) • Loan API OK • $feedNote',
      );
    } on DioException catch (e) {
      stopwatch.stop();
      final statusCode = e.response?.statusCode;
      String detail;
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout) {
        detail = 'Connection timed out';
      } else if (e.response?.data is Map) {
        final map = e.response!.data as Map;
        detail = (map['message'] ?? map['error'] ?? 'HTTP $statusCode')
            .toString();
      } else if (statusCode != null) {
        detail = 'HTTP $statusCode from server';
      } else {
        detail = e.message ?? 'Network error';
      }
      return _ProbeResult(success: false, message: detail);
    } catch (e) {
      stopwatch.stop();
      return _ProbeResult(success: false, message: e.toString());
    }
  }

  Future<void> _testConnection() async {
    if (_testing || _saving) return;
    final url = _validateUrl(_urlController.text);
    if (url == null) return;

    setState(() {
      _testing = true;
      _status = _ConnectionStatus.testing;
      _statusDetail = 'Checking $url ...';
    });

    final result = await _probeServer(url);
    if (!mounted) return;

    setState(() {
      _testing = false;
      _status =
          result.success ? _ConnectionStatus.success : _ConnectionStatus.failed;
      _statusDetail = result.message;
    });

    if (result.success) {
      AppSnackBar.showSuccess(context, result.message);
    } else {
      AppSnackBar.showError(
          context, 'Connection failed: ${result.message}');
    }
  }

  Future<void> _connect() async {
    if (_saving || _testing) return;
    final allowed = await verifyStaffPin(
      context,
      title: 'Change server',
      message: 'PIN required to save server',
    );
    if (!mounted || !allowed) return;

    final url = _validateUrl(_urlController.text);
    if (url == null) return;

    setState(() {
      _saving = true;
      _status = _ConnectionStatus.testing;
      _statusDetail = 'Connecting to $url ...';
    });

    try {
      final result = await _probeServer(url);
      if (!mounted) return;

      if (result.success) {
        await context.read<ServerProvider>().setBaseUrl(url);
        if (!mounted) return;
        _urlController.text = url;
        setState(() {
          _status = _ConnectionStatus.success;
          _statusDetail = result.message;
        });
        AppSnackBar.showSuccess(context, 'Connected and saved');
        FocusScope.of(context).unfocus();
      } else {
        setState(() {
          _status = _ConnectionStatus.failed;
          _statusDetail = result.message;
        });
        AppSnackBar.showError(
            context, 'Connection failed: ${result.message}');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resetToDefault() async {
    if (_saving || _testing) return;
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
      setState(() {
        _status = _ConnectionStatus.none;
        _statusDetail = null;
      });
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
        _ConnectionStatus.success => 'Connection Success',
        _ConnectionStatus.failed => 'Connection Failed',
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
      context.go(AppRoutes.publicFeed);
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
              fontWeight: FontWeight.w600,
              fontSize: 15,
            ),
            textAlign: TextAlign.center,
          ),
          if (_statusDetail != null && _statusDetail!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: _statusColor().withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border:
                    Border.all(color: _statusColor().withValues(alpha: 0.3)),
              ),
              child: Text(
                _statusDetail!,
                style: TextStyle(
                  fontSize: 12,
                  color: _statusColor(),
                  fontWeight: FontWeight.w500,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 24),
          AppTextField(
            label: 'Server URL',
            hint: 'https://example.com',
            controller: _urlController,
            keyboardType: TextInputType.url,
            prefixIcon: const Icon(Icons.link),
            suffixIcon: IconButton(
              onPressed: (_testing || _saving) ? null : _testConnection,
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
            text: 'Test Connection',
            isOutlined: true,
            isLoading: _testing,
            icon: Icons.wifi_find,
            onPressed: (_testing || _saving) ? null : _testConnection,
          ),
          const SizedBox(height: 12),
          AppButton(
            text: 'Connect & Save Server',
            isLoading: _saving,
            icon: Icons.cloud_done_outlined,
            onPressed: (_testing || _saving) ? null : _connect,
          ),
          const SizedBox(height: 12),
          AppButton(
            text: 'Reset to Default',
            isOutlined: true,
            isLoading: _saving,
            color: Colors.red,
            onPressed: (server.isUsingCustom && !_testing && !_saving)
                ? _resetToDefault
                : null,
          ),
        ],
      ),
    );
  }
}

class _ProbeResult {
  const _ProbeResult({required this.success, required this.message});

  final bool success;
  final String message;
}

enum _ConnectionStatus { none, testing, success, failed }
