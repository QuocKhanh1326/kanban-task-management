import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/services/offline_sync_events.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/domain/repositories/attachment_repository.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_bloc.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_event.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_state.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/label_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';
import 'package:taks_management_kanban/features/comment/domain/repositories/comment_repository.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_event.dart';

class _Attachments extends Mock implements AttachmentRepository {}

class _Labels extends Mock implements LabelRepository {}

class _Comments extends Mock implements CommentRepository {}

void main() {
  setUp(() => AppDatabase.instance.accountIdProvider = () => 'A');
  tearDown(() => AppDatabase.instance.accountIdProvider = null);

  test('RA08: Tệp mở sẵn nhận đối soát, giữ danh sách khi làm mới và bỏ tài khoản khác', () async {
    final repo = _Attachments();
    var reads = 0;
    final file = Attachment(
      id: 'f',
      cardId: 'c',
      uploadedBy: 'A',
      fileName: 'Tệp',
      fileUrl: 'path',
      fileType: 'text/plain',
      fileSize: 1,
      createdAt: DateTime.utc(2026),
    );
    when(() => repo.watchAttachments('c'))
        .thenAnswer((_) => Stream.value(++reads == 1 ? [] : [file]));
    final bloc = AttachmentBloc(repository: repo);
    final states = <AttachmentState>[];
    final subscription = bloc.stream.listen(states.add);
    bloc.add(const LoadAttachmentsEvent('c'));
    await pumpEventQueue();
    states.clear();
    OfflineSyncEvents.completions.add('B');
    await pumpEventQueue();
    expect(reads, 1);
    OfflineSyncEvents.completions.add('A');
    await pumpEventQueue();
    expect((bloc.state as AttachmentLoaded).attachments, [file]);
    expect(states.whereType<AttachmentLoading>(), isEmpty);
    await bloc.close();
    OfflineSyncEvents.completions.add('A');
    await pumpEventQueue();
    expect(reads, 2);
    await subscription.cancel();
  });

  test(
    'RA08: Nhãn mở sẵn nhận đối soát và kết quả cũ không đè bảng mới',
    () async {
      final repo = _Labels();
      when(() => repo.readCachedBoardLabels(any())).thenAnswer((_) async => []);
      final old = Completer<List<BoardLabel>>();
      var reads = 0;
      const label = BoardLabel(
        id: 'l',
        boardId: 'new',
        name: 'Nhãn',
        colorHex: '#123456',
      );
      when(() => repo.fetchBoardLabels('old')).thenAnswer((_) => old.future);
      when(() => repo.fetchBoardLabels('new')).thenAnswer((_) async {
        reads++;
        return [label];
      });
      final bloc = LabelBloc(repository: repo);
      bloc.add(const LabelsRequested(boardId: 'old'));
      await pumpEventQueue();
      bloc.add(const LabelsRequested(boardId: 'new'));
      await pumpEventQueue();
      old.completeError(StateError('Lỗi của bảng cũ'));
      await pumpEventQueue();
      expect((bloc.state as LabelLoaded).labels, [label]);
      OfflineSyncEvents.completions.add('B');
      await pumpEventQueue();
      expect(reads, 1);
      OfflineSyncEvents.completions.add('A');
      await pumpEventQueue();
      expect(reads, 2);
      await bloc.close();
      OfflineSyncEvents.completions.add('A');
      await pumpEventQueue();
      expect(reads, 2);
    },
  );

  test(
    'RA08: Bình luận do app quản lý không mở kênh thứ hai, vẫn nhận đối soát',
    () async {
      final repo = _Comments();
      var reads = 0;
      when(() => repo.watchComments('c')).thenAnswer((_) {
        reads++;
        return Stream.value([]);
      });
      when(() => repo.getActivityLogs('c')).thenAnswer((_) async => []);
      final bloc = CommentBloc(repository: repo, realtimeManagedByApp: true);
      bloc.add(const CommentsLoadRequested('c'));
      await pumpEventQueue();
      OfflineSyncEvents.completions.add('A');
      await pumpEventQueue();
      expect(reads, 2);
      verifyNever(
        () => repo.subscribeCardRealtime(
          cardId: any(named: 'cardId'),
          onCommentInserted: any(named: 'onCommentInserted'),
          onCommentDeleted: any(named: 'onCommentDeleted'),
          onActivityLogInserted: any(named: 'onActivityLogInserted'),
        ),
      );
      await bloc.close();
    },
  );
}
