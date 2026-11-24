import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/services/offline_sync_events.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/domain/repositories/attachment_repository.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_bloc.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_event.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_state.dart';

class _Repository extends Mock implements AttachmentRepository {}

void main() {
  setUpAll(() => registerFallbackValue(File('')));
  test('Tải lên A hoàn tất muộn không ghi state của thẻ B đang mở', () async {
    final repo = _Repository();
    final response = Completer<Either<Failure, Attachment>>();
    final started = Completer<void>();
    final folder = await Directory.systemTemp.createTemp(
      'attachment_lifecycle_',
    );
    addTearDown(() => folder.delete(recursive: true));
    final file = await File('${folder.path}/a.txt').writeAsString('A');
    when(
      () => repo.uploadAttachment(
        boardId: 'b',
        cardId: 'A',
        file: any(named: 'file'),
      ),
    ).thenAnswer((_) {
      started.complete();
      return response.future;
    });
    when(() => repo.watchAttachments('B')).thenAnswer((_) => Stream.value([]));
    final bloc = AttachmentBloc(repository: repo);
    bloc.add(UploadAttachmentEvent(boardId: 'b', cardId: 'A', file: file));
    await started.future;
    bloc.add(const LoadAttachmentsEvent('B'));
    await pumpEventQueue();
    OfflineSyncEvents.completions.add(null);
    await pumpEventQueue();
    verify(() => repo.watchAttachments('B')).called(1);
    response.complete(
      Right(
        Attachment(
          id: 'fileA',
          cardId: 'A',
          uploadedBy: 'u',
          fileName: 'a.txt',
          fileUrl: 'pathA',
          fileType: 'text/plain',
          fileSize: 1,
          createdAt: DateTime.utc(2026),
        ),
      ),
    );
    await pumpEventQueue();
    expect((bloc.state as AttachmentLoaded).attachments, isEmpty);
    verify(() => repo.watchAttachments('B')).called(1);
    await bloc.close();
  });
}
