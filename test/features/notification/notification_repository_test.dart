import 'package:taks_management_kanban/features/notification/data/repositories/notification_repository_impl.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/notification/data/datasources/notification_remote_data_source.dart';
import 'package:taks_management_kanban/features/notification/data/models/notification_model.dart';
import 'package:taks_management_kanban/features/notification/domain/repositories/notification_repository.dart';

class MockNotificationRemoteDataSource extends Mock
    implements NotificationRemoteDataSource {}

class MockRealtimeChannel extends Mock implements RealtimeChannel {}

class FakeRealtimeChannel extends Fake implements RealtimeChannel {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeRealtimeChannel());
  });

  late MockNotificationRemoteDataSource mockRemoteDataSource;
  late NotificationRepositoryImpl repository;
  late MockRealtimeChannel mockRealtimeChannel;

  final testCreatedAt = DateTime(2026, 10, 18, 10, 0, 0);

  final testNotifications = [
    NotificationModel(
      id: 'notif-1',
      userId: 'user-1',
      actorId: 'actor-1',
      actorName: 'Nguyễn Văn A',
      actorAvatarUrl: 'https://example.com/a.png',
      boardId: 'board-1',
      cardId: 'card-1',
      title: 'Được giao việc mới',
      type: 'CARD_ASSIGNED',
      message: 'Nguyễn Văn A đã thêm bạn vào thẻ',
      isRead: false,
      createdAt: testCreatedAt,
    ),
    NotificationModel(
      id: 'notif-2',
      userId: 'user-1',
      actorId: 'actor-2',
      actorName: 'Trần Thị B',
      actorAvatarUrl: 'https://example.com/b.png',
      boardId: 'board-1',
      cardId: 'card-2',
      title: 'Nhắc tên bạn trong bình luận',
      type: 'MENTION',
      message: 'Trần Thị B đã nhắc tên bạn trong bình luận',
      isRead: true,
      createdAt: testCreatedAt.add(const Duration(minutes: 10)),
    ),
  ];

  setUp(() {
    mockRemoteDataSource = MockNotificationRemoteDataSource();
    mockRealtimeChannel = MockRealtimeChannel();
    repository = NotificationRepositoryImpl(
      remoteDataSource: mockRemoteDataSource,
    );
  });

  test(
    'Đọc thông báo bị RLS ẩn trả lỗi quyền thay vì dựng từ payload',
    () async {
      when(() => mockRemoteDataSource.getNotificationById('n'))
          .thenAnswer((_) async => null);
      final result = await repository.getNotificationById('n');
      expect(result.leftOrNull, isA<PermissionFailure>());
    },
  );
  test('Đọc thông báo giữ nguyên định danh bình luận máy chủ', () async {
    when(() => mockRemoteDataSource.getNotificationById('notif-1'))
        .thenAnswer((_) async => testNotifications.first);
    final result = await repository.getNotificationById('notif-1');
    expect(result.rightOrNull!.id, 'notif-1');
    expect(result.rightOrNull!.userId, 'user-1');
  });

  group('NotificationRepositoryImpl Tests', () {
    test(
      '1. getNotifications thành công trả về Right(List<NotificationModel>)',
      () async {
        when(() => mockRemoteDataSource.getNotifications('user-1'))
            .thenAnswer((_) async => testNotifications);

        final result = await repository.getNotifications('user-1');

        expect(result.isRight, true);
        expect(result.rightOrNull, testNotifications);
        verify(() => mockRemoteDataSource.getNotifications('user-1')).called(1);
      },
    );

    test('2. getNotifications thất bại trả về Left(ServerFailure)', () async {
      when(() => mockRemoteDataSource.getNotifications('user-1'))
          .thenThrow(Exception('Lỗi mạng kết nối'));

      final result = await repository.getNotifications('user-1');

      expect(result.isLeft, true);
      expect(result.leftOrNull, isA<ServerFailure>());
    });

    test('3. getNotifications không có userId và không có session trả về Left(AuthFailure)', () async {
      final result = await repository.getNotifications('');

      expect(result.isLeft, true);
      expect(result.leftOrNull, isA<AuthFailure>());
      verifyNever(() => mockRemoteDataSource.getNotifications(any()));
    });

    test('4. markAsRead thành công trả về Right(null)', () async {
      when(() => mockRemoteDataSource.markAsRead('notif-1'))
          .thenAnswer((_) async {});

      final result = await repository.markAsRead('notif-1');

      expect(result.isRight, true);
      verify(() => mockRemoteDataSource.markAsRead('notif-1')).called(1);
    });

    test('5. markAsRead lỗi trả về Left(ServerFailure)', () async {
      when(() => mockRemoteDataSource.markAsRead('notif-1'))
          .thenThrow(Exception('Lỗi CSDL'));

      final result = await repository.markAsRead('notif-1');

      expect(result.isLeft, true);
      expect(result.leftOrNull, isA<ServerFailure>());
    });

    test('6. markAllAsRead thành công trả về Right(null)', () async {
      when(() => mockRemoteDataSource.markAllAsRead('user-1'))
          .thenAnswer((_) async {});

      final result = await repository.markAllAsRead('user-1');

      expect(result.isRight, true);
      verify(() => mockRemoteDataSource.markAllAsRead('user-1')).called(1);
    });

    test('7. markAllAsRead không có userId trả về Left(AuthFailure)', () async {
      final result = await repository.markAllAsRead('');

      expect(result.isLeft, true);
      expect(result.leftOrNull, isA<AuthFailure>());
    });

    test('8. deleteNotification thành công trả về Right(null)', () async {
      when(() => mockRemoteDataSource.deleteNotification('notif-1'))
          .thenAnswer((_) async {});

      final result = await repository.deleteNotification('notif-1');

      expect(result.isRight, true);
      verify(() => mockRemoteDataSource.deleteNotification('notif-1'))
          .called(1);
    });

    test('9. deleteNotification lỗi trả về Left(ServerFailure)', () async {
      when(() => mockRemoteDataSource.deleteNotification('notif-1'))
          .thenThrow(Exception('Lỗi xóa'));

      final result = await repository.deleteNotification('notif-1');

      expect(result.isLeft, true);
      expect(result.leftOrNull, isA<ServerFailure>());
    });

    test('10. subscribeToNotifications gọi datasource trả về channel', () {
      when(
        () => mockRemoteDataSource.subscribeToNotifications(
          userId: any(named: 'userId'),
          onInserted: any(named: 'onInserted'),
          onUpdated: any(named: 'onUpdated'),
          onDeleted: any(named: 'onDeleted'),
        ),
      ).thenReturn(mockRealtimeChannel);

      final channel = repository.subscribeToNotifications(
        userId: 'user-1',
        onInserted: (_) {},
        onUpdated: (_) {},
        onDeleted: (_) {},
      );

      expect(channel, isA<NotificationSubscription>());
    });

    test('11. unsubscribe gọi datasource giải phóng channel an toàn', () async {
      when(() => mockRemoteDataSource.unsubscribe(any()))
          .thenAnswer((_) async {});

      await repository.unsubscribe(
        NotificationSubscription(
          () => mockRemoteDataSource.unsubscribe(mockRealtimeChannel),
        ),
      );

      verify(() => mockRemoteDataSource.unsubscribe(mockRealtimeChannel))
          .called(1);
    });
  });
}
