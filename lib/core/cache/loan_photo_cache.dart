import 'package:hive_flutter/hive_flutter.dart';

/// Fast in-memory + Hive-backed cache mapping loan IDs and customer IDs to
/// their resolved profile photo URLs so loan lists render avatars instantly.
class LoanPhotoCache {
  static const _boxName = 'loan_photo_cache';
  static Box<dynamic>? _box;
  static final Map<String, String> _memory = <String, String>{};

  static Future<void> init() async {
    try {
      _box ??= await Hive.openBox<dynamic>(_boxName);
      for (final key in _box!.keys) {
        final k = key.toString();
        final v = _box!.get(key)?.toString().trim() ?? '';
        if (v.isNotEmpty) {
          _memory[k] = v;
        }
      }
    } catch (_) {
      // Safe fallback when running in unit tests without Hive initialized.
    }
  }

  static String? lookup({required int loanId, int customerId = 0}) {
    if (loanId > 0) {
      final byLoan = _memory['loan:$loanId'];
      if (byLoan != null && byLoan.isNotEmpty) return byLoan;
    }
    if (customerId > 0) {
      final byCustomer = _memory['cust:$customerId'];
      if (byCustomer != null && byCustomer.isNotEmpty) return byCustomer;
    }
    return null;
  }

  static void store({
    required int loanId,
    int customerId = 0,
    required String url,
  }) {
    final clean = url.trim();
    if (clean.isEmpty) return;

    if (loanId > 0) {
      final key = 'loan:$loanId';
      if (_memory[key] != clean) {
        _memory[key] = clean;
        _writeBox(key, clean);
      }
    }
    if (customerId > 0) {
      final key = 'cust:$customerId';
      if (_memory[key] != clean) {
        _memory[key] = clean;
        _writeBox(key, clean);
      }
    }
  }

  static void _writeBox(String key, String value) {
    final box = _box;
    if (box == null || !box.isOpen) return;
    try {
      box.put(key, value);
    } catch (_) {}
  }

  static void clear() {
    _memory.clear();
    final box = _box;
    if (box != null && box.isOpen) {
      try {
        box.clear();
      } catch (_) {}
    }
  }
}
