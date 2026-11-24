import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/attachment/data/models/attachment_model.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';

void main() {
  final time = DateTime.utc(2026, 10, 29, 2, 3, 4);
  Attachment attachment({
    String name = 'Ảnh.PNG',
    String type = '',
    int size = 1536,
  }) => Attachment(
    id: 'a',
    cardId: 'c',
    uploadedBy: 'u',
    fileName: name,
    fileUrl: 'b/c/tệp',
    fileType: type,
    fileSize: size,
    createdAt: time,
  );

  test(
    'RA-07A: DTO chuyển đủ tám trường và giữ serialization sau khi qua domain',
    () {
      final dto = AttachmentModel.fromEntity(attachment());
      final entity = dto.toEntity();
      expect(entity, attachment());
      expect(entity, isNot(isA<AttachmentModel>()));
      expect(AttachmentModel.fromLocalMap(dto.toLocalMap()).toEntity(), entity);
      expect(AttachmentModel.fromMap(dto.toMap()).toEntity(), entity);
      expect(
        [
          entity.id,
          entity.cardId,
          entity.uploadedBy,
          entity.fileName,
          entity.fileUrl,
          entity.fileType,
          entity.fileSize,
          entity.createdAt,
        ],
        ['a', 'c', 'u', 'Ảnh.PNG', 'b/c/tệp', '', 1536, time],
      );
    },
  );

  test('RA-07A: Entity giữ phân loại, dung lượng và copyWith bất biến', () {
    final original = attachment();
    final changed = original.copyWith(
      fileName: 'Tài liệu.PDF',
      fileSize: 1048576,
    );
    expect(original.isImage, isTrue);
    expect(original.formattedSize, '1.5 KB');
    expect(changed.isPdf, isTrue);
    expect(changed.isDocument, isTrue);
    expect(changed.formattedSize, '1.0 MB');
    expect(original.fileName, 'Ảnh.PNG');
    expect(original.copyWith(), original);
    expect(original.copyWith().hashCode, original.hashCode);
    expect(attachment(name: 'tệp', type: 'image/jpeg').isImage, isTrue);
    expect(attachment(name: 'bảng.XLSX', size: 1023).formattedSize, '1023 B');
    expect(attachment(name: 'bảng.XLSX').isDocument, isTrue);
    expect(attachment(name: 'tệp.bin').isDocument, isFalse);
  });

  test('RA-07A: Domain không nhập data, Flutter hoặc Supabase', () {
    for (final file
        in Directory('lib/features/attachment/domain')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      for (final forbidden in [
        'data/',
        'package:flutter/',
        'supabase_flutter',
        'AttachmentModel',
      ]) {
        expect(source, isNot(contains(forbidden)), reason: file.path);
      }
    }
  });

  test('RA-07A: BLoC và widget đính kèm nhận entity thay cho DTO', () {
    for (final file
        in Directory('lib/features/attachment/presentation')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))) {
      final source = file.readAsStringSync();
      expect(
        source,
        isNot(contains('models/attachment_model.dart')),
        reason: file.path,
      );
      expect(source, isNot(contains('AttachmentModel')), reason: file.path);
    }
  });
}
