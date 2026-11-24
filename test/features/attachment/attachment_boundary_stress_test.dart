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
    tempDir = Directory.systemTemp.createTempSync('challenger_stress_test_');
    repository = attachmentTestRepository(mockRemoteDataSource, tempDir);
  });

  tearDown(() async {
    await closeAttachmentDatabase();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  group(
    'STRESS TEST 1: Boundary Limits (Cover Image: 5MB & Attachment: 20MB)',
    () {
      const exact5MB = 5 * 1024 * 1024; // 5,242,880 bytes
      const exact5MBPlus1 = exact5MB + 1; // 5,242,881 bytes
      const exact20MB = 20 * 1024 * 1024; // 20,971,520 bytes
      const exact20MBPlus1 = exact20MB + 1; // 20,971,521 bytes

      test(
        '1.1. Exactly 5MB cover image MUST be allowed (<= 5MB rule)',
        () async {
          final file = File('${tempDir.path}/exact_5mb.jpg');
          final raf = file.openSync(mode: FileMode.write);
          raf.truncateSync(exact5MB);
          raf.closeSync();

          expect(file.lengthSync(), equals(exact5MB));

          when(
            () => mockRemoteDataSource.buildStoragePath(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              fileName: any(named: 'fileName'),
            ),
          ).thenReturn('board-1/card-1/exact_5mb.jpg');

          when(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.coversBucket,
              path: any(named: 'path'),
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).thenAnswer((_) async => 'board-1/card-1/exact_5mb.jpg');

          when(
            () => mockRemoteDataSource.createCoverSignedUrl(
              path: any(named: 'path'),
              expiresIn: any(named: 'expiresIn'),
            ),
          ).thenAnswer(
            (_) async =>
                'https://supabase.co/storage/v1/object/sign/covers/board-1/card-1/exact_5mb.jpg?token=sig',
          );

          when(
            () => mockRemoteDataSource.updateCardCover(
              cardId: any(named: 'cardId'),
              coverUrl: any(named: 'coverUrl'),
            ),
          ).thenAnswer((_) async {});

          final result = await repository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: file,
          );

          expect(
            result.isRight,
            isTrue,
            reason: 'Exactly 5MB should pass <= 5MB limit',
          );
          verify(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.coversBucket,
              path: any(named: 'path'),
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).called(1);
        },
      );

      test(
        '1.2. Exactly 5MB + 1 byte cover image MUST be blocked (> 5MB rule)',
        () async {
          final file = File('${tempDir.path}/exact_5mb_plus_1.jpg');
          final raf = file.openSync(mode: FileMode.write);
          raf.truncateSync(exact5MBPlus1);
          raf.closeSync();

          expect(file.lengthSync(), equals(exact5MBPlus1));

          final result = await repository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: file,
          );

          expect(result.isLeft, isTrue);
          expect(result.leftOrNull, isA<ValidationFailure>());
          expect(result.leftOrNull?.message, contains('5MB'));
          verifyZeroInteractions(mockRemoteDataSource);
        },
      );

      test(
        '1.3. Exactly 20MB attachment file MUST be allowed (<= 20MB rule)',
        () async {
          final file = File('${tempDir.path}/exact_20mb.pdf');
          final raf = file.openSync(mode: FileMode.write);
          raf.truncateSync(exact20MB);
          raf.closeSync();

          expect(file.lengthSync(), equals(exact20MB));

          final expectedAttachment = AttachmentModel(
            id: 'att-20mb',
            cardId: 'card-1',
            uploadedBy: 'user-1',
            fileName: 'exact_20mb.pdf',
            fileUrl: 'path',
            fileType: 'application/pdf',
            fileSize: exact20MB,
            createdAt: DateTime.now(),
          );

          when(
            () => mockRemoteDataSource.buildStoragePath(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              fileName: any(named: 'fileName'),
            ),
          ).thenReturn('board-1/card-1/exact_20mb.pdf');

          when(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.attachmentsBucket,
              path: any(named: 'path'),
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).thenAnswer((_) async => 'board-1/card-1/exact_20mb.pdf');

          when(
            () => mockRemoteDataSource.insertAttachmentRecord(
              cardId: any(named: 'cardId'),
              fileName: any(named: 'fileName'),
              fileUrl: any(named: 'fileUrl'),
              fileType: any(named: 'fileType'),
              fileSize: any(named: 'fileSize'),
            ),
          ).thenAnswer((_) async => expectedAttachment);

          final result = await repository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: file,
          );

          expect(
            result.isRight,
            isTrue,
            reason: 'Exactly 20MB should pass <= 20MB limit',
          );
          verify(
            () => mockRemoteDataSource.uploadToStorage(
              bucket: SupabaseConstants.attachmentsBucket,
              path: any(named: 'path'),
              file: any(named: 'file'),
              mimeType: any(named: 'mimeType'),
            ),
          ).called(1);
        },
      );

      test('1.4. Exactly 20MB + 1 byte attachment file MUST be blocked (> 20MB rule)', () async {
        final file = File('${tempDir.path}/exact_20mb_plus_1.pdf');
        final raf = file.openSync(mode: FileMode.write);
        raf.truncateSync(exact20MBPlus1);
        raf.closeSync();

        expect(file.lengthSync(), equals(exact20MBPlus1));

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: file,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ValidationFailure>());
        expect(result.leftOrNull?.message, contains('20MB'));
        verifyZeroInteractions(mockRemoteDataSource);
      });

      test(
        '1.5. Empty file (0 bytes) for cover image MUST be blocked',
        () async {
          final file = File('${tempDir.path}/empty_cover.jpg');
          file.writeAsBytesSync([]);

          final result = await repository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: file,
          );

          expect(result.isLeft, isTrue);
          expect(result.leftOrNull, isA<ValidationFailure>());
          expect(result.leftOrNull?.message, contains('0 bytes'));
          verifyZeroInteractions(mockRemoteDataSource);
        },
      );

      test(
        '1.6. Empty file (0 bytes) for attachment MUST be blocked',
        () async {
          final file = File('${tempDir.path}/empty_attachment.txt');
          file.writeAsBytesSync([]);

          final result = await repository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: file,
          );

          expect(result.isLeft, isTrue);
          expect(result.leftOrNull, isA<ValidationFailure>());
          expect(result.leftOrNull?.message, contains('0 bytes'));
          verifyZeroInteractions(mockRemoteDataSource);
        },
      );

      test('1.7. Non-existent file for cover image MUST be blocked', () async {
        final nonExistent = File('${tempDir.path}/not_found_cover.jpg');

        final result = await repository.uploadCoverImage(
          boardId: 'board-1',
          cardId: 'card-1',
          imageFile: nonExistent,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ValidationFailure>());
        expect(result.leftOrNull?.message, contains('không tồn tại'));
        verifyZeroInteractions(mockRemoteDataSource);
      });

      test('1.8. Non-existent file for attachment MUST be blocked', () async {
        final nonExistent = File('${tempDir.path}/not_found_att.pdf');

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: nonExistent,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ValidationFailure>());
        expect(result.leftOrNull?.message, contains('không tồn tại'));
        verifyZeroInteractions(mockRemoteDataSource);
      });
    },
  );

  group('STRESS TEST 2: Path Generation & Filename Sanitization', () {
    final ds = AttachmentRemoteDataSourceImpl(
      client: SupabaseClient('https://dummy.supabase.co', 'dummyKey'),
    );
    final fixedTime = DateTime.fromMillisecondsSinceEpoch(1760000000000);

    test(
      '2.1. Path traversal attacks are sanitized (../../etc/passwd -> passwd)',
      () {
        final pathUnix = ds.buildStoragePath(
          boardId: 'board-1',
          cardId: 'card-1',
          fileName: '../../etc/passwd',
          timestamp: fixedTime,
        );
        expect(pathUnix, equals('board-1/card-1/1760000000000_passwd'));

        final pathWindows = ds.buildStoragePath(
          boardId: 'board-1',
          cardId: 'card-1',
          fileName: r'..\..\Windows\System32\cmd.exe',
          timestamp: fixedTime,
        );
        expect(pathWindows, equals('board-1/card-1/1760000000000_cmd.exe'));
      },
    );

    test(
      '2.2. Vietnamese accented filenames are safely replaced with underscores',
      () {
        final path = ds.buildStoragePath(
          boardId: 'board-1',
          cardId: 'card-1',
          fileName: 'Báo cáo kế hoạch Q4.docx',
          timestamp: fixedTime,
        );
        // Ký tự tiếng Việt có dấu được chuẩn hóa để tránh lỗi mã hóa trên S3 và Supabase Storage
        expect(path, startsWith('board-1/card-1/1760000000000_'));
        expect(path.endsWith('.docx'), isTrue);
        expect(path.contains(' '), isFalse);
      },
    );

    test('2.3. Special characters and dangerous URL characters are stripped or replaced', () {
      final path = ds.buildStoragePath(
        boardId: 'board-1',
        cardId: 'card-1',
        fileName: 'file!@#\$%^&*()+={}[]|;:"<>,?~`\'.pdf',
        timestamp: fixedTime,
      );
      expect(path, startsWith('board-1/card-1/1760000000000_'));
      expect(path.endsWith('.pdf'), isTrue);
      // Kiểm tra các ký tự nguy hiểm đã được loại bỏ khỏi đường dẫn
      expect(path.contains('!'), isFalse);
      expect(path.contains('@'), isFalse);
      expect(path.contains('#'), isFalse);
      expect(path.contains('\$'), isFalse);
      expect(path.contains('%'), isFalse);
      expect(path.contains('^'), isFalse);
      expect(path.contains('&'), isFalse);
      expect(path.contains('*'), isFalse);
      expect(path.contains('?'), isFalse);
    });

    test('2.4. Dotfiles or filename without extension', () {
      final pathNoExt = ds.buildStoragePath(
        boardId: 'b1',
        cardId: 'c1',
        fileName: 'Dockerfile',
        timestamp: fixedTime,
      );
      expect(pathNoExt, equals('b1/c1/1760000000000_Dockerfile'));

      final pathDotfile = ds.buildStoragePath(
        boardId: 'b1',
        cardId: 'c1',
        fileName: '.env',
        timestamp: fixedTime,
      );
      expect(pathDotfile, equals('b1/c1/1760000000000_.env'));
    });

    test('2.5. RLS prefix requirement: first folder segment MUST always be boardId', () {
      final path = ds.buildStoragePath(
        boardId: '47d2f939-f9c4-4b5f-9721-a3f2d011f0a8',
        cardId: '98d78901-abcd-ef01-2345-6789abcdef01',
        fileName: 'document.pdf',
        timestamp: fixedTime,
      );
      final segments = path.split('/');
      expect(segments.length, equals(3));
      expect(segments[0], equals('47d2f939-f9c4-4b5f-9721-a3f2d011f0a8'));
      expect(segments[1], equals('98d78901-abcd-ef01-2345-6789abcdef01'));
      expect(segments[2], startsWith('1760000000000_'));
    });
  });

  group('STRESS TEST 3: Rollback & Error Resilience', () {
    test(
      '3.1. Database insert failure triggers storage delete rollback',
      () async {
        final file = File('${tempDir.path}/rollback_test.pdf');
        file.writeAsBytesSync([1, 2, 3, 4]);

        const expectedPath = 'board-1/card-1/1760000000_rollback_test.pdf';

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

        // Giả lập sự cố cơ sở dữ liệu (ví dụ: PostgrestException 500 hoặc timeout)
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
            code: '500',
          ),
        );

        // Kỳ vọng cuộc gọi xóa hoàn tác trên Storage
        when(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: expectedPath,
          ),
        ).thenAnswer((_) async {});

        final result = await repository.uploadAttachment(
          boardId: 'board-1',
          cardId: 'card-1',
          file: file,
        );

        expect(result.isLeft, isTrue);
        expect(result.leftOrNull, isA<ServerFailure>());

        // Xác minh thao tác hoàn tác deleteFromStorage được gọi chính xác 1 lần
        verify(
          () => mockRemoteDataSource.deleteFromStorage(
            bucket: SupabaseConstants.attachmentsBucket,
            path: expectedPath,
          ),
        ).called(1);
      },
    );

    test('3.2. Storage rollback failure does not crash the system', () async {
      final file = File('${tempDir.path}/double_failure.pdf');
      file.writeAsBytesSync([1, 2, 3]);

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
      ).thenThrow(const PostgrestException(message: 'DB failed'));

      // Bản thân thao tác hoàn tác xóa tệp cũng thất bại
      when(
        () => mockRemoteDataSource.deleteFromStorage(
          bucket: any(named: 'bucket'),
          path: any(named: 'path'),
        ),
      ).thenThrow(const StorageException('Storage rollback failed'));

      final result = await repository.uploadAttachment(
        boardId: 'b1',
        cardId: 'c1',
        file: file,
      );

      // Không được ném ngoại lệ không kiểm soát, phải trả về Left(ServerFailure)
      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<ServerFailure>());
    });

    test('3.3. Storage 404 error maps to NotFoundFailure', () async {
      when(
        () => mockRemoteDataSource.createSignedUrl(
          path: 'non_existent/file.pdf',
          expiresIn: any(named: 'expiresIn'),
        ),
      ).thenThrow(
        const StorageException('The resource was not found', statusCode: '404'),
      );

      final result = await repository.getSignedUrl('non_existent/file.pdf');

      expect(result.isLeft, isTrue);
      expect(result.leftOrNull, isA<NotFoundFailure>());
      expect(result.leftOrNull?.message, contains('Không tìm thấy'));
    });
  });

  group('STRESS TEST 4: AttachmentModel Formatted Size Edge Cases', () {
    test('4.1. Edge cases of formattedSize: 0 B, 1023 B, 1024 B, 1MB - 1B, 1MB, 20MB', () {
      AttachmentModel modelWithSize(int size) => AttachmentModel(
        id: '1',
        cardId: 'c1',
        uploadedBy: 'u1',
        fileName: 'f',
        fileUrl: 'u',
        fileType: 't',
        fileSize: size,
        createdAt: DateTime.now(),
      );

      expect(modelWithSize(0).formattedSize, equals('0 B'));
      expect(modelWithSize(1).formattedSize, equals('1 B'));
      expect(modelWithSize(1023).formattedSize, equals('1023 B'));
      expect(modelWithSize(1024).formattedSize, equals('1.0 KB'));
      expect(modelWithSize(1024 * 1024 - 1).formattedSize, equals('1024.0 KB'));
      expect(modelWithSize(1024 * 1024).formattedSize, equals('1.0 MB'));
      expect(modelWithSize(5 * 1024 * 1024).formattedSize, equals('5.0 MB'));
      expect(modelWithSize(20 * 1024 * 1024).formattedSize, equals('20.0 MB'));
    });
  });
}
