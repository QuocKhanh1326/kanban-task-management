import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/attachment/data/models/attachment_model.dart';

void main() {
  group(
    'TC_ATT_MODEL_001: Kiểm thử AttachmentModel serialization và helpers',
    () {
      final testCreatedAt = DateTime.parse('2026-10-10T10:00:00.000Z');

      final testAttachment = AttachmentModel(
        id: 'att-123',
        cardId: 'card-456',
        uploadedBy: 'user-789',
        fileName: 'bao_cao_tai_chinh.pdf',
        fileUrl: 'board-1/card-456/1760000000_bao_cao_tai_chinh.pdf',
        fileType: 'application/pdf',
        fileSize: 2097152, // 2MB
        createdAt: testCreatedAt,
      );

      test(
        '1. fromMap chuyển đổi JSON Map chuẩn sang AttachmentModel chính xác',
        () {
          final map = {
            'id': 'att-123',
            'card_id': 'card-456',
            'uploaded_by': 'user-789',
            'file_name': 'bao_cao_tai_chinh.pdf',
            'file_url': 'board-1/card-456/1760000000_bao_cao_tai_chinh.pdf',
            'file_type': 'application/pdf',
            'file_size': 2097152,
            'created_at': '2026-10-10T10:00:00.000Z',
          };

          final model = AttachmentModel.fromMap(map);

          expect(model.id, equals('att-123'));
          expect(model.cardId, equals('card-456'));
          expect(model.uploadedBy, equals('user-789'));
          expect(model.fileName, equals('bao_cao_tai_chinh.pdf'));
          expect(
            model.fileUrl,
            equals('board-1/card-456/1760000000_bao_cao_tai_chinh.pdf'),
          );
          expect(model.fileType, equals('application/pdf'));
          expect(model.fileSize, equals(2097152));
          expect(model.createdAt, equals(testCreatedAt));
        },
      );

      test('2. fromMap hỗ trợ bí danh uploader_id, file_path và mime_type tương thích ngược', () {
        final map = {
          'id': 'att-fallback',
          'card_id': 'card-456',
          'uploader_id': 'user-fallback',
          'file_name': 'hinh_anh.png',
          'file_path': 'board-1/card-456/1760000000_hinh_anh.png',
          'mime_type': 'image/png',
          'file_size': 1024,
          'created_at': '2026-10-10T10:00:00.000Z',
        };

        final model = AttachmentModel.fromMap(map);

        expect(model.id, equals('att-fallback'));
        expect(model.uploadedBy, equals('user-fallback'));
        expect(
          model.fileUrl,
          equals('board-1/card-456/1760000000_hinh_anh.png'),
        );
        expect(model.fileType, equals('image/png'));
      });

      test(
        '3. toMap chuyển đổi AttachmentModel sang Map JSON để lưu trữ Supabase',
        () {
          final map = testAttachment.toMap();

          expect(map['id'], equals('att-123'));
          expect(map['card_id'], equals('card-456'));
          expect(map['uploaded_by'], equals('user-789'));
          expect(map['file_name'], equals('bao_cao_tai_chinh.pdf'));
          expect(
            map['file_url'],
            equals('board-1/card-456/1760000000_bao_cao_tai_chinh.pdf'),
          );
          expect(map['file_type'], equals('application/pdf'));
          expect(map['file_size'], equals(2097152));
          expect(map['created_at'], equals('2026-10-10T10:00:00.000Z'));
        },
      );

      test('4. copyWith tạo bản sao mới với các trường được ghi đè', () {
        final updated = testAttachment.copyWith(
          fileName: 'ten_moi.pdf',
          fileSize: 4194304,
        );

        expect(updated.id, equals('att-123'));
        expect(updated.fileName, equals('ten_moi.pdf'));
        expect(updated.fileSize, equals(4194304));
        expect(updated.cardId, equals('card-456'));
        expect(updated.uploadedBy, equals('user-789'));
      });

      test(
        '5. formattedSize định dạng dung lượng byte, KB và MB chuẩn xác',
        () {
          final small = testAttachment.copyWith(fileSize: 500);
          expect(small.formattedSize, equals('500 B'));

          final medium = testAttachment.copyWith(fileSize: 1536); // 1.5 KB
          expect(medium.formattedSize, equals('1.5 KB'));

          final large = testAttachment.copyWith(fileSize: 5242880); // 5.0 MB
          expect(large.formattedSize, equals('5.0 MB'));
        },
      );

      test('6. Tiện ích isImage, isPdf và isDocument phân loại chính xác định dạng tệp', () {
        final pdfAtt = testAttachment.copyWith(
          fileType: 'application/pdf',
          fileName: 'tai_lieu.pdf',
        );
        expect(pdfAtt.isPdf, isTrue);
        expect(pdfAtt.isDocument, isTrue);
        expect(pdfAtt.isImage, isFalse);

        final imgAtt = testAttachment.copyWith(
          fileType: 'image/png',
          fileName: 'anh_bia.png',
        );
        expect(imgAtt.isImage, isTrue);
        expect(imgAtt.isPdf, isFalse);

        final docAtt = testAttachment.copyWith(
          fileType: 'application/msword',
          fileName: 'ke_hoach.docx',
        );
        expect(docAtt.isDocument, isTrue);
        expect(docAtt.isImage, isFalse);
      });

      test('7. So sánh bằng (operator ==) và hashCode nhất quán', () {
        final duplicate = AttachmentModel(
          id: 'att-123',
          cardId: 'card-456',
          uploadedBy: 'user-789',
          fileName: 'bao_cao_tai_chinh.pdf',
          fileUrl: 'board-1/card-456/1760000000_bao_cao_tai_chinh.pdf',
          fileType: 'application/pdf',
          fileSize: 2097152,
          createdAt: testCreatedAt,
        );

        expect(testAttachment, equals(duplicate));
        expect(testAttachment.hashCode, equals(duplicate.hashCode));
      });
    },
  );
}
