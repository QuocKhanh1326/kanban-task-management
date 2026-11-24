import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_remote_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/services/cover_url_resolver.dart';

class _Remote extends Mock implements AttachmentRemoteDataSource {}

void main() {
  test('Ảnh đính kèm cấp lại URL đúng bucket và thời hạn hiện hành', () async {
    final remote = _Remote();
    when(() => remote.createSignedUrl(path: 'b/c/a.jpg', expiresIn: 315360000))
        .thenAnswer((_) async => 'signed-new');
    final resolver = CoverUrlResolverImpl(remote);
    expect(
      await resolver.resolve(
        'https://test/storage/v1/object/sign/attachments/b/c/a.jpg?token=old',
      ),
      'signed-new',
    );
    verifyNever(
      () => remote.createCoverSignedUrl(
        path: any(named: 'path'),
        expiresIn: any(named: 'expiresIn'),
      ),
    );
  });

  test(
    'Ảnh covers dùng Signed URL riêng tư và trả null khi không có mạng/quyền',
    () async {
      final remote = _Remote();
      when(
        () => remote.createCoverSignedUrl(path: 'b/c/a.jpg', expiresIn: 3600),
      ).thenAnswer((_) async => 'signed-cover');
      final resolver = CoverUrlResolverImpl(remote);
      expect(
        await resolver.resolve(
          'https://test/storage/v1/object/public/covers/b/c/a.jpg',
        ),
        'signed-cover',
      );
      when(
        () => remote.createSignedUrl(path: 'b/c/a.jpg', expiresIn: 315360000),
      ).thenThrow(StateError('Mất mạng'));
      expect(
        await resolver.resolve(
          'https://test/storage/v1/object/sign/attachments/b/c/a.jpg?token=old',
        ),
        'signed-cover',
      );
      when(
        () => remote.createCoverSignedUrl(path: 'b/c/a.jpg', expiresIn: 3600),
      ).thenThrow(StateError('Từ chối quyền'));
      expect(
        await resolver.resolve(
          'https://test/storage/v1/object/public/covers/b/c/a.jpg',
        ),
        isNull,
      );
    },
  );
}
