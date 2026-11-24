import 'attachment_test_support.dart';

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/constants/supabase_constants.dart';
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
    tempDir = Directory.systemTemp.createTempSync('attachment_stress_test_');
    repository = attachmentTestRepository(mockRemoteDataSource, tempDir);
  });

  tearDown(() async {
    await closeAttachmentDatabase();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group('STRESS_TEST_01: Failure Compensation & Storage Rollback on DB Errors', () {
    test('1.1. Rollback uploadAttachment: Xóa file trên Storage khi PostgrestException 42501 lúc insert CSDL', () async {
      final testFile = File('${tempDir.path}/report.pdf');
      testFile.writeAsBytesSync(List.filled(1024 * 10, 1)); // 10 KB

      const expectedPath = 'board-1/card-1/1760000000_report.pdf';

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

      // Giả lập lỗi DB: 42501 (RLS violation trên bảng attachments)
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

      // Kiểm chứng kết quả trả về là PermissionFailure
      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<PermissionFailure>());
      expect(
        result.leftOrNull?.message,
        equals('Bạn không có quyền thực hiện thao tác này.'),
      );

      // Kiểm chứng Storage rollback đã được gọi chính xác để dọn dẹp file mồ côi
      verify(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: expectedPath,
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).called(1);

      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: expectedPath,
        ),
      ).called(1);
    });

    test('1.2. Rollback uploadAttachment: Xóa file trên Storage khi lỗi ngoại lệ CSDL chung (23503 foreign key)', () async {
      final testFile = File('${tempDir.path}/contract.docx');
      testFile.writeAsBytesSync(List.filled(1024 * 5, 1)); // 5 KB

      const expectedPath = 'board-1/card-1/1760000000_contract.docx';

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

      // Giả lập lỗi CSDL 23503: card không tồn tại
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
          message: 'insert or update on table "attachments" violates foreign key constraint',
          code: '23503',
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
      expect(result.leftOrNull, isA<ServerFailure>());
      expect(
        result.leftOrNull?.message,
        contains('violates foreign key constraint'),
      );

      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: expectedPath,
        ),
      ).called(1);
    });

    test('1.3. Khả năng chống chịu: Khi DB insert lỗi và deleteFromStorage trong rollback cũng ném ngoại lệ', () async {
      final testFile = File('${tempDir.path}/document.pdf');
      testFile.writeAsBytesSync(List.filled(1024 * 2, 1));

      const expectedPath = 'board-1/card-1/1760000000_document.pdf';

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
          message: 'Database connection failed',
          code: '50000',
        ),
      );

      // Rollback deleteFromStorage cũng bị lỗi mạng
      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: expectedPath,
        ),
      ).thenThrow(
        const StorageException(
          'Storage cleanup connection lost',
          statusCode: '503',
        ),
      );

      // Repository không được crash hoặc để lọt unhandled exception
      final result = await repository.uploadAttachment(
        boardId: 'board-1',
        cardId: 'card-1',
        file: testFile,
      );

      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<ServerFailure>());
      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: expectedPath,
        ),
      ).called(1);
    });

    test('1.4. ĐÃ KHẮC PHỤC: uploadCoverImage CÓ CƠ CHẾ ROLLBACK khi updateCardCover thất bại', () async {
      final imageFile = File('${tempDir.path}/cover.png');
      imageFile.writeAsBytesSync(List.filled(1024 * 10, 1));

      const expectedPath = 'board-1/card-1/1760000000_cover.png';
      const publicUrl =
          'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1760000000_cover.png';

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
      ).thenAnswer((_) async => publicUrl);

      // Cập nhật card thất bại (42501 RLS)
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

      // Kết quả trả về là PermissionFailure
      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<PermissionFailure>());

      // THỰC NGHIỆM XÁC NHẬN: deleteFromStorage ĐÃ ĐƯỢC GỌI ĐỂ DỌN DẸP FILE ẢNH BÌA MỒ CÔI
      verify(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.coversBucket,
          path: expectedPath,
        ),
      ).called(1);
    });

    test('1.5. Giữ tệp Storage khi xóa bản ghi bị từ chối', () async {
      when(() => mockRemoteDataSource.getCardCover('card-1'))
          .thenAnswer((_) async => null);
      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: 'board-1/card-1/file.pdf',
        ),
      ).thenAnswer((_) async {});

      // Xóa DB bị lỗi RLS (không có quyền xóa bản ghi)
      when(() => mockRemoteDataSource.deleteAttachmentRecord('att-1'))
          .thenThrow(
            const PostgrestException(
              message: 'permission denied for table attachments',
              code: '42501',
            ),
          );

      final result = await repository.deleteAttachment(
        attachmentId: 'att-1',
        storagePath: 'board-1/card-1/file.pdf',
        cardId: 'card-1',
      );

      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<PermissionFailure>());

      verifyNever(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: 'board-1/card-1/file.pdf',
        ),
      );
    });
  });

  group(
    'STRESS_TEST_02: Ánh xạ ngoại lệ StorageException & PostgrestException',
    () {
      test('2.1. StorageException 403 / forbidden / row-level security ánh xạ sang PermissionFailure', () async {
        final testFile = File('${tempDir.path}/test_rls.pdf');
        testFile.writeAsBytesSync(List.filled(1024, 1));

        when(
          () => mockRemoteDataSource.buildStoragePath(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
          ),
        ).thenReturn('board-1/card-1/test_rls.pdf');

        // Trường hợp kiểm thử: statusCode '403'
        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: any(named: 'bucket'),
            path: any(named: 'path'),
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(
          const StorageException('Unauthorized access', statusCode: '403'),
        );

        final res1 = await repository.uploadAttachment(
          boardId: 'b',
          cardId: 'c',
          file: testFile,
        );
        expect(res1.leftOrNull, isA<PermissionFailure>());
        expect(
          res1.leftOrNull?.message,
          equals('Bạn không có quyền truy cập tệp đính kèm này.'),
        );

        // Trường hợp kiểm thử: thông điệp chứa 'row-level security' (statusCode null)
        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: any(named: 'bucket'),
            path: any(named: 'path'),
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(
          const StorageException(
            'violates row-level security policy for bucket attachments',
          ),
        );

        final res2 = await repository.uploadAttachment(
          boardId: 'b',
          cardId: 'c',
          file: testFile,
        );
        expect(res2.leftOrNull, isA<PermissionFailure>());
        expect(
          res2.leftOrNull?.message,
          equals('Bạn không có quyền truy cập tệp đính kèm này.'),
        );

        // Trường hợp kiểm thử: thông điệp chứa 'forbidden'
        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: any(named: 'bucket'),
            path: any(named: 'path'),
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenThrow(const StorageException('Operation Forbidden on resource'));

        final res3 = await repository.uploadAttachment(
          boardId: 'b',
          cardId: 'c',
          file: testFile,
        );
        expect(res3.leftOrNull, isA<PermissionFailure>());
      });

      test(
        '2.2. StorageException 404 / not found ánh xạ sang NotFoundFailure',
        () async {
          when(
            () => mockRemoteDataSource.createSignedUrl(
              path: any(named: 'path'),
              expiresIn: any(named: 'expiresIn'),
            ),
          ).thenThrow(
            const StorageException(
              'The resource was not found',
              statusCode: '404',
            ),
          );

          final result = await repository.getSignedUrl(
            'board-1/card-1/missing.pdf',
          );
          expect(result.leftOrNull, isA<NotFoundFailure>());
          expect(
            result.leftOrNull?.message,
            equals('Không tìm thấy tệp đính kèm trên hệ thống lưu trữ.'),
          );
        },
      );

      test(
        '2.3. StorageException 500 / server error ánh xạ sang ServerFailure',
        () async {
          when(
            () => mockRemoteDataSource.createSignedUrl(
              path: any(named: 'path'),
              expiresIn: any(named: 'expiresIn'),
            ),
          ).thenThrow(
            const StorageException(
              'Internal storage cluster error',
              statusCode: '500',
            ),
          );

          final result = await repository.getSignedUrl(
            'board-1/card-1/file.pdf',
          );
          expect(result.leftOrNull, isA<ServerFailure>());
          expect(
            result.leftOrNull?.message,
            equals('Internal storage cluster error'),
          );
        },
      );

      test('2.4. StorageException với statusCode 401 không có từ khóa unauthorized trong message ánh xạ về ServerFailure', () async {
        when(
          () => mockRemoteDataSource.createSignedUrl(
            path: any(named: 'path'),
            expiresIn: any(named: 'expiresIn'),
          ),
        ).thenThrow(
          const StorageException('Invalid signature', statusCode: '401'),
        );

        final result = await repository.getSignedUrl('board-1/card-1/file.pdf');
        // Do _handleException chỉ so sánh statusCode == '403' hoặc '404', không kiểm tra statusCode == '401'
        expect(result.leftOrNull, isA<ServerFailure>());
        expect(result.leftOrNull?.message, equals('Invalid signature'));
      });

      test('2.5. PostgrestException 42501 trong getAttachments ánh xạ sang PermissionFailure', () async {
        when(() => mockRemoteDataSource.getAttachments('card-1')).thenThrow(
          const PostgrestException(
            message: 'permission denied for table attachments',
            code: '42501',
          ),
        );

        final result = await repository.getAttachments('card-1');
        expect(result.leftOrNull, isA<PermissionFailure>());
        expect(
          result.leftOrNull?.message,
          equals('Bạn không có quyền thực hiện thao tác này.'),
        );
      });

      test(
        '2.6. PostgrestException không có mã 42501 ánh xạ sang ServerFailure',
        () async {
          when(() => mockRemoteDataSource.getAttachments('card-1')).thenThrow(
            const PostgrestException(
              message: 'syntax error at or near select',
              code: '42601',
            ),
          );

          final result = await repository.getAttachments('card-1');
          expect(result.leftOrNull, isA<ServerFailure>());
          expect(
            result.leftOrNull?.message,
            equals('syntax error at or near select'),
          );
        },
      );

      test('2.7. AuthException ánh xạ sang AuthFailure', () async {
        final testFile = File('${tempDir.path}/auth_test.pdf');
        testFile.writeAsBytesSync(List.filled(100, 1));

        when(
          () => mockRemoteDataSource.buildStoragePath(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
          ),
        ).thenReturn('p');

        when(
          () => mockRemoteDataSource.uploadToStorage(
            bucket: any(named: 'bucket'),
            path: any(named: 'path'),
            file: any(named: 'file'),
            mimeType: any(named: 'mimeType'),
          ),
        ).thenAnswer((_) async => 'p');

        when(
          () => mockRemoteDataSource.insertAttachmentRecord(
            cardId: any(named: 'cardId'),
            fileName: any(named: 'fileName'),
            fileUrl: any(named: 'fileUrl'),
            fileType: any(named: 'fileType'),
            fileSize: any(named: 'fileSize'),
          ),
        ).thenThrow(const AuthException('User not logged in'));

        final result = await repository.uploadAttachment(
          boardId: 'b',
          cardId: 'c',
          file: testFile,
        );
        expect(result.leftOrNull, isA<AuthFailure>());
        expect(result.leftOrNull?.message, equals('User not logged in'));
      });

      test('2.8. setCoverUrl và removeCoverImage ánh xạ lỗi PostgrestException 42501 sang PermissionFailure', () async {
        when(
          () => mockRemoteDataSource.updateCardCover(
            cardId: 'card-1',
            coverUrl: any(named: 'coverUrl'),
          ),
        ).thenThrow(
          const PostgrestException(
            message: 'permission denied for table cards',
            code: '42501',
          ),
        );

        final resSet = await repository.setCoverUrl(
          cardId: 'card-1',
          coverUrl: 'https://ex.com/c.png',
        );
        expect(resSet.leftOrNull, isA<PermissionFailure>());

        final resRemove = await repository.removeCoverImage(
          cardId: 'card-1',
          coverPath: '',
        );
        expect(resRemove.leftOrNull, isA<PermissionFailure>());
      });
    },
  );

  group('STRESS_TEST_03: Tuyệt đối không gọi mạng khi Validation thất bại (Zero Network Calls)', () {
    test('3.1. uploadAttachment: Tệp không tồn tại -> 0 cuộc gọi tới remoteDataSource', () async {
      final nonExistentFile = File('${tempDir.path}/non_existent_file_xyz.pdf');

      final result = await repository.uploadAttachment(
        boardId: 'b',
        cardId: 'c',
        file: nonExistentFile,
      );

      expect(result.leftOrNull, isA<ValidationFailure>());
      expect(
        result.leftOrNull?.message,
        equals('Tệp không tồn tại trên thiết bị.'),
      );
      verifyZeroInteractions(mockRemoteDataSource);
    });

    test(
      '3.2. uploadAttachment: Tệp 0 bytes -> 0 cuộc gọi tới remoteDataSource',
      () async {
        final emptyFile = File('${tempDir.path}/zero_byte.bin');
        emptyFile.writeAsBytesSync([]);

        final result = await repository.uploadAttachment(
          boardId: 'b',
          cardId: 'c',
          file: emptyFile,
        );

        expect(result.leftOrNull, isA<ValidationFailure>());
        expect(
          result.leftOrNull?.message,
          equals('Tệp không hợp lệ hoặc có dung lượng 0 bytes.'),
        );
        verifyZeroInteractions(mockRemoteDataSource);
      },
    );

    test('3.3. uploadAttachment: Tệp đúng ngưỡng 20MB -> Vượt qua validation và gọi mạng', () async {
      final exact20MbFile = File('${tempDir.path}/exact_20mb.dat');
      final raf = exact20MbFile.openSync(mode: FileMode.write);
      raf.truncateSync(20 * 1024 * 1024); // Exactly 20MB
      raf.closeSync();

      when(
        () => mockRemoteDataSource.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn('path');

      when(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => 'path');

      when(
        () => mockRemoteDataSource.insertAttachmentRecord(
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
          fileUrl: any(named: 'fileUrl'),
          fileType: any(named: 'fileType'),
          fileSize: any(named: 'fileSize'),
        ),
      ).thenAnswer(
        (_) async => AttachmentModel(
          id: '1',
          cardId: 'c',
          uploadedBy: 'u',
          fileName: 'exact_20mb.dat',
          fileUrl: 'path',
          fileType: 'application/octet-stream',
          fileSize: 20 * 1024 * 1024,
          createdAt: DateTime.now(),
        ),
      );

      final result = await repository.uploadAttachment(
        boardId: 'b',
        cardId: 'c',
        file: exact20MbFile,
      );

      expect(result.isRight, isTrue);
      verify(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).called(1);
    });

    test('3.4. uploadAttachment: Tệp 20MB + 1 byte -> 0 cuộc gọi tới remoteDataSource', () async {
      final overLimitFile = File('${tempDir.path}/over_20mb.dat');
      final raf = overLimitFile.openSync(mode: FileMode.write);
      raf.truncateSync(20 * 1024 * 1024 + 1);
      raf.closeSync();

      final result = await repository.uploadAttachment(
        boardId: 'b',
        cardId: 'c',
        file: overLimitFile,
      );

      expect(result.leftOrNull, isA<ValidationFailure>());
      expect(
        result.leftOrNull?.message,
        equals(
          'Kích thước tệp vượt quá giới hạn 20MB. Vui lòng chọn tệp nhỏ hơn.',
        ),
      );
      verifyZeroInteractions(mockRemoteDataSource);
    });

    test('3.5. uploadCoverImage: Ảnh bìa không tồn tại -> 0 cuộc gọi tới remoteDataSource', () async {
      final nonExistent = File('${tempDir.path}/no_cover.jpg');

      final result = await repository.uploadCoverImage(
        boardId: 'b',
        cardId: 'c',
        imageFile: nonExistent,
      );

      expect(result.leftOrNull, isA<ValidationFailure>());
      expect(
        result.leftOrNull?.message,
        equals('Ảnh bìa không tồn tại trên thiết bị.'),
      );
      verifyZeroInteractions(mockRemoteDataSource);
    });

    test('3.6. uploadCoverImage: Ảnh bìa 0 bytes -> 0 cuộc gọi tới remoteDataSource', () async {
      final emptyCover = File('${tempDir.path}/empty_cover.jpg');
      emptyCover.writeAsBytesSync([]);

      final result = await repository.uploadCoverImage(
        boardId: 'b',
        cardId: 'c',
        imageFile: emptyCover,
      );

      expect(result.leftOrNull, isA<ValidationFailure>());
      expect(
        result.leftOrNull?.message,
        equals('Ảnh không hợp lệ hoặc có dung lượng 0 bytes.'),
      );
      verifyZeroInteractions(mockRemoteDataSource);
    });

    test('3.7. uploadCoverImage: Ảnh bìa đúng 5MB -> Vượt qua validation và gọi mạng', () async {
      final exact5Mb = File('${tempDir.path}/exact_5mb.png');
      final raf = exact5Mb.openSync(mode: FileMode.write);
      raf.truncateSync(5 * 1024 * 1024); // Exactly 5MB
      raf.closeSync();

      when(
        () => mockRemoteDataSource.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn('path');

      when(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenAnswer((_) async => 'path');

      when(
        () => mockRemoteDataSource.createCoverSignedUrl(
          path: 'path',
          expiresIn: any(named: 'expiresIn'),
        ),
      ).thenAnswer((_) async => 'https://ex.com/cover.png');

      when(
        () => mockRemoteDataSource.updateCardCover(
          cardId: any(named: 'cardId'),
          coverUrl: any(named: 'coverUrl'),
        ),
      ).thenAnswer((_) async {});

      final result = await repository.uploadCoverImage(
        boardId: 'b',
        cardId: 'c',
        imageFile: exact5Mb,
      );

      expect(result.isRight, isTrue);
      verify(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).called(1);
    });

    test('3.8. uploadCoverImage: Ảnh bìa 5MB + 1 byte -> 0 cuộc gọi tới remoteDataSource', () async {
      final overCover = File('${tempDir.path}/over_5mb.png');
      final raf = overCover.openSync(mode: FileMode.write);
      raf.truncateSync(5 * 1024 * 1024 + 1);
      raf.closeSync();

      final result = await repository.uploadCoverImage(
        boardId: 'b',
        cardId: 'c',
        imageFile: overCover,
      );

      expect(result.leftOrNull, isA<ValidationFailure>());
      expect(
        result.leftOrNull?.message,
        equals(
          'Kích thước ảnh bìa vượt quá giới hạn 5MB. Vui lòng chọn ảnh khác.',
        ),
      );
      verifyZeroInteractions(mockRemoteDataSource);
    });
  });
}
