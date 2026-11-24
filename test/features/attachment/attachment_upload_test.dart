import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/constants/supabase_constants.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/attachment/data/datasources/attachment_remote_data_source.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/data/repositories/attachment_repository_impl.dart';
import 'package:taks_management_kanban/features/attachment/domain/repositories/attachment_repository.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_bloc.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_event.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_state.dart';

// Giả lập kho lưu trữ và tệp tin phục vụ kiểm thử
class MockAttachmentRepository extends Mock implements AttachmentRepository {
  @override
  Future<Either<Failure, File>> getAttachmentFile(
    Attachment attachment,
  ) async =>
      const Left(NotFoundFailure('Chưa tải nội dung trong ca kiểm thử này.'));

  @override
  Stream<List<Attachment>> watchAttachments(String cardId) async* {
    final result = await getAttachments(cardId);
    yield result.fold((failure) => throw failure, (items) => items);
  }
}

class MockAttachmentRemoteDataSource extends Mock
    implements AttachmentRemoteDataSource {}

class MockFile extends Mock implements File {}

void main() {
  setUpAll(() {
    registerFallbackValue(File(''));
  });

  late MockAttachmentRepository mockRepository;
  late AttachmentBloc attachmentBloc;

  // Dữ liệu mẫu phục vụ kiểm thử
  final testAttachment = Attachment(
    id: 'att-1',
    cardId: 'card-1',
    uploadedBy: 'user-1',
    fileName: 'tai_lieu_du_an.pdf',
    fileUrl: 'board-1/card-1/1700000000_tai_lieu_du_an.pdf',
    fileType: 'application/pdf',
    fileSize: 1024 * 1024, // 1MB
    createdAt: DateTime(2026, 10, 10, 8, 0, 0),
  );

  final testAttachments = [
    testAttachment,
    Attachment(
      id: 'att-2',
      cardId: 'card-1',
      uploadedBy: 'user-1',
      fileName: 'anh_minh_hoa.png',
      fileUrl: 'board-1/card-1/1700000001_anh_minh_hoa.png',
      fileType: 'image/png',
      fileSize: 500 * 1024, // 500KB
      createdAt: DateTime(2026, 10, 10, 8, 30, 0),
    ),
  ];

  // Giả lập các đối tượng tệp tin với dung lượng khác nhau
  late MockFile mockValidCoverFile;
  late MockFile mockExact5MBCoverFile;
  late MockFile mockOversizedCoverFile;
  late MockFile mockEdge5MBPlus1File;

  late MockFile mockValidAttachmentFile;
  late MockFile mockExact20MBAttachmentFile;
  late MockFile mockOversizedAttachmentFile;
  late MockFile mockEdge20MBPlus1File;

  setUp(() {
    mockRepository = MockAttachmentRepository();
    attachmentBloc = AttachmentBloc(repository: mockRepository);

    // 1. Ảnh bìa hợp lệ: 2MB (<5MB)
    mockValidCoverFile = MockFile();
    when(() => mockValidCoverFile.path)
        .thenReturn('/test/assets/cover_2mb.png');
    when(() => mockValidCoverFile.length())
        .thenAnswer((_) async => 2 * 1024 * 1024);
    when(() => mockValidCoverFile.lengthSync()).thenReturn(2 * 1024 * 1024);

    // 2. Ảnh bìa chính xác 5MB (5 * 1024 * 1024 bytes)
    mockExact5MBCoverFile = MockFile();
    when(() => mockExact5MBCoverFile.path)
        .thenReturn('/test/assets/cover_exact_5mb.jpg');
    when(() => mockExact5MBCoverFile.length())
        .thenAnswer((_) async => 5 * 1024 * 1024);
    when(() => mockExact5MBCoverFile.lengthSync()).thenReturn(5 * 1024 * 1024);

    // 3. Ảnh bìa vượt quá dung lượng: 6MB (>5MB)
    mockOversizedCoverFile = MockFile();
    when(() => mockOversizedCoverFile.path)
        .thenReturn('/test/assets/heavy_cover_6mb.png');
    when(() => mockOversizedCoverFile.length())
        .thenAnswer((_) async => 6 * 1024 * 1024);
    when(() => mockOversizedCoverFile.lengthSync()).thenReturn(6 * 1024 * 1024);

    // 4. Ảnh bìa vượt quá dung lượng đúng 1 byte (5MB + 1 byte = 5,242,881 bytes)
    mockEdge5MBPlus1File = MockFile();
    when(() => mockEdge5MBPlus1File.path)
        .thenReturn('/test/assets/cover_5mb_plus_1.png');
    when(() => mockEdge5MBPlus1File.length())
        .thenAnswer((_) async => 5 * 1024 * 1024 + 1);
    when(() => mockEdge5MBPlus1File.lengthSync())
        .thenReturn(5 * 1024 * 1024 + 1);

    // 5. Tệp đính kèm hợp lệ: 1MB (<20MB)
    mockValidAttachmentFile = MockFile();
    when(() => mockValidAttachmentFile.path)
        .thenReturn('/test/docs/document_1mb.pdf');
    when(() => mockValidAttachmentFile.length())
        .thenAnswer((_) async => 1024 * 1024);
    when(() => mockValidAttachmentFile.lengthSync()).thenReturn(1024 * 1024);

    // 6. Tệp đính kèm chính xác 20MB (20 * 1024 * 1024 bytes)
    mockExact20MBAttachmentFile = MockFile();
    when(() => mockExact20MBAttachmentFile.path)
        .thenReturn('/test/docs/doc_exact_20mb.zip');
    when(() => mockExact20MBAttachmentFile.length())
        .thenAnswer((_) async => 20 * 1024 * 1024);
    when(() => mockExact20MBAttachmentFile.lengthSync())
        .thenReturn(20 * 1024 * 1024);

    // 7. Tệp đính kèm vượt quá dung lượng: 25MB (>20MB)
    mockOversizedAttachmentFile = MockFile();
    when(() => mockOversizedAttachmentFile.path)
        .thenReturn('/test/docs/huge_archive_25mb.zip');
    when(() => mockOversizedAttachmentFile.length())
        .thenAnswer((_) async => 25 * 1024 * 1024);
    when(() => mockOversizedAttachmentFile.lengthSync())
        .thenReturn(25 * 1024 * 1024);

    // 8. Tệp đính kèm vượt quá dung lượng đúng 1 byte (20MB + 1 byte = 20,971,521 bytes)
    mockEdge20MBPlus1File = MockFile();
    when(() => mockEdge20MBPlus1File.path)
        .thenReturn('/test/docs/doc_20mb_plus_1.pdf');
    when(() => mockEdge20MBPlus1File.length())
        .thenAnswer((_) async => 20 * 1024 * 1024 + 1);
    when(() => mockEdge20MBPlus1File.lengthSync())
        .thenReturn(20 * 1024 * 1024 + 1);
  });

  tearDown(() {
    attachmentBloc.close();
  });

  // PHÂN HỆ KIỂM THỬ 1: TC_ATT_001
  group('TC_ATT_001: Tải lên file ảnh bìa hợp lệ (<5MB) và quản lý ảnh bìa thẻ', () {
    const expectedCoverUrl =
        'https://supabase.co/storage/v1/object/public/covers/board-1/card-1/1700000000_cover.png';

    blocTest<AttachmentBloc, AttachmentState>(
      '1.1. Tải lên file ảnh bìa hợp lệ (<5MB) thành công lên bucket covers và phát ra [AttachmentLoading, AttachmentCoverUpdated]',
      build: () {
        when(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockValidCoverFile,
          ),
        ).thenAnswer((_) async => const Right(expectedCoverUrl));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadCoverImageEvent(
          boardId: 'board-1',
          cardId: 'card-1',
          imageFile: mockValidCoverFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(expectedCoverUrl),
      ],
      verify: (_) {
        verify(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockValidCoverFile,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.2. Tải lên ảnh bìa ở ngưỡng biên chính xác 5MB thành công gọi repository',
      build: () {
        when(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockExact5MBCoverFile,
          ),
        ).thenAnswer((_) async => const Right(expectedCoverUrl));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadCoverImageEvent(
          boardId: 'board-1',
          cardId: 'card-1',
          imageFile: mockExact5MBCoverFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(expectedCoverUrl),
      ],
      verify: (_) {
        verify(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockExact5MBCoverFile,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.3. Đặt ảnh đính kèm có sẵn làm ảnh bìa (SetAsCoverEvent) thành công và phát ra [AttachmentLoading, AttachmentCoverUpdated]',
      build: () {
        when(
          () => mockRepository.setCoverUrl(
            cardId: 'card-1',
            coverUrl: expectedCoverUrl,
          ),
        ).thenAnswer((_) async => const Right(null));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        const SetAsCoverEvent(cardId: 'card-1', coverUrl: expectedCoverUrl),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(expectedCoverUrl),
      ],
      verify: (_) {
        verify(
          () => mockRepository.setCoverUrl(
            cardId: 'card-1',
            coverUrl: expectedCoverUrl,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.4. Gỡ ảnh bìa khỏi thẻ (RemoveCoverEvent) thành công',
      build: () {
        when(
          () => mockRepository.removeCoverImage(
            cardId: 'card-1',
            coverPath: expectedCoverUrl,
          ),
        ).thenAnswer((_) async => const Right(null));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        const RemoveCoverEvent(cardId: 'card-1', coverPath: expectedCoverUrl),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(''),
      ],
      verify: (_) {
        verify(
          () => mockRepository.removeCoverImage(
            cardId: 'card-1',
            coverPath: expectedCoverUrl,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.4.1. Gỡ ảnh bìa khỏi thẻ khi BLoC đang ở trạng thái AttachmentLoaded vẫn phát ra AttachmentCoverUpdated đồng bộ',
      build: () {
        when(
          () => mockRepository.removeCoverImage(
            cardId: 'card-1',
            coverPath: expectedCoverUrl,
          ),
        ).thenAnswer((_) async => const Right(null));
        return attachmentBloc;
      },
      seed: () => AttachmentLoaded(testAttachments, coverUrl: expectedCoverUrl),
      act: (bloc) => bloc.add(
        const RemoveCoverEvent(cardId: 'card-1', coverPath: expectedCoverUrl),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(''),
      ],
      verify: (_) {
        verify(
          () => mockRepository.removeCoverImage(
            cardId: 'card-1',
            coverPath: expectedCoverUrl,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.5. Nạp danh sách tệp đính kèm (LoadAttachmentsEvent) thành công phát ra [AttachmentLoading, AttachmentLoaded]',
      build: () {
        when(() => mockRepository.getAttachments('card-1'))
            .thenAnswer((_) async => Right(testAttachments));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(const LoadAttachmentsEvent('card-1')),
      expect: () => [
        const AttachmentLoading(),
        AttachmentLoaded(testAttachments),
      ],
      verify: (_) {
        verify(() => mockRepository.getAttachments('card-1')).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.6. Tải lên tệp đính kèm hợp lệ (<20MB) thành công phát ra [AttachmentLoading, AttachmentLoaded]',
      build: () {
        when(
          () => mockRepository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockValidAttachmentFile,
          ),
        ).thenAnswer((_) async => Right(testAttachment));
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadAttachmentEvent(
          boardId: 'board-1',
          cardId: 'card-1',
          file: mockValidAttachmentFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        AttachmentLoaded([testAttachment]),
      ],
      verify: (_) {
        verify(
          () => mockRepository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockValidAttachmentFile,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.7. Tải lên tệp đính kèm sau khi gỡ ảnh bìa vẫn bảo toàn các tệp cũ trong danh sách',
      build: () {
        when(
          () => mockRepository.removeCoverImage(
            cardId: 'card-1',
            coverPath: expectedCoverUrl,
          ),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockRepository.uploadAttachment(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockValidAttachmentFile,
          ),
        ).thenAnswer((_) async => Right(testAttachment));
        return attachmentBloc;
      },
      seed: () => AttachmentLoaded(testAttachments, coverUrl: expectedCoverUrl),
      act: (bloc) async {
        bloc.add(
          const RemoveCoverEvent(cardId: 'card-1', coverPath: expectedCoverUrl),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        bloc.add(
          UploadAttachmentEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockValidAttachmentFile,
          ),
        );
      },
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(''),
        const AttachmentLoading(),
        AttachmentLoaded([...testAttachments, testAttachment]),
      ],
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '1.8. Xóa tệp đính kèm sau khi cập nhật ảnh bìa vẫn bảo toàn các tệp còn lại và ảnh bìa',
      build: () {
        when(
          () => mockRepository.setCoverUrl(
            cardId: 'card-1',
            coverUrl: expectedCoverUrl,
          ),
        ).thenAnswer((_) async => const Right(null));
        when(
          () => mockRepository.deleteAttachment(
            attachmentId: 'att-1',
            storagePath: any(named: 'storagePath'),
            cardId: 'card-1',
          ),
        ).thenAnswer((_) async => const Right(false));
        return attachmentBloc;
      },
      seed: () => AttachmentLoaded(testAttachments),
      act: (bloc) async {
        bloc.add(
          const SetAsCoverEvent(cardId: 'card-1', coverUrl: expectedCoverUrl),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
        bloc.add(
          const DeleteAttachmentEvent(
            attachmentId: 'att-1',
            storagePath: 'board-1/card-1/1700000000_tai_lieu_du_an.pdf',
          ),
        );
      },
      expect: () => [
        const AttachmentLoading(),
        const AttachmentCoverUpdated(expectedCoverUrl),
        const AttachmentLoading(),
        AttachmentLoaded([testAttachments[1]], coverUrl: expectedCoverUrl),
      ],
    );
  });

  // PHÂN HỆ KIỂM THỬ 2: TC_ATT_002
  group(
    'TC_ATT_002: Chặn tải file vượt quá dung lượng ngay tại máy không gọi mạng',
    () {
      blocTest<AttachmentBloc, AttachmentState>(
        '2.1. Chặn file vượt quá dung lượng (>20MB) ngay trên máy không gọi mạng (verifyNever)',
        build: () => attachmentBloc,
        act: (bloc) => bloc.add(
          UploadAttachmentEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockOversizedAttachmentFile,
          ),
        ),
        expect: () => [
          const AttachmentLoading(),
          const AttachmentFailureState(
            'Kích thước tệp vượt quá giới hạn 20MB. Vui lòng chọn tệp nhỏ hơn.',
          ),
        ],
        verify: (_) {
          verifyNever(
            () => mockRepository.uploadAttachment(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              file: any(named: 'file'),
            ),
          );
        },
      );

      blocTest<AttachmentBloc, AttachmentState>(
        '2.2. Chặn file tài liệu vượt quá 20MB đúng 1 byte (20MB + 1 byte) ngay tại máy không gọi mạng',
        build: () => attachmentBloc,
        act: (bloc) => bloc.add(
          UploadAttachmentEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockEdge20MBPlus1File,
          ),
        ),
        expect: () => [
          const AttachmentLoading(),
          const AttachmentFailureState(
            'Kích thước tệp vượt quá giới hạn 20MB. Vui lòng chọn tệp nhỏ hơn.',
          ),
        ],
        verify: (_) {
          verifyNever(
            () => mockRepository.uploadAttachment(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              file: any(named: 'file'),
            ),
          );
        },
      );

      blocTest<AttachmentBloc, AttachmentState>(
        '2.3. Chặn ảnh bìa vượt quá dung lượng (>5MB) ngay trên máy không gọi mạng (verifyNever)',
        build: () => attachmentBloc,
        act: (bloc) => bloc.add(
          UploadCoverImageEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockOversizedCoverFile,
          ),
        ),
        expect: () => [
          const AttachmentLoading(),
          const AttachmentFailureState(
            'Kích thước ảnh bìa vượt quá giới hạn 5MB. Vui lòng chọn ảnh khác.',
          ),
        ],
        verify: (_) {
          verifyNever(
            () => mockRepository.uploadCoverImage(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              imageFile: any(named: 'imageFile'),
            ),
          );
        },
      );

      blocTest<AttachmentBloc, AttachmentState>(
        '2.4. Chặn ảnh bìa vượt quá 5MB đúng 1 byte (5MB + 1 byte) ngay trên máy không gọi mạng',
        build: () => attachmentBloc,
        act: (bloc) => bloc.add(
          UploadCoverImageEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            imageFile: mockEdge5MBPlus1File,
          ),
        ),
        expect: () => [
          const AttachmentLoading(),
          const AttachmentFailureState(
            'Kích thước ảnh bìa vượt quá giới hạn 5MB. Vui lòng chọn ảnh khác.',
          ),
        ],
        verify: (_) {
          verifyNever(
            () => mockRepository.uploadCoverImage(
              boardId: any(named: 'boardId'),
              cardId: any(named: 'cardId'),
              imageFile: any(named: 'imageFile'),
            ),
          );
        },
      );

      blocTest<AttachmentBloc, AttachmentState>(
        '2.5. Chấp nhận tệp đính kèm ở giới hạn biên chính xác 20.0MB không bị chặn tại máy',
        build: () {
          when(
            () => mockRepository.uploadAttachment(
              boardId: 'board-1',
              cardId: 'card-1',
              file: mockExact20MBAttachmentFile,
            ),
          ).thenAnswer((_) async => Right(testAttachment));
          return attachmentBloc;
        },
        act: (bloc) => bloc.add(
          UploadAttachmentEvent(
            boardId: 'board-1',
            cardId: 'card-1',
            file: mockExact20MBAttachmentFile,
          ),
        ),
        expect: () => [
          const AttachmentLoading(),
          AttachmentLoaded([testAttachment]),
        ],
        verify: (_) {
          verify(
            () => mockRepository.uploadAttachment(
              boardId: 'board-1',
              cardId: 'card-1',
              file: mockExact20MBAttachmentFile,
            ),
          ).called(1);
        },
      );
    },
  );

  // PHÂN HỆ KIỂM THỬ 3: TC_SEC_003
  group('TC_SEC_003: Ngăn chặn truy cập tệp từ Bucket của Bảng khác và chuyển đổi lỗi Storage RLS', () {
    blocTest<AttachmentBloc, AttachmentState>(
      '3.1. Bắt lỗi 403 Forbidden / Access Denied từ Storage RLS và chuyển đổi thành AttachmentFailureState tiếng Việt có dấu',
      build: () {
        when(
          () => mockRepository.uploadAttachment(
            boardId: 'board-other',
            cardId: 'card-other',
            file: any(named: 'file'),
          ),
        ).thenAnswer(
          (_) async => const Left(
            PermissionFailure('Bạn không có quyền truy cập tệp đính kèm này.'),
          ),
        );
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadAttachmentEvent(
          boardId: 'board-other',
          cardId: 'card-other',
          file: mockValidAttachmentFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentFailureState(
          'Bạn không có quyền truy cập tệp đính kèm này.',
        ),
      ],
      verify: (_) {
        verify(
          () => mockRepository.uploadAttachment(
            boardId: 'board-other',
            cardId: 'card-other',
            file: mockValidAttachmentFile,
          ),
        ).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '3.2. Bắt ngoại lệ PermissionFailure ném ra trực tiếp và chuyển đổi thành AttachmentFailureState',
      build: () {
        when(
          () => mockRepository.uploadAttachment(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            file: any(named: 'file'),
          ),
        ).thenThrow(
          const PermissionFailure(
            'Bạn không có quyền truy cập tệp đính kèm này.',
          ),
        );
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadAttachmentEvent(
          boardId: 'board-other',
          cardId: 'card-other',
          file: mockValidAttachmentFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentFailureState(
          'Bạn không có quyền truy cập tệp đính kèm này.',
        ),
      ],
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '3.3. BLoC hiển thị PermissionFailure đã được Repository ánh xạ',
      build: () {
        when(
          () => mockRepository.uploadAttachment(
            boardId: any(named: 'boardId'),
            cardId: any(named: 'cardId'),
            file: any(named: 'file'),
          ),
        ).thenThrow(
          const PermissionFailure(
            'Bạn không có quyền truy cập tệp đính kèm này.',
          ),
        );
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadAttachmentEvent(
          boardId: 'board-other',
          cardId: 'card-other',
          file: mockValidAttachmentFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentFailureState(
          'Bạn không có quyền truy cập tệp đính kèm này.',
        ),
      ],
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '3.4. Bắt lỗi 403 Forbidden khi tải danh sách tệp đính kèm của Bảng không có quyền',
      build: () {
        when(() => mockRepository.getAttachments('card-other')).thenAnswer(
          (_) async => const Left(
            PermissionFailure('Bạn không có quyền truy cập tệp đính kèm này.'),
          ),
        );
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(const LoadAttachmentsEvent('card-other')),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentFailureState(
          'Bạn không có quyền truy cập tệp đính kèm này.',
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.getAttachments('card-other')).called(1);
      },
    );

    blocTest<AttachmentBloc, AttachmentState>(
      '3.5. Bắt lỗi RLS 403 Forbidden khi tải ảnh bìa lên Bảng không có quyền truy cập',
      build: () {
        when(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-other',
            cardId: 'card-other',
            imageFile: any(named: 'imageFile'),
          ),
        ).thenAnswer(
          (_) async => const Left(
            PermissionFailure('Bạn không có quyền truy cập tệp đính kèm này.'),
          ),
        );
        return attachmentBloc;
      },
      act: (bloc) => bloc.add(
        UploadCoverImageEvent(
          boardId: 'board-other',
          cardId: 'card-other',
          imageFile: mockValidCoverFile,
        ),
      ),
      expect: () => [
        const AttachmentLoading(),
        const AttachmentFailureState(
          'Bạn không có quyền truy cập tệp đính kèm này.',
        ),
      ],
      verify: (_) {
        verify(
          () => mockRepository.uploadCoverImage(
            boardId: 'board-other',
            cardId: 'card-other',
            imageFile: mockValidCoverFile,
          ),
        ).called(1);
      },
    );

    test('3.6. Cấp độ Repository: Chuyển đổi StorageException mã lỗi 403 thành PermissionFailure tiếng Việt chuẩn xác', () async {
      final mockRemoteDataSource = MockAttachmentRemoteDataSource();
      final repository = AttachmentRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
      );

      final tempDir = Directory.systemTemp.createTempSync('sec_test_');
      final secretFile = File('${tempDir.path}/secret_document.pdf');
      secretFile.writeAsBytesSync(List.filled(1024 * 50, 1)); // 50KB

      when(
        () => mockRemoteDataSource.buildStoragePath(
          boardId: any(named: 'boardId'),
          cardId: any(named: 'cardId'),
          fileName: any(named: 'fileName'),
        ),
      ).thenReturn('board-foreign/card-foreign/secret_document.pdf');

      when(
        () => mockRemoteDataSource.uploadToStorage(
          bucket: SupabaseConstants.attachmentsBucket,
          path: any(named: 'path'),
          file: any(named: 'file'),
          mimeType: any(named: 'mimeType'),
        ),
      ).thenThrow(const StorageException('Access Denied', statusCode: '403'));

      final result = await repository.uploadAttachment(
        boardId: 'board-foreign',
        cardId: 'card-foreign',
        file: secretFile,
      );

      expect(result.isLeft, isTrue);
      result.fold(
        (failure) {
          expect(failure, isA<PermissionFailure>());
          expect(
            failure.message,
            equals('Bạn không có quyền truy cập tệp đính kèm này.'),
          );
        },
        (_) => fail(
          'Yêu cầu không được thành công khi vi phạm chính sách bảo mật RLS',
        ),
      );

      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
