import 'attachment_test_support.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/constants/supabase_constants.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_remote_data_source.dart';
import 'package:taks_management_kanban/features/attachment/data/models/attachment_model.dart';
import 'package:taks_management_kanban/features/attachment/data/repositories/attachment_repository_impl.dart';

class MockAttachmentRemoteDataSource extends Mock
    implements AttachmentRemoteDataSource {}

void main() {
  late MockAttachmentRemoteDataSource mockRemoteDataSource;
  late AttachmentRepositoryImpl repository;
  late Directory tempDir;

  setUpAll(() {
    registerFallbackValue(File(''));
  });

  setUp(() async {
    await prepareAttachmentDatabase();
    mockRemoteDataSource = MockAttachmentRemoteDataSource();
    tempDir = Directory.systemTemp.createTempSync('attachment_test_');
    repository = attachmentTestRepository(mockRemoteDataSource, tempDir);
  });

  tearDown(() async {
    await closeAttachmentDatabase();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group(
    'TC_ATT_REPO_001: Kiểm thử tải lên tệp đính kèm (uploadAttachment)',
    () {
      test(
        '1. Tải lên tệp hợp lệ (<20MB) thành công gọi Storage và CSDL',
        () async {
          final testFile = File('${tempDir.path}/tai_lieu.pdf');
          testFile.writeAsBytesSync(List.filled(1024 * 100, 1)); // 100 KB

          const expectedPath = 'board-1/card-1/1760000000_tai_lieu.pdf';
          final expectedAttachment = AttachmentModel(
            id: 'att-1',
            cardId: 'card-1',
            uploadedBy: 'user-1',
            fileName: 'tai_lieu.pdf',
            fileUrl: expectedPath,
            fileType: 'application/pdf',
            fileSize: 102400,
            createdAt: DateTime.now(),
          );

          when(
            () => mockRemoteDataSource.buildStoragePath(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              fileName: any(named: 'fileName'),
            ),
          ).thenReturn(expectedPath);

          when(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.attachmentsBucket,
              path: expectedPath,
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).thenAnswer((_) async => expectedPath);

          when(
            () => mockRemoteDataSource.insertAttachmentRecord(
              cardId: 'card-1',
              fileName: 'tai_lieu.pdf',
              fileUrl: expectedPath,
              fileType: any(named: 'fileType'),
              fileSize: any(named: 'fileSize'),
            ),
          ).thenAnswer((_) async => expectedAttachment);

          final result = await repository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: testFile,
          );

          expect(result.isRight, isTrue);
          expect(result.rightOrNull, equals(expectedAttachment.toEntity()));
          expect(result.rightOrNull, isNot(isA<AttachmentModel>()));

          verify(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.attachmentsBucket,
              path: expectedPath,
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).called(1);

          verify(
            () => mockRemoteDataSource.insertAttachmentRecord(
              cardId: 'card-1',
              fileName: 'tai_lieu.pdf',
              fileUrl: expectedPath,
              fileType: any(named: 'fileType'),
              fileSize: any(named: 'fileSize'),
            ),
          ).called(1);
        },
      );

      test('2. Chặn tệp vượt quá 20MB ngay tại máy và không gọi bất kỳ lệnh mạng nào', () async {
        final bigFile = File('${tempDir.path}/phim_qua_tai.zip');
        // Tạo tệp giả lập vượt 20MB (20MB + 10 bytes)
        const bigSize = 20 * 1024 * 1024 + 10;
        final fileSync = bigFile.openSync(mode: FileMode.write);
        fileSync.truncateSync(bigSize);
        fileSync.closeSync();

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: bigFile,
        );

        expect(result.isLeft, isTrue);
        final failure = result.leftOrNull;
        expect(failure, isA<ValidationFailure>());
        expect(
          failure?.message,
          contains('Kích thước tệp vượt quá giới hạn 20MB'),
        );

        // Đảm bảo không phát sinh bất kỳ lệnh gọi mạng nào
        verifyZeroInteractions(mockRemoteDataSource);
      });

      test('3. Chặn tệp không tồn tại hoặc tệp rỗng 0 bytes', () async {
        final emptyFile = File('${tempDir.path}/rong.txt');
        emptyFile.writeAsBytesSync([]);

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: emptyFile,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ValidationFailure>());
        verifyZeroInteractions(mockRemoteDataSource);
      });

      test('4. Xử lý lỗi Storage RLS 403 Forbidden chuyển đổi sang PermissionFailure', () async {
        final testFile = File('${tempDir.path}/bao_mat.pdf');
        testFile.writeAsBytesSync([1, 2, 3]);

        when(
          () => mockRemoteDataSource.buildStoragePath(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
          ),
        ).thenReturn('board-1/card-1/file.pdf');

        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: any(named: 'bucket'),
            path: any(named: 'path'),
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(
          const StorageException(
            'Access Denied: row-level security policy violation',
            statusCode: '403',
          ),
        );

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: testFile,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<PermissionFailure>());
        expect(
          result.leftOrNull?.message,
          equals('Bạn không có quyền truy cập tệp đính kèm này.'),
        );
      });

      test('5. Tự động hoàn tác (rollback) xóa tệp trên Storage khi ghi CSDL thất bại', () async {
        final testFile = File('${tempDir.path}/tai_lieu_loi_db.pdf');
        testFile.writeAsBytesSync(List.filled(1024 * 50, 1)); // 50 KB

        const expectedPath = 'board-1/card-1/1760000000_tai_lieu_loi_db.pdf';

        when(
          () => mockRemoteDataSource.buildStoragePath(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
          ),
        ).thenReturn(expectedPath);

        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: expectedPath,
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenAnswer((_) async => expectedPath);

        when(
          () => mockRemoteDataSource.insertAttachmentRecord(
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
            fileUrl: any(named: 'fileUrl'),
            fileType: any(named: 'fileType'),
            fileSize: any(named: 'fileSize'),
          ),
        ).thenThrow(
          const PostgrestException(
            message: 'new row violates row-level security policy for table "attachments"',
            code: '42501',
          ),
        );

        when(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: expectedPath,
          ),
        ).thenAnswer((_) async {});

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: testFile,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<PermissionFailure>());
        expect(
          result.leftOrNull?.message,
          equals('Bạn không có quyền thực hiện thao tác này.'),
        );

        // Xác minh đã kích hoạt hoàn tác xóa tệp mồ côi trên Storage
        verify(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: expectedPath,
          ),
        ).called(1);
      });
    },
  );

  group('TC_ATT_REPO_002: Kiểm thử tải lên ảnh bìa (uploadCoverImage)', () {
    test('1. Tải lên ảnh bìa hợp lệ (<5MB) cập nhật cover_url trong bảng cards', () async {
      final imageFile = File('${tempDir.path}/anh_bia.jpg');
      imageFile.writeAsBytesSync(List.filled(1024 * 50, 1)); // 50 KB

      const expectedPath = 'board-1/card-1/1760000000_anh_bia.jpg';
      const expectedPublicUrl =
          'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1760000000_anh_bia.jpg';

      when(
        () => mockRemoteDataSource.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn(expectedPath);

      when(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => expectedPath);

      when(
        () => mockRemoteDataSource.createCoverSignedUrl(
          path: expectedPath,
          expiresIn: any(named: 'expiresIn'),
        ),
      ).thenAnswer((_) async => expectedPublicUrl);

      when(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: expectedPublicUrl,
        ),
      ).thenAnswer((_) async {});

      final result = await repository.uploadCoverImage(
        boardId: 'board-1',
        cardId: 'card-1',
        imageFile: imageFile,
      );

      expect(result.isRight, isTrue);
      expect(result.rightOrNull, equals(expectedPublicUrl));

      verify(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: expectedPublicUrl,
        ),
      ).called(1);
    });

    test(
      '2. Chặn ảnh bìa vượt quá 5MB ngay tại máy và không gọi mạng',
      () async {
        final bigImage = File('${tempDir.path}/anh_lon.png');
        const bigSize = 5 * 1024 * 1024 + 10;
        final fileSync = bigImage.openSync(mode: FileMode.write);
        fileSync.truncateSync(bigSize);
        fileSync.closeSync();

        final result = await repository.uploadCoverImage(
          boardId: 'board-1',
          cardId: 'card-1',
          imageFile: bigImage,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ValidationFailure>());
        expect(
          result.leftOrNull?.message,
          contains('Kích thước ảnh bìa vượt quá giới hạn 5MB'),
        );
        verifyZeroInteractions(mockRemoteDataSource);
      },
    );

    test('3. Tự động hoàn tác (rollback) xóa ảnh trên Storage khi cập nhật thẻ thất bại', () async {
      final imageFile = File('${tempDir.path}/anh_bia_loi_db.jpg');
      imageFile.writeAsBytesSync(List.filled(1024 * 20, 1)); // 20 KB

      const expectedPath = 'board-1/card-1/1760000000_anh_bia_loi_db.jpg';
      const expectedPublicUrl =
          'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1760000000_anh_bia_loi_db.jpg';

      when(
        () => mockRemoteDataSource.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn(expectedPath);

      when(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => expectedPath);

      when(
        () => mockRemoteDataSource.createCoverSignedUrl(
          path: expectedPath,
          expiresIn: any(named: 'expiresIn'),
        ),
      ).thenAnswer((_) async => expectedPublicUrl);

      when(
        () => mockRemoteDataSource.updateCardCover(
          cardId: any(named: 'cardId'),
          coverUrl: any(named: 'coverUrl'),
        ),
      ).thenThrow(
        const PostgrestException(
          message:
              'new row violates row-level security policy for table "cards"',
          code: '42501',
        ),
      );

      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
        ),
      ).thenAnswer((_) async {});

      final result = await repository.uploadCoverImage(
        boardId: 'board-1',
        cardId: 'card-1',
        imageFile: imageFile,
      );

      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<PermissionFailure>());
      expect(
        result.leftOrNull?.message,
        equals('Bạn không có quyền thực hiện thao tác này.'),
      );

      // Xác minh đã kích hoạt hoàn tác xóa file ảnh bìa mồ côi trên bucket covers
      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
        ),
      ).called(1);
    });
  });

  group('TC_ATT_REPO_003: Quản lý danh sách tệp và thao tác liên quan', () {
    test(
      '1. getAttachments trả về danh sách tệp đính kèm thành công',
      () async {
        final list = [
          AttachmentModel(
            id: 'att-1',
            cardId: 'card-1',
            uploadedBy: 'user-1',
            fileName: 'f1.pdf',
            fileUrl: 'path/1',
            fileType: 'application/pdf',
            fileSize: 100,
            createdAt: DateTime.now(),
          ),
        ];

        when(() => mockRemoteDataSource.getAttachments('card-1'))
            .thenAnswer((_) async => list);

        final result = await repository.getAttachments('card-1');

        expect(result.isRight, isTrue);
        expect(result.rightOrNull, equals(list.map((row) => row.toEntity())));
        expect(result.rightOrNull, everyElement(isNot(isA<AttachmentModel>())));
      },
    );

    test('2. getSignedUrl tạo Signed URL thành công', () async {
      const signedUrl = 'https://supabase.co/signed-url-token';
      when(
        () => mockRemoteDataSource.createSignedUrl(
          path: 'storage/path/1',
          expiresIn: 3600,
        ),
      ).thenAnswer((_) async => signedUrl);

      final result = await repository.getSignedUrl('storage/path/1');

      expect(result.isRight, isTrue);
      expect(result.rightOrNull, equals(signedUrl));
    });

    test(
      '3. deleteAttachment xóa cả trên Storage và bảng attachments',
      () async {
        when(() => mockRemoteDataSource.getCardCover('card-1'))
            .thenAnswer((_) async => null);
        when(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: 'storage/path/1',
          ),
        ).thenAnswer((_) async {});

        when(() => mockRemoteDataSource.deleteAttachmentRecord('att-1'))
            .thenAnswer((_) async {});

        final result = await repository.deleteAttachment(
          attachmentId: 'att-1',
          storagePath: 'storage/path/1',
          cardId: 'card-1',
        );

        expect(result.isRight, isTrue);
        verify(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: 'storage/path/1',
          ),
        ).called(1);
        verify(() => mockRemoteDataSource.deleteAttachmentRecord('att-1'))
            .called(1);
      },
    );

    test('Gỡ bìa trên máy chủ và SQLite khi xóa đúng tệp đang dùng', () async {
      const path = 'board-1/card-1/bia.jpg';
      const cover =
          'https://example.test/storage/v1/object/sign/attachments/$path?token=cu';
      final db = await AppDatabase.instance.database;
      await db.update(
        'local_cards',
        {'cover_url': cover},
        where: 'id = ?',
        whereArgs: ['card-1'],
      );
      when(() => mockRemoteDataSource.getCardCover('card-1'))
          .thenAnswer((_) async => cover);
      when(() => mockRemoteDataSource.deleteAttachmentRecord('att-1'))
          .thenAnswer((_) async {});
      when(() => mockRemoteDataSource.clearCardCoverIfCurrent('card-1', cover))
          .thenAnswer((_) async => true);
      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: 'attachments',
          path: path,
        ),
      ).thenAnswer((_) async {});
      final result = await repository.deleteAttachment(
        attachmentId: 'att-1',
        storagePath: path,
        cardId: 'card-1',
      );
      expect(result.rightOrNull, isTrue);
      verifyInOrder([
        () => mockRemoteDataSource.deleteAttachmentRecord('att-1'),
        () => mockRemoteDataSource.clearCardCoverIfCurrent('card-1', cover),
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: 'attachments',
          path: path,
        ),
      ]);
      final rows = await db.query(
        'local_cards',
        where: 'id = ?',
        whereArgs: ['card-1'],
      );
      expect(rows.single['cover_url'], isNull);
    });

    test('Giữ tệp nếu máy chủ chưa xác nhận gỡ ảnh bìa', () async {
      const path = 'board-1/card-1/bia.jpg';
      const cover =
          'https://example.test/storage/v1/object/sign/attachments/$path?token=cu';
      when(() => mockRemoteDataSource.deleteAttachmentRecord('att-1'))
          .thenAnswer((_) async {});
      when(() => mockRemoteDataSource.getCardCover('card-1'))
          .thenAnswer((_) async => cover);
      when(() => mockRemoteDataSource.clearCardCoverIfCurrent('card-1', cover))
          .thenAnswer((_) async => false);
      final result = await repository.deleteAttachment(
        attachmentId: 'att-1',
        storagePath: path,
        cardId: 'card-1',
      );
      expect(result.rightOrNull, isFalse);
      verifyNever(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: 'attachments',
          path: path,
        ),
      );
    });

    test(
      '4. removeCoverImage gỡ ảnh bìa và cập nhật cover_url về null',
      () async {
        when(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.coversBucket,
            path: 'cover/path/1',
          ),
        ).thenAnswer((_) async {});

        when(
          () => mockRemoteDataSource.updateCardCover(
            cardId: 'card-1',
            coverUrl: null,
          ),
        ).thenAnswer((_) async {});

        final result = await repository.removeCoverImage(
          cardId: 'card-1',
          coverPath: 'cover/path/1',
        );

        expect(result.isRight, isTrue);
        verify(
          () => mockRemoteDataSource.updateCardCover(
            cardId: 'card-1',
            coverUrl: null,
          ),
        ).called(1);
      },
    );

    test('5. setCoverUrl cập nhật ảnh bìa từ URL chỉ định', () async {
      when(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: 'https://example.com/cover.png',
        ),
      ).thenAnswer((_) async {});

      final result = await repository.setCoverUrl(
        cardId: 'card-1',
        coverUrl: 'https://example.com/cover.png',
      );

      expect(result.isRight, isTrue);
      verify(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: 'https://example.com/cover.png',
        ),
      ).called(1);
    });

    test('6. removeCoverImage tự động bóc tách relative path khi đầu vào là full HTTP/HTTPS URL', () async {
      const fullUrl =
          'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1760000000_anh.jpg';
      const expectedPath = 'board-1/card-1/1760000000_anh.jpg';

      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
        ),
      ).thenAnswer((_) async {});

      when(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: null,
        ),
      ).thenAnswer((_) async {});

      final result = await repository.removeCoverImage(
        cardId: 'card-1',
        coverPath: fullUrl,
      );

      expect(result.isRight, isTrue);
      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
        ),
      ).called(1);
      verify(
        () => mockRemoteDataSource.updateCardCover(
          cardId: 'card-1',
          coverUrl: null,
        ),
      ).called(1);
    });

    test(
      '7. extractStoragePath bóc tách chính xác relative path từ URL đầy đủ',
      () {
        expect(
          AttachmentRepositoryImpl.extractStoragePath(
            'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1760000000_anh.jpg',
          ),
          equals('board-1/card-1/1760000000_anh.jpg'),
        );
        expect(
          AttachmentRepositoryImpl.extractStoragePath(
            'http://127.0.0.1:54321/storage/v1/object/public/covers/board-2/card-2/cover.png?t=123',
          ),
          equals('board-2/card-2/cover.png'),
        );
        expect(
          AttachmentRepositoryImpl.extractStoragePath(
            'https://supabase.co/storage/v1/object/sign/attachments/board-3/card-3/1760000000_anh.jpg?token=abc123xyz',
          ),
          equals('board-3/card-3/1760000000_anh.jpg'),
        );
        expect(
          AttachmentRepositoryImpl.extractStoragePath(
            'board-1/card-1/1760000000_anh.jpg',
          ),
          equals('board-1/card-1/1760000000_anh.jpg'),
        );
        expect(AttachmentRepositoryImpl.extractStoragePath(''), equals(''));
      },
    );
  });

  group('TC_ATT_DATASOURCE_001: Kiểm thử các hàm tiện ích trong AttachmentRemoteDataSourceImpl', () {
    test('1. buildStoragePath định dạng đường dẫn {board_id}/{card_id}/{timestamp}_{filename}', () {
      final ds = AttachmentRemoteDataSourceImpl(
        client: SupabaseClient('https://dummy.supabase.co', 'dummyKey'),
      );
      final fixedTime = DateTime.fromMillisecondsSinceEpoch(1760000000000);

      final path = ds.buildStoragePath(
        boardId: 'board-abc',
        cardId: 'card-xyz',
        fileName: 'Tai lieu #1.pdf',
        timestamp: fixedTime,
      );

      expect(path, equals('board-abc/card-xyz/1760000000000_Tai_lieu__1.pdf'));
    });

    test('2. lookupMimeType phát hiện chính xác các loại tệp phổ biến', () {
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('photo.png'),
        equals('image/png'),
      );
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('photo.jpg'),
        equals('image/jpeg'),
      );
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('doc.pdf'),
        equals('application/pdf'),
      );
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('doc.docx'),
        equals(
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
        ),
      );
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('sheet.xlsx'),
        equals(
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
        ),
      );
      expect(
        AttachmentRemoteDataSourceImpl.lookupMimeType('unknown.xyz'),
        equals('application/octet-stream'),
      );
    });
  });
}
