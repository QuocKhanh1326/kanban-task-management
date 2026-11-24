import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/auth/domain/profile_avatar.dart';

void main() {
  test('Nhận diện JPEG, PNG và WebP từ nội dung', () {
    expect(
      profileAvatarContentType(Uint8List.fromList([255, 216, 255])),
      'image/jpeg',
    );
    expect(
      profileAvatarContentType(
        Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10]),
      ),
      'image/png',
    );
    expect(
      profileAvatarContentType(
        Uint8List.fromList('RIFF\x04\x00\x00\x00WEBP'.codeUnits),
      ),
      'image/webp',
    );
  });

  test('Từ chối tệp rỗng, chữ ký giả và tệp quá 2 MiB', () {
    final tooLarge = Uint8List(profileAvatarMaxBytes + 1)
      ..setAll(0, [255, 216, 255]);
    for (final bytes in [
      Uint8List(0),
      Uint8List.fromList('RIFF1234WAVE'.codeUnits),
      tooLarge,
    ]) {
      expect(profileAvatarContentType(bytes), isNull);
    }
    final limit = Uint8List(profileAvatarMaxBytes)..setAll(0, [255, 216, 255]);
    expect(profileAvatarContentType(limit), 'image/jpeg');
  });
}
