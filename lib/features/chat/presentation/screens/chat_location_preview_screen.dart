import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

class ChatLocationPreviewScreen extends StatelessWidget {
  const ChatLocationPreviewScreen({
    super.key,
    required this.latitude,
    required this.longitude,
    required this.address,
  });

  final double latitude;
  final double longitude;
  final String address;

  @override
  Widget build(BuildContext context) {
    final pos = LatLng(latitude, longitude);
    return Scaffold(
      appBar: AppBar(title: const Text('Location')),
      body: Column(
        children: [
          if (address.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  const Icon(Icons.place_outlined),
                  const SizedBox(width: 8),
                  Expanded(child: Text(address)),
                ],
              ),
            ),
          Expanded(
            child: GoogleMap(
              initialCameraPosition: CameraPosition(target: pos, zoom: 16),
              markers: {Marker(markerId: const MarkerId('loc'), position: pos)},
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
            ),
          ),
        ],
      ),
    );
  }
}

