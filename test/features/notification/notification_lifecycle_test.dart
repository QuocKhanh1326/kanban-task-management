import 'package:taks_management_kanban/features/notification/domain/entities/app_notification.dart';

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_event.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_state.dart';
import 'package:taks_management_kanban/features/notification/data/models/notification_model.dart';
import 'package:taks_management_kanban/features/notification/domain/repositories/notification_repository.dart';

class _Repository extends Mock implements NotificationRepository {}

void main() {
  setUpAll(() => registerFallbackValue(NotificationSubscription(() async {})));
  final item = NotificationModel(
    id: 'n',
    userId: 'a',
    actorId: 'actor',
    boardId: 'board',
    title: 'Thông báo',
    type: 'MENTION',
    message: 'Chào',
    createdAt: DateTime.utc(2026, 10, 29),
  );
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 30));

  test('RA09: callback kênh đã hủy không sửa danh sách phiên mới', () async {
    final repository = _Repository();
    final inserts = <String, void Function(AppNotification)>{};
    final deletes = <String, void Function(String)>{};
    var cancelled = 0;
    when(() => repository.getNotifications(any())).thenAnswer(
      (call) async => Right([
        item.copyWith(
          id: call.positionalArguments[0] as String,
          userId: call.positionalArguments[0] as String,
        ),
      ]),
    );
    when(
      () => repository.subscribeToNotifications(
        userId: any(named: 'userId'),
        onInserted: any(named: 'onInserted'),
        onUpdated: any(named: 'onUpdated'),
        onDeleted: any(named: 'onDeleted'),
      ),
    ).thenAnswer((call) {
      final account = call.namedArguments[#userId] as String;
      inserts[account] =
          call.namedArguments[#onInserted] as void Function(AppNotification);
      deletes[account] =
          call.namedArguments[#onDeleted] as void Function(String);
      return NotificationSubscription(() async {
        cancelled++;
      });
    });
    when(() => repository.unsubscribe(any())).thenAnswer(
      (call) => (call.positionalArguments.single as NotificationSubscription)
          .cancel(),
    );
    final bloc = NotificationBloc(repository: repository);
    bloc.add(const LoadNotifications('a'));
    await settle();
    bloc.add(const LoadNotifications('a'));
    await settle();
    verify(
      () => repository.subscribeToNotifications(
        userId: 'a',
        onInserted: any(named: 'onInserted'),
        onUpdated: any(named: 'onUpdated'),
        onDeleted: any(named: 'onDeleted'),
      ),
    ).called(1);
    bloc.add(const LoadNotifications('b'));
    await settle();
    inserts['a']!(item);
    deletes['a']!('b');
    await settle();
    expect((bloc.state as NotificationLoaded).notifications.single.userId, 'b');
    expect(cancelled, 1);
    await bloc.close();
    expect(cancelled, 2);
    inserts['b']!(item.copyWith(userId: 'b'));
  });

  test(
    'RA09: thông báo đến khi đang tải không bị snapshot cũ làm mất',
    () async {
      final repository = _Repository();
      final result = Completer<Either<Failure, List<AppNotification>>>();
      when(() => repository.getNotifications('a'))
          .thenAnswer((_) => result.future);
      final bloc = NotificationBloc(repository: repository);
      addTearDown(bloc.close);
      bloc.add(const LoadNotifications('a'));
      await settle();
      bloc.add(NotificationReceivedRealtime(item.copyWith(id: 'new')));
      await settle();
      result.complete(Right([item]));
      await settle();
      expect(
        (bloc.state as NotificationLoaded).notifications.map((n) => n.id),
        containsAll(['n', 'new']),
      );
    },
  );

  test('RA09: ghi lỗi không làm mất thông báo hoặc số chưa đọc', () async {
    final repository = _Repository();
    when(() => repository.getNotifications('a'))
        .thenAnswer((_) async => Right([item]));
    when(() => repository.markAsRead('n'))
        .thenAnswer((_) async => const Left(ServerFailure('Không thể lưu.')));
    final bloc = NotificationBloc(repository: repository);
    addTearDown(bloc.close);
    bloc.add(const LoadNotifications('a'));
    await settle();
    bloc.add(const MarkAsRead('n'));
    await settle();
    expect((bloc.state as NotificationLoaded).unreadCount, 1);
  });

  test('RA09: lượt tải cũ không ghi đè kết quả tài khoản mới', () async {
    final repository = _Repository();
    final old = Completer<Either<Failure, List<AppNotification>>>();
    when(() => repository.getNotifications('a')).thenAnswer((_) => old.future);
    when(() => repository.getNotifications('b'))
        .thenAnswer((_) async => Right([item.copyWith(id: 'b', userId: 'b')]));
    final bloc = NotificationBloc(repository: repository);
    addTearDown(bloc.close);
    bloc.add(const LoadNotifications('a'));
    await settle();
    bloc.add(const LoadNotifications('b'));
    await settle();
    old.complete(Right([item]));
    await settle();
    expect((bloc.state as NotificationLoaded).notifications.single.userId, 'b');
  });
}
