import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_text_field.dart';

class IdCardScanScreen extends StatefulWidget {
  const IdCardScanScreen({super.key});

  @override
  State<IdCardScanScreen> createState() => _IdCardScanScreenState();
}

class _IdCardScanScreenState extends State<IdCardScanScreen> {
  final _picker = ImagePicker();
  XFile? _image;

  final _khmerName = TextEditingController();
  final _latinName = TextEditingController();
  final _idNumber = TextEditingController();
  final _dob = TextEditingController();
  final _address = TextEditingController();

  @override
  void dispose() {
    _khmerName.dispose();
    _latinName.dispose();
    _idNumber.dispose();
    _dob.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    final file = await _picker.pickImage(source: ImageSource.camera, imageQuality: 85);
    if (!mounted) return;
    setState(() => _image = file);
  }

  Future<void> _pickFromGallery() async {
    final file = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
    if (!mounted) return;
    setState(() => _image = file);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('ID Card Scan')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_image == null)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    const Icon(Icons.badge_outlined, size: 48),
                    const SizedBox(height: 8),
                    const Text('Capture or select an ID card photo to extract data.'),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: AppButton(text: 'Open Camera', onPressed: _capture)),
                        const SizedBox(width: 12),
                        Expanded(child: AppButton(text: 'Gallery', isOutlined: true, onPressed: _pickFromGallery)),
                      ],
                    ),
                  ],
                ),
              ),
            )
          else ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(File(_image!.path), height: 220, fit: BoxFit.cover),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(child: AppButton(text: 'Retake', isOutlined: true, onPressed: _capture)),
                const SizedBox(width: 12),
                Expanded(child: AppButton(text: 'Change', isOutlined: true, onPressed: _pickFromGallery)),
              ],
            ),
            const SizedBox(height: 16),
            const Text('Extracted Data (Edit if needed)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 12),
            AppTextField(label: 'Khmer Name', hint: 'ឈ្មោះខ្មែរ', controller: _khmerName),
            const SizedBox(height: 12),
            AppTextField(label: 'Name (Latin)', hint: 'Name', controller: _latinName),
            const SizedBox(height: 12),
            AppTextField(label: 'ID Card Number', hint: 'N12345678', controller: _idNumber),
            const SizedBox(height: 12),
            AppTextField(label: 'Date of Birth', hint: 'YYYY-MM-DD', controller: _dob),
            const SizedBox(height: 12),
            AppTextField(label: 'Address', hint: 'Address', controller: _address, maxLines: 2),
            const SizedBox(height: 16),
            AppButton(
              text: 'Confirm Customer',
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Saved (placeholder). Connect to API as needed.')),
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

