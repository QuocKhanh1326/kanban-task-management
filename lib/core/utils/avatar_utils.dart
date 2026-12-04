String extractInitials(String? name, {String fallback = 'U'}) {
  if (name == null || name.trim().isEmpty) return fallback;
  final words =
      name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.length >= 2) {
    final first = words.first;
    final last = words.last;
    final firstChar = first.isNotEmpty ? first[0] : '';
    final lastChar = last.isNotEmpty ? last[0] : '';
    final result = '$firstChar$lastChar'.toUpperCase();
    return result.isNotEmpty ? result : fallback;
  } else if (words.isNotEmpty && words.first.isNotEmpty) {
    return words.first[0].toUpperCase();
  }
  return fallback;
}
