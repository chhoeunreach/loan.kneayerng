int parseInt(dynamic value) {
  if (value == null) return 0;

  if (value is int) return value;

  if (value is double) return value.toInt();

  if (value is String) {
    return int.tryParse(value) ?? 0;
  }

  if (value is num) return value.toInt();

  return 0;
}

double parseDouble(dynamic value) {
  if (value == null) return 0.0;

  if (value is double) return value;

  if (value is int) return value.toDouble();

  if (value is String) {
    return double.tryParse(value) ?? 0.0;
  }

  if (value is num) return value.toDouble();

  return 0.0;
}

bool parseBool(dynamic value) {
  if (value == null) return false;

  if (value is bool) return value;

  if (value is int) return value == 1;

  if (value is String) {
    final v = value.trim().toLowerCase();
    return v == '1' || v == 'true';
  }

  if (value is num) return value != 0;

  return false;
}

String parseString(dynamic value) {
  if (value == null) return '';

  if (value is String) return value;

  return value.toString();
}

List<T> parseList<T>(
  dynamic value,
  T Function(dynamic json) converter,
) {
  if (value is List) {
    final out = <T>[];
    for (final item in value) {
      try {
        out.add(converter(item));
      } catch (_) {
        // Ignore bad items; never crash parsing.
      }
    }
    return out;
  }

  return const [];
}

Map<String, dynamic> parseMap(dynamic value) {
  if (value is Map<String, dynamic>) return value;

  if (value is Map) {
    final out = <String, dynamic>{};
    value.forEach((key, val) {
      if (key == null) return;
      out[key.toString()] = val;
    });
    return out;
  }

  return const {};
}
