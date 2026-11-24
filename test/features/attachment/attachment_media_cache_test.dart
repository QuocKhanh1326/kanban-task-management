import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/attachment/presentation/attachment_media_cache.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_thumbnail.dart';

void main() {
  testWidgets(
    'Ảnh thu nhỏ giữ yêu cầu đang chạy khi dựng lại và đổi nguồn thì tải lại',
    (tester) async {
      var calls = 0;
      final item = Attachment(
        id: 'a',
        cardId: 'c',
        uploadedBy: 'u',
        fileName: 'Ảnh',
        fileUrl: 'path',
        fileType: 'image/png',
        fileSize: 1,
        createdAt: DateTime.utc(2026),
      );
      Widget host(Attachment value) => MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 100,
            height: 100,
            child: AttachmentThumbnail(
              item: value,
              localFile: null,
              load: () async {
                calls++;
                return null;
              },
            ),
          ),
        ),
      );
      await tester.pumpWidget(host(item));
      await tester.pump();
      await tester.pumpWidget(host(item.copyWith(fileName: 'Tên mới')));
      await tester.pump();
      expect(calls, 1);
      await tester.pumpWidget(host(item.copyWith(fileUrl: 'nguồn mới')));
      await tester.pump();
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  test('Cache hiển thị tách theo phạm vi, kiểm tra file và dung lượng trước khi dùng', () async {
    final folder = await Directory.systemTemp.createTemp('media_scope_');
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/ảnh').writeAsBytes([1, 2, 3]);
    final a = AttachmentMediaCache();
    final b = AttachmentMediaCache();
    a.rememberFile('path', file);
    a.rememberUrl('path', 'signed');
    expect(a.localFile('path', size: 3)?.path, file.path);
    expect(a.localFile('path', size: 4), isNull);
    expect(a.displayUrl('path'), 'signed');
    expect(b.localFile('path'), isNull);
    expect(b.displayUrl('path'), 'path');
    await file.delete();
    expect(a.localFile('path'), isNull);
  });
}
