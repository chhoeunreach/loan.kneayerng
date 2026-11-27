import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_error_helper.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../features/location/data/location_request_repository.dart';
import '../../../features/location/domain/models/location_request_model.dart';

class GpsTrackingScreen extends StatefulWidget {
  const GpsTrackingScreen({
    super.key,
    this.requestId,
    this.customerName,
  });

  final int? requestId;
  final String? customerName;

  @override
  State<GpsTrackingScreen> createState() => _GpsTrackingScreenState();
}

class _GpsTrackingScreenState extends State<GpsTrackingScreen> {
  Position? _currentPosition;
  LocationRequestModel? _trackedRequest;
  Timer? _pollTimer;
  GoogleMapController? _mapController;
  final Set<Marker> _markers = {};
  bool _loading = false;

  bool get _isWatchingCustomer => (widget.requestId ?? 0) > 0;

  @override
  void initState() {
    super.initState();
    if (_isWatchingCustomer) {
      _loadRemoteLocation();
      _pollTimer = Timer.periodic(
        const Duration(seconds: 8),
        (_) => _loadRemoteLocation(silent: true),
      );
    } else {
      _determinePosition();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadRemoteLocation({bool silent = false}) async {
    final reqId = widget.requestId;
    if (reqId == null || reqId <= 0) return;
    if (!silent) setState(() => _loading = true);
    try {
      final req = await context
          .read<LocationRequestRepository>()
          .getStaffRequestDetail(reqId);
      if (!mounted) return;
      final latest = req.latestPoint;
      setState(() {
        _trackedRequest = req;
        if (latest != null) {
          final target = LatLng(latest.latitude, latest.longitude);
          _markers
            ..clear()
            ..add(
              Marker(
                markerId: MarkerId('customer_${req.customerId}'),
                position: target,
                infoWindow: InfoWindow(
                  title: widget.customerName ?? 'Customer #${req.customerId}',
                  snippet: 'Updated: ${latest.recordedAt}',
                ),
              ),
            );
          _mapController?.animateCamera(CameraUpdate.newLatLng(target));
        }
      });
    } catch (e) {
      if (!silent && mounted) {
        AppSnackBar.showError(context, extractApiMessage(e));
      }
    } finally {
      if (!silent && mounted) setState(() => _loading = false);
    }
  }

  Future<void> _stopWatching() async {
    final reqId = widget.requestId;
    if (reqId == null || reqId <= 0) return;
    try {
      final updated =
          await context.read<LocationRequestRepository>().stopAsStaff(reqId);
      if (!mounted) return;
      setState(() => _trackedRequest = updated);
      _pollTimer?.cancel();
      AppSnackBar.showSuccess(context, 'Live location session stopped');
    } catch (e) {
      if (!mounted) return;
      AppSnackBar.showError(context, extractApiMessage(e));
    }
  }

  Future<void> _determinePosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }
    if (permission == LocationPermission.deniedForever) return;

    final position = await Geolocator.getCurrentPosition();
    if (!mounted) return;
    setState(() {
      _currentPosition = position;
      _markers
        ..clear()
        ..add(
          Marker(
            markerId: const MarkerId('current'),
            position: LatLng(position.latitude, position.longitude),
            infoWindow: const InfoWindow(title: 'You are here'),
          ),
        );
    });
  }

  @override
  Widget build(BuildContext context) {
    final remotePoint = _trackedRequest?.latestPoint;
    final initialLatLng = remotePoint != null
        ? LatLng(remotePoint.latitude, remotePoint.longitude)
        : _currentPosition != null
            ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
            : const LatLng(11.5564, 104.9282);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isWatchingCustomer
              ? (widget.customerName ?? 'Customer Live Location')
              : 'GPS Tracking',
        ),
        actions: [
          if (_isWatchingCustomer && _trackedRequest?.isLiveActive == true)
            TextButton(
              onPressed: _stopWatching,
              child: const Text('Stop', style: TextStyle(color: Colors.red)),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_isWatchingCustomer && _trackedRequest != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: _trackedRequest!.isLiveActive
                  ? Colors.green.shade50
                  : Colors.orange.shade50,
              child: Text(
                'Status: ${_trackedRequest!.status.toUpperCase()}'
                '${remotePoint != null ? ' • Last update: ${remotePoint.recordedAt}' : ' • Waiting for customer approval'}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          Expanded(
            child: _loading && remotePoint == null && _currentPosition == null
                ? const Center(child: CircularProgressIndicator())
                : GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: initialLatLng,
                      zoom: 15,
                    ),
                    onMapCreated: (controller) => _mapController = controller,
                    markers: _markers,
                    myLocationEnabled: !_isWatchingCustomer,
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _isWatchingCustomer
            ? () => _loadRemoteLocation()
            : _determinePosition,
        child: Icon(
            _isWatchingCustomer ? Icons.refresh : Icons.my_location),
      ),
    );
  }
}
