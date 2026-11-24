import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_event.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_state.dart';
import 'package:taks_management_kanban/features/notification/data/models/notification_model.dart';
import 'package:taks_management_kanban/features/notification/domain/repositories/notification_repository.dart';

class MockNotificationRepository extends Mock
    implements NotificationRepository {}

class MockRealtimeChannel extends Mock implements NotificationSubscription {}

class FakeRealtimeChannel extends Fake implements NotificationSubscription {}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeRealtimeChannel());
  });

  late MockNotificationRepository mockRepository;
  late MockRealtimeChannel mockRealtimeChannel;
  late NotificationBloc notificationBloc;

  final testCreatedAt = DateTime(2026, 10, 18, 10, 0, 0);

  final testNotif1 = NotificationModel(
    id: 'notif-1',
    userId: 'user-1',
    actorId: 'actor-1',
    actorName: 'Nguyễn Văn A',
    actorAvatarUrl: 'https://example.com/a.png',
    boardId: 'board-1',
    cardId: 'card-1',
    title: 'Giao việc thiết kế',
    type: 'CARD_ASSIGNED',
    message: 'Bạn được gán vào thẻ',
    isRead: false,
    createdAt: testCreatedAt,
  );

  final testNotif2 = NotificationModel(
    id: 'notif-2',
    userId: 'user-1',
    actorId: 'actor-2',
    actorName: 'Trần Thị B',
    actorAvatarUrl: 'https://example.com/b.png',
    boardId: 'board-1',
    cardId: 'card-2',
    title: 'Nhắc tên trong bình luận',
    type: 'MENTION',
    message: 'Trần Thị B đã nhắc đến bạn',
    isRead: true,
    createdAt: testCreatedAt.add(const Duration(minutes: 5)),
  );

  final testNotif3 = NotificationModel(
    id: 'notif-3',
    userId: 'user-1',
    actorId: 'actor-3',
    boardId: 'board-1',
    title: 'Hệ thống cập nhật',
    type: 'SYSTEM',
    message: 'Hệ thống đã sao lưu dữ liệu',
    isRead: false,
    createdAt: testCreatedAt.add(const Duration(minutes: 10)),
  );

  setUp(() {
    mockRepository = MockNotificationRepository();
    mockRealtimeChannel = MockRealtimeChannel();
    when(() => mockRepository.unsubscribe(any())).thenAnswer((_) async {});
    notificationBloc = NotificationBloc(repository: mockRepository);
  });

  tearDown(() {
    notificationBloc.close();
  });

  group('NotificationBloc Tests', () {
    test('Khởi tạo trạng thái ban đầu là NotificationInitial', () {
      expect(notificationBloc.state, const NotificationInitial());
    });

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_001: Tải danh sách thông báo thành công và tính toán unreadCount chính xác',
      build: () {
        when(() => mockRepository.getNotifications('user-1'))
            .thenAnswer((_) async => Right([testNotif1, testNotif2]));
        when(
          () => mockRepository.subscribeToNotifications(
            userId: any(named: 'userId'),
            onInserted: any(named: 'onInserted'),
            onUpdated: any(named: 'onUpdated'),
            onDeleted: any(named: 'onDeleted'),
          ),
        ).thenReturn(mockRealtimeChannel);
        return notificationBloc;
      },
      act: (bloc) => bloc.add(const LoadNotifications('user-1')),
      expect: () => [
        const NotificationLoading(),
        NotificationLoaded(
          notifications: [testNotif1, testNotif2],
          unreadCount: 1, // testNotif1 is unread, testNotif2 is read
          currentFilter: 'all',
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.getNotifications('user-1')).called(1);
        verify(
          () => mockRepository.subscribeToNotifications(
            userId: 'user-1',
            onInserted: any(named: 'onInserted'),
            onUpdated: any(named: 'onUpdated'),
            onDeleted: any(named: 'onDeleted'),
          ),
        ).called(1);
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_002: Tải thông báo thất bại phát ra NotificationError',
      build: () {
        when(() => mockRepository.getNotifications(any())).thenAnswer(
          (_) async => const Left(ServerFailure('Lỗi kết nối máy chủ.')),
        );
        return notificationBloc;
      },
      act: (bloc) => bloc.add(const LoadNotifications('user-1')),
      expect: () => [
        const NotificationLoading(),
        const NotificationError('Lỗi kết nối máy chủ.'),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_003: Đánh dấu đã đọc 1 thông báo (MarkAsRead) giảm unreadCount',
      build: () {
        when(() => mockRepository.markAsRead('notif-1'))
            .thenAnswer((_) async => const Right(null));
        return notificationBloc;
      },
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif2],
        unreadCount: 1,
      ),
      act: (bloc) => bloc.add(const MarkAsRead('notif-1')),
      expect: () => [
        NotificationLoaded(
          notifications: [testNotif1.copyWith(isRead: true), testNotif2],
          unreadCount: 0,
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.markAsRead('notif-1')).called(1);
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_004: Đánh dấu tất cả đã đọc (MarkAllAsRead) chuyển toàn bộ sang isRead=true',
      build: () {
        when(() => mockRepository.markAllAsRead(any()))
            .thenAnswer((_) async => const Right(null));
        return notificationBloc;
      },
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif3],
        unreadCount: 2,
      ),
      act: (bloc) => bloc.add(const MarkAllAsRead('user-1')),
      expect: () => [
        NotificationLoaded(
          notifications: [
            testNotif1.copyWith(isRead: true),
            testNotif3.copyWith(isRead: true),
          ],
          unreadCount: 0,
        ),
      ],
      verify: (_) {
        verify(() => mockRepository.markAllAsRead('user-1')).called(1);
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_005: Xóa thông báo (DeleteNotification) loại bỏ bản ghi và cập nhật unreadCount',
      build: () {
        when(() => mockRepository.deleteNotification('notif-1'))
            .thenAnswer((_) async => const Right(null));
        return notificationBloc;
      },
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif2],
        unreadCount: 1,
      ),
      act: (bloc) => bloc.add(const DeleteNotification('notif-1')),
      expect: () => [
        NotificationLoaded(notifications: [testNotif2], unreadCount: 0),
      ],
      verify: (_) {
        verify(() => mockRepository.deleteNotification('notif-1')).called(1);
      },
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_006: Nhận thông báo Realtime mới chèn lên đầu danh sách và tăng unreadCount',
      build: () => notificationBloc,
      seed: () =>
          NotificationLoaded(notifications: [testNotif1], unreadCount: 1),
      act: (bloc) => bloc.add(NotificationReceivedRealtime(testNotif3)),
      expect: () => [
        NotificationLoaded(
          notifications: [testNotif3, testNotif1],
          unreadCount: 2,
        ),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_007: Chống trùng lặp (Deduplication) khi nhận thông báo Realtime có ID đã tồn tại',
      build: () => notificationBloc,
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif2],
        unreadCount: 1,
      ),
      act: (bloc) => bloc.add(
        NotificationReceivedRealtime(
          testNotif1.copyWith(message: 'Nội dung cập nhật mới'),
        ),
      ),
      expect: () => [
        NotificationLoaded(
          notifications: [
            testNotif1.copyWith(message: 'Nội dung cập nhật mới'),
            testNotif2,
          ],
          unreadCount: 1,
        ),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_008: Cập nhật thông báo qua Realtime (NotificationUpdatedRealtime)',
      build: () => notificationBloc,
      seed: () =>
          NotificationLoaded(notifications: [testNotif1], unreadCount: 1),
      act: (bloc) => bloc.add(
        NotificationUpdatedRealtime(testNotif1.copyWith(isRead: true)),
      ),
      expect: () => [
        NotificationLoaded(
          notifications: [testNotif1.copyWith(isRead: true)],
          unreadCount: 0,
        ),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_009: Xóa thông báo qua Realtime (NotificationDeletedRealtime)',
      build: () => notificationBloc,
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif2],
        unreadCount: 1,
      ),
      act: (bloc) => bloc.add(const NotificationDeletedRealtime('notif-1')),
      expect: () => [
        NotificationLoaded(notifications: [testNotif2], unreadCount: 0),
      ],
    );

    blocTest<NotificationBloc, NotificationState>(
      'TC_NOTIF_010: Chuyển đổi bộ lọc danh mục (NotificationFilterChanged) lọc đúng 3 tab',
      build: () => notificationBloc,
      seed: () => NotificationLoaded(
        notifications: [testNotif1, testNotif2, testNotif3],
        currentFilter: 'all',
      ),
      act: (bloc) async {
        bloc.add(const NotificationFilterChanged('mentions'));
        bloc.add(const NotificationFilterChanged('assigned'));
        bloc.add(const NotificationFilterChanged('all'));
      },
      expect: () => [
        NotificationLoaded(
          notifications: [testNotif1, testNotif2, testNotif3],
          currentFilter: 'mentions',
          filteredNotifications: [testNotif2],
          unreadCount: 2,
        ),
        NotificationLoaded(
          notifications: [testNotif1, testNotif2, testNotif3],
          currentFilter: 'assigned',
          filteredNotifications: [testNotif1],
          unreadCount: 2,
        ),
        NotificationLoaded(
          notifications: [testNotif1, testNotif2, testNotif3],
          currentFilter: 'all',
          filteredNotifications: [testNotif1, testNotif2, testNotif3],
          unreadCount: 2,
        ),
      ],
    );

    test('TC_NOTIF_011: Giải phóng kênh WebSocket Realtime khi đóng BLoC (Anti-Leak Lifecycle)', () async {
      when(() => mockRepository.getNotifications('user-1'))
          .thenAnswer((_) async => Right([testNotif1]));
      when(
        () => mockRepository.subscribeToNotifications(
          userId: any(named: 'userId'),
          onInserted: any(named: 'onInserted'),
          onUpdated: any(named: 'onUpdated'),
          onDeleted: any(named: 'onDeleted'),
        ),
      ).thenReturn(mockRealtimeChannel);

      final bloc = NotificationBloc(repository: mockRepository);
      bloc.add(const LoadNotifications('user-1'));
      await pumpEventQueue();

      // Đóng BLoC
      await bloc.close();

      // Kiểm chứng kênh được gỡ bỏ an toàn chống rò rỉ bộ nhớ
      verify(() => mockRepository.unsubscribe(mockRealtimeChannel)).called(1);
    });
  });
}
