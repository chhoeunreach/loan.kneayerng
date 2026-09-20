String safeDisplayText(String value, String fallback) {
  final text = value.trim();
  return text.isEmpty ? fallback : text;
}

String safeInitial(String value, {String fallback = '#'}) {
  final text = value.trim();
  if (text.isEmpty) return fallback;
  return String.fromCharCode(text.runes.first).toUpperCase();
}

String safeTitleCase(String value, {String fallback = ''}) {
  final text = value.trim();
  if (text.isEmpty) return fallback;
  final runes = text.runes.toList();
  final first = String.fromCharCode(runes.first).toUpperCase();
  final rest = String.fromCharCodes(runes.skip(1)).toLowerCase();
  return '$first$rest';
}
