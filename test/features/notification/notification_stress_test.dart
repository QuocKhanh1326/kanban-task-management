import 'package:taks_management_kanban/features/notification/domain/entities/app_notification.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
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

  setUp(() {
    mockRepository = MockNotificationRepository();
    mockRealtimeChannel = MockRealtimeChannel();
    when(() => mockRepository.unsubscribe(any())).thenAnswer((_) async {});
  });

  group('Adversarial Stress Test: Relative Time Boundaries', () {
    final baseTime = DateTime(2026, 10, 18, 12, 0, 0);

    test('Kiểm tra mốc thời gian tương lai và âm: phải trả về "Vừa xong"', () {
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.add(const Duration(seconds: 10)),
          baseTime,
        ),
        'Vừa xong',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.add(const Duration(hours: 1)),
          baseTime,
        ),
        'Vừa xong',
      );
    });

    test('Kiểm tra mốc thời gian tức thì (0 đến 44 giây): "Vừa xong"', () {
      expect(
        NotificationModel.formatRelativeTime(baseTime, baseTime),
        'Vừa xong',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(seconds: 44)),
          baseTime,
        ),
        'Vừa xong',
      );
    });

    test('Kiểm tra mốc biên 45 giây đến 59 giây (Phát hiện lỗi hiển thị "0 phút trước")', () {
      // Ở mốc 45 giây đến 59 giây, diff.inSeconds >= 45 nhưng diff.inMinutes == 0
      final result45s = NotificationModel.formatRelativeTime(
        baseTime.subtract(const Duration(seconds: 45)),
        baseTime,
      );
      final result59s = NotificationModel.formatRelativeTime(
        baseTime.subtract(const Duration(seconds: 59)),
        baseTime,
      );

      // Ghi nhận hành vi thực tế của mã nguồn hiện tại
      // Mong đợi logic người dùng tiếng Việt: Không bao giờ hiển thị "0 phút trước"
      // Hoặc là "Vừa xong" (nếu < 60s), hoặc là "1 phút trước" (nếu làm tròn)
      // print('Kết quả tại 45s: $result45s, tại 59s: $result59s');
      expect(
        result45s,
        isNot('0 phút trước'),
        reason: 'Lỗi biên: 45 giây không được hiển thị là "0 phút trước"',
      );
      expect(
        result59s,
        isNot('0 phút trước'),
        reason: 'Lỗi biên: 59 giây không được hiển thị là "0 phút trước"',
      );
    });

    test('Kiểm tra các mốc phút (1 đến 59 phút)', () {
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(seconds: 60)),
          baseTime,
        ),
        '1 phút trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(minutes: 59)),
          baseTime,
        ),
        '59 phút trước',
      );
    });

    test('Kiểm tra các mốc giờ (1 đến 23 giờ)', () {
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(hours: 1)),
          baseTime,
        ),
        '1 giờ trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(hours: 23)),
          baseTime,
        ),
        '23 giờ trước',
      );
    });

    test('Kiểm tra các mốc ngày (1 đến 6 ngày)', () {
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 1)),
          baseTime,
        ),
        '1 ngày trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 6)),
          baseTime,
        ),
        '6 ngày trước',
      );
    });

    test('Kiểm tra các mốc tuần (7 đến 29 ngày)', () {
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 7)),
          baseTime,
        ),
        '1 tuần trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 14)),
          baseTime,
        ),
        '2 tuần trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 28)),
          baseTime,
        ),
        '4 tuần trước',
      );
      expect(
        NotificationModel.formatRelativeTime(
          baseTime.subtract(const Duration(days: 29)),
          baseTime,
        ),
        '4 tuần trước',
      );
    });

    test('Kiểm tra mốc trên 30 ngày định dạng dd/MM/yyyy', () {
      final oldDate = DateTime(2026, 8, 15, 10, 0, 0);
      expect(
        NotificationModel.formatRelativeTime(oldDate, baseTime),
        '15/08/2026',
      );
    });
  });

  group(
    'Adversarial Stress Test: Realtime Deduplication Burst (100 events)',
    () {
      test('Xử lý dồn dập 100 sự kiện Realtime với 10 ID duy nhất không làm trùng lặp bản ghi', () async {
        when(() => mockRepository.getNotifications('user-test'))
            .thenAnswer((_) async => Right([]));
        when(
          () => mockRepository.subscribeToNotifications(
            userId: any(named: 'userId'),
            onInserted: any(named: 'onInserted'),
            onUpdated: any(named: 'onUpdated'),
            onDeleted: any(named: 'onDeleted'),
          ),
        ).thenReturn(mockRealtimeChannel);

        final bloc = NotificationBloc(repository: mockRepository);
        bloc.add(const LoadNotifications('user-test'));
        await pumpEventQueue();

        final baseTime = DateTime(2026, 10, 18, 10, 0, 0);

        // Bắn 100 sự kiện dồn dập gồm 10 ID (mỗi ID xuất hiện 10 lần)
        for (int i = 0; i < 100; i++) {
          final idIndex = i % 10;
          final notif = NotificationModel(
            id: 'burst-notif-$idIndex',
            userId: 'user-test',
            actorId: 'actor-1',
            boardId: 'board-1',
            title: 'Tiêu đề thông báo $idIndex (lần $i)',
            type: idIndex % 2 == 0 ? 'MENTION' : 'CARD_ASSIGNED',
            message: 'Nội dung dồn dập $i',
            isRead: false,
            createdAt: baseTime.add(Duration(seconds: i)),
          );
          bloc.add(NotificationReceivedRealtime(notif));
        }

        await pumpEventQueue();

        final state = bloc.state;
        expect(state, isA<NotificationLoaded>());
        final loaded = state as NotificationLoaded;

        // Danh sách chỉ được có đúng 10 phần tử duy nhất
        expect(loaded.notifications.length, 10);
        final uniqueIds = loaded.notifications.map((n) => n.id).toSet();
        expect(uniqueIds.length, 10);

        // unreadCount phải đúng bằng 10
        expect(loaded.unreadCount, 10);

        // Kiểm tra thứ tự sắp xếp giảm dần theo thời gian tạo
        for (int i = 0; i < loaded.notifications.length - 1; i++) {
          expect(
            loaded.notifications[i].createdAt.isAfter(
                  loaded.notifications[i + 1].createdAt,
                ) ||
                loaded.notifications[i].createdAt.isAtSameMomentAs(
                  loaded.notifications[i + 1].createdAt,
                ),
            isTrue,
            reason: 'Danh sách phải được sắp xếp theo createdAt giảm dần',
          );
        }

        await bloc.close();
      });
    },
  );

  group('Adversarial Stress Test: Interleaved Realtime & Read/Delete Sync', () {
    test('Đồng bộ unreadCount tuyệt đối chính xác khi xen kẽ sự kiện CRUD và Realtime', () async {
      when(() => mockRepository.getNotifications('user-test'))
          .thenAnswer((_) async => Right([]));
      when(() => mockRepository.markAsRead(any()))
          .thenAnswer((_) async => const Right(null));
      when(() => mockRepository.markAllAsRead(any()))
          .thenAnswer((_) async => const Right(null));
      when(() => mockRepository.deleteNotification(any()))
          .thenAnswer((_) async => const Right(null));
      when(
        () => mockRepository.subscribeToNotifications(
          userId: any(named: 'userId'),
          onInserted: any(named: 'onInserted'),
          onUpdated: any(named: 'onUpdated'),
          onDeleted: any(named: 'onDeleted'),
        ),
      ).thenReturn(mockRealtimeChannel);

      final bloc = NotificationBloc(repository: mockRepository);
      bloc.add(const LoadNotifications('user-test'));
      await pumpEventQueue();

      final baseTime = DateTime(2026, 10, 18, 10, 0, 0);

      // 1. Nhận 20 thông báo mới chưa đọc
      for (int i = 0; i < 20; i++) {
        bloc.add(
          NotificationReceivedRealtime(
            NotificationModel(
              id: 'sync-$i',
              userId: 'user-test',
              actorId: 'actor-1',
              boardId: 'board-1',
              title: 'Notif $i',
              type: i % 2 == 0 ? 'MENTION' : 'CARD_ASSIGNED',
              message: 'Msg $i',
              isRead: false,
              createdAt: baseTime.add(Duration(minutes: i)),
            ),
          ),
        );
      }
      await pumpEventQueue();
      var state = bloc.state as NotificationLoaded;
      expect(state.unreadCount, 20);
      expect(state.notifications.length, 20);

      // 2. Đánh dấu đã đọc 5 thông báo ('sync-0' đến 'sync-4')
      for (int i = 0; i < 5; i++) {
        bloc.add(MarkAsRead('sync-$i'));
      }
      await pumpEventQueue();
      state = bloc.state as NotificationLoaded;
      expect(state.unreadCount, 15);
      expect(state.notifications.where((n) => !n.isRead).length, 15);

      // 3. Xóa 2 thông báo chưa đọc ('sync-5', 'sync-6') và 1 thông báo đã đọc ('sync-0')
      bloc.add(const DeleteNotification('sync-5'));
      bloc.add(const DeleteNotification('sync-6'));
      bloc.add(const DeleteNotification('sync-0'));
      await pumpEventQueue();
      state = bloc.state as NotificationLoaded;
      expect(state.notifications.length, 17);
      expect(state.unreadCount, 13);
      expect(state.notifications.where((n) => !n.isRead).length, 13);

      // 4. Realtime update: đối tác đánh dấu đã đọc 'sync-7' từ thiết bị khác
      final notif7 = state.notifications.firstWhere((n) => n.id == 'sync-7');
      bloc.add(NotificationUpdatedRealtime(notif7.copyWith(isRead: true)));
      await pumpEventQueue();
      state = bloc.state as NotificationLoaded;
      expect(state.unreadCount, 12);
      expect(state.notifications.where((n) => !n.isRead).length, 12);

      // 5. Đổi tab sang mentions và kiểm tra filteredNotifications
      bloc.add(const NotificationFilterChanged('mentions'));
      await pumpEventQueue();
      state = bloc.state as NotificationLoaded;
      expect(state.currentFilter, 'mentions');
      for (final n in state.filteredNotifications) {
        expect(n.isMention, isTrue);
      }
      // unreadCount vẫn là tổng số unread toàn cục
      expect(state.unreadCount, 12);

      // 6. Đánh dấu tất cả đã đọc
      bloc.add(const MarkAllAsRead('user-test'));
      await pumpEventQueue();
      state = bloc.state as NotificationLoaded;
      expect(state.unreadCount, 0);
      expect(state.notifications.every((n) => n.isRead), isTrue);

      await bloc.close();
    });
  });

  group(
    'Adversarial Stress Test: NotificationBloc close() Lifecycle & Anti-Leak',
    () {
      test('Gửi sự kiện Realtime SAU KHI close() không được gây ra ngoại lệ Uncaught StateError', () async {
        void Function(AppNotification)? capturedOnInserted;
        void Function(AppNotification)? capturedOnUpdated;
        void Function(String)? capturedOnDeleted;

        when(() => mockRepository.getNotifications('user-test'))
            .thenAnswer((_) async => Right([]));
        when(
          () => mockRepository.subscribeToNotifications(
            userId: any(named: 'userId'),
            onInserted: any(named: 'onInserted'),
            onUpdated: any(named: 'onUpdated'),
            onDeleted: any(named: 'onDeleted'),
          ),
        ).thenAnswer((invocation) {
          capturedOnInserted = invocation.namedArguments[#onInserted];
          capturedOnUpdated = invocation.namedArguments[#onUpdated];
          capturedOnDeleted = invocation.namedArguments[#onDeleted];
          return mockRealtimeChannel;
        });

        final bloc = NotificationBloc(repository: mockRepository);
        bloc.add(const LoadNotifications('user-test'));
        await pumpEventQueue();

        expect(capturedOnInserted, isNotNull);
        expect(capturedOnUpdated, isNotNull);
        expect(capturedOnDeleted, isNotNull);

        // Đóng BLoC
        await bloc.close();
        expect(bloc.isClosed, isTrue);

        // Kịch bản đối kháng: WebSocket nhận gói tin chậm từ mạng khi BLoC vừa bị dispose
        // Vì WebSocket channel là stream ngầm, callback onInserted có thể bị kích hoạt sau khi widget/bloc đã unmount
        final lateNotif = NotificationModel(
          id: 'late-1',
          userId: 'user-test',
          actorId: 'actor-1',
          boardId: 'board-1',
          title: 'Gói tin đến muộn',
          type: 'SYSTEM',
          message: 'Có gây crash không?',
          createdAt: DateTime.now(),
        );

        // Kích hoạt callback và kiểm tra xem có quăng Bad state: Cannot add new events after calling close
        expect(
          () => capturedOnInserted!(lateNotif),
          returnsNormally,
          reason: 'Callback Realtime onInserted sau close() không được throw StateError',
        );
        expect(
          () => capturedOnUpdated!(lateNotif),
          returnsNormally,
          reason: 'Callback Realtime onUpdated sau close() không được throw StateError',
        );
        expect(
          () => capturedOnDeleted!('late-1'),
          returnsNormally,
          reason: 'Callback Realtime onDeleted sau close() không được throw StateError',
        );
      });

      test('Gọi close() nhiều lần liên tiếp không làm phát sinh lỗi unhandled exception', () async {
        when(() => mockRepository.unsubscribe(any())).thenAnswer((_) async {});
        final bloc = NotificationBloc(repository: mockRepository);
        await bloc.close();
        await expectLater(bloc.close(), completes);
      });
    },
  );

  group('Adversarial Stress Test: Payload Parsing & Malformed Data Defense', () {
    test(
      'Xử lý an toàn khi profiles trả về List thay vì Map (Supabase join 1-N)',
      () {
        final mapWithListProfiles = {
          'id': 'notif-list-profile',
          'user_id': 'u1',
          'actor_id': 'a1',
          'board_id': 'b1',
          'title': 'Test list profile',
          'type': 'SYSTEM',
          'message': 'Msg',
          'is_read': false,
          'created_at': '2026-10-18T10:00:00Z',
          'profiles': [
            {
              'full_name': 'Hacker List',
              'avatar_url': 'http://avatar.com/list.png',
            },
          ],
        };

        // Đánh giá xem fromMap có văng TypeError: List<dynamic> is not a subtype of Map<String, dynamic>?
        expect(
          () => NotificationModel.fromMap(mapWithListProfiles),
          returnsNormally,
          reason: 'fromMap không được crash khi profiles là List<dynamic>',
        );
      },
    );

    test('Xử lý an toàn khi payload chứa Map<dynamic, dynamic>', () {
      final dynamicMap = <dynamic, dynamic>{
        'id': 'notif-dynamic',
        'user_id': 'u1',
        'actor_id': 'a1',
        'board_id': 'b1',
        'title': 'Test dynamic map',
        'type': 'SYSTEM',
        'message': 'Msg',
        'is_read': 'true',
        'created_at': '2026-10-18T10:00:00Z',
        'profiles': <dynamic, dynamic>{
          'full_name': 'Dynamic Name',
          'avatar_url': 'http://avatar.com/dyn.png',
        },
      };

      expect(
        () => NotificationModel.fromMap(Map<String, dynamic>.from(dynamicMap)),
        returnsNormally,
      );
    });

    test('Xử lý an toàn khi created_at bị null hoặc format sai', () {
      final malformedDateMap = {
        'id': 'notif-bad-date',
        'user_id': 'u1',
        'actor_id': 'a1',
        'board_id': 'b1',
        'title': 'Bad date',
        'type': 'SYSTEM',
        'message': 'Msg',
        'created_at': 'invalid-timestamp-string',
      };

      final notif = NotificationModel.fromMap(malformedDateMap);
      expect(notif.createdAt, isA<DateTime>());
      expect(notif.formattedRelativeTime, isNotEmpty);
    });
  });
}
