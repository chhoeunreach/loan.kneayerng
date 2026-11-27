import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../features/location/data/location_request_repository.dart';
import '../features/location/domain/models/location_request_model.dart';

class LocationRequestProvider extends ChangeNotifier {
  LocationRequestProvider(this._repo);

  final LocationRequestRepository _repo;

  bool loading = false;
  String? error;
  List<LocationRequestModel> customerRequests = const [];
  LocationRequestModel? activeLiveShare;
  Timer? _pingTimer;

  LocationRequestModel? get firstPendingRequest {
    for (final req in customerRequests) {
      if (req.isPending) return req;
    }
    return null;
  }

  Future<void> refreshCustomerRequests() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      customerRequests = await _repo.getCustomerPendingRequests();
      LocationRequestModel? live;
      for (final req in customerRequests) {
        if (req.isLiveActive) {
          live = req;
          break;
        }
      }
      if (live != null) {
        _startLivePinging(live);
      } else {
        _stopPingTimer();
      }
    } catch (e) {
      error = e.toString();
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> approveRequest(LocationRequestModel request) async {
    final pos = await _acquireCurrentPosition();
    final updated = await _repo.respondAsCustomer(
      requestId: request.id,
      decision: 'approve',
      latitude: pos.latitude,
      longitude: pos.longitude,
      accuracy: pos.accuracy,
    );
    await refreshCustomerRequests();
    if (updated.isLiveActive) {
      _startLivePinging(updated);
    }
  }

  Future<void> rejectRequest(LocationRequestModel request) async {
    await _repo.respondAsCustomer(
      requestId: request.id,
      decision: 'reject',
    );
    await refreshCustomerRequests();
  }

  Future<void> stopActiveSharing() async {
    final active = activeLiveShare;
    _stopPingTimer();
    if (active != null) {
      try {
        await _repo.stopAsCustomer(active.id);
      } catch (_) {}
    }
    await refreshCustomerRequests();
  }

  void _startLivePinging(LocationRequestModel request) {
    if (activeLiveShare?.id == request.id && _pingTimer != null) {
      activeLiveShare = request;
      return;
    }
    _stopPingTimer();
    activeLiveShare = request;
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) async {
      final current = activeLiveShare;
      if (current == null) {
        _stopPingTimer();
        return;
      }
      final expiry = DateTime.tryParse(current.expiresAt);
      if (expiry != null && DateTime.now().isAfter(expiry)) {
        _stopPingTimer();
        await refreshCustomerRequests();
        return;
      }
      try {
        final pos = await _acquireCurrentPosition();
        await _repo.pingLocation(
          requestId: current.id,
          latitude: pos.latitude,
          longitude: pos.longitude,
          accuracy: pos.accuracy,
        );
      } catch (_) {
        // Stop pinging if backend rejected session (e.g., stopped or expired).
        _stopPingTimer();
        await refreshCustomerRequests();
      }
    });
    notifyListeners();
  }

  void _stopPingTimer() {
    _pingTimer?.cancel();
    _pingTimer = null;
    activeLiveShare = null;
  }

  Future<Position> _acquireCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are disabled. Please enable GPS.');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception('Location permission is required to share location.');
    }
    return Geolocator.getCurrentPosition();
  }

  void reset() {
    _stopPingTimer();
    customerRequests = const [];
    error = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _stopPingTimer();
    super.dispose();
  }
}
