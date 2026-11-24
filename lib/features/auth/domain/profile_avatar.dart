import 'dart:typed_data';

const profileAvatarMaxBytes = 2 * 1024 * 1024;

String? profileAvatarContentType(Uint8List bytes) {
  if (bytes.length > profileAvatarMaxBytes) return null;

  if (_matchesAt(bytes, const [0xff, 0xd8, 0xff], 0)) return 'image/jpeg';
  if (_matchesAt(bytes, const [0x89, 0x50, 0x4e, 0x47, 13, 10, 26, 10], 0)) {
    return 'image/png';
  }
  if (_matchesAt(bytes, const [0x52, 0x49, 0x46, 0x46], 0) &&
      _matchesAt(bytes, const [0x57, 0x45, 0x42, 0x50], 8)) {
    return 'image/webp';
  }
  return null;
}

bool _matchesAt(Uint8List bytes, List<int> signature, int offset) {
  if (bytes.length < offset + signature.length) return false;
  for (var index = 0; index < signature.length; index++) {
    if (bytes[offset + index] != signature[index]) return false;
  }
  return true;
}
