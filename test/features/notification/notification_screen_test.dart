import 'package:taks_management_kanban/app/notification_navigator.dart';
import 'package:taks_management_kanban/features/board/data/repositories/label_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/datasources/label_remote_data_source.dart';
import 'package:taks_management_kanban/app/card_detail_route.dart';
import 'package:taks_management_kanban/features/board/presentation/card_detail_builder.dart';

import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/card_detail_screen.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_event.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_state.dart';
import 'package:taks_management_kanban/features/notification/data/models/notification_model.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/notification/presentation/screens/notification_screen.dart';

class MockNotificationBloc
    extends MockBloc<NotificationEvent, NotificationState>
    implements NotificationBloc {}

class FakeNotificationEvent extends Fake implements NotificationEvent {}

class FakeNotificationState extends Fake implements NotificationState {}

class _BoardRepository extends Mock implements BoardRepository {}

class _CardRepository extends Mock implements CardRepository {}

class _CardFallback extends Fake implements KanbanCard {}

class _PkceStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async =>
      values[key] = value;
  @override
  Future<void> removeItem({required String key}) async => values.remove(key);
}

void main() {
  setUpAll(() {
    registerFallbackValue(_CardFallback());
    registerFallbackValue(FakeNotificationEvent());
    registerFallbackValue(FakeNotificationState());
  });

  late MockNotificationBloc mockNotificationBloc;

  final testCreatedAt = DateTime.now().subtract(const Duration(minutes: 5));

  final testNotifUnread = NotificationModel(
    id: 'notif-1',
    userId: 'user-1',
    actorId: 'actor-1',
    actorName: 'Nguyễn Văn A',
    boardId: 'board-1',
    cardId: 'card-1',
    title: 'Giao việc thiết kế giao diện',
    type: 'ASSIGNMENT',
    message: 'Bạn được phân công làm nhiệm vụ mới',
    isRead: false,
    createdAt: testCreatedAt,
  );

  final testNotifRead = NotificationModel(
    id: 'notif-2',
    userId: 'user-1',
    actorId: 'actor-2',
    actorName: 'Trần Thị B',
    boardId: 'board-1',
    title: 'Nhắc tên trong thảo luận',
    type: 'MENTION',
    message: 'Trần Thị B đã nhắc đến bạn: @user',
    isRead: true,
    createdAt: testCreatedAt.subtract(const Duration(hours: 1)),
  );

  setUp(() {
    mockNotificationBloc = MockNotificationBloc();
  });

  Widget buildTestScreen({Widget Function(Board board)? boardDetailBuilder}) {
    return MaterialApp(
      home: BlocProvider<NotificationBloc>.value(
        value: mockNotificationBloc,
        child: NotificationScreen(
          opener: (context, item, {bool isReply = false}) async {
            if (boardDetailBuilder == null) return;
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => boardDetailBuilder(
                  Board(
                    id: item.boardId,
                    title: item.title,
                    ownerId: item.actorId,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  void setScreenDimensions(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3.0;
  }

  for (final cached in [true, false]) {
    testWidgets(
      'OFF-05-R01: Thẻ từ thông báo dùng Repository, có cache: $cached',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        const original = KanbanCard(
          id: 'offline-card',
          boardId: 'offline-board',
          columnId: 'offline-column',
          title: 'Thẻ ngoại tuyến',
          position: 1,
        );
        var current = original;
        var deleted = false;
        final boards = _BoardRepository();
        final cards = _CardRepository();
        when(() => boards.getBoardById('offline-board')).thenAnswer(
          (_) async => const Board(
            id: 'offline-board',
            title: 'Bảng ngoại tuyến',
            ownerId: 'owner',
          ),
        );
        when(() => boards.fetchColumns('offline-board')).thenAnswer(
          (_) async => [
            const BoardColumn(
              id: 'offline-column',
              boardId: 'offline-board',
              title: 'Cần làm',
              position: 1,
            ),
          ],
        );
        when(() => boards.fetchBoardMembers('offline-board'))
            .thenAnswer((_) async => []);
        when(() => cards.fetchCards('offline-board'))
            .thenAnswer((_) async => cached ? [current] : []);
        when(() => cards.watchCards('offline-board'))
            .thenAnswer((_) => Stream.value(deleted ? [] : [current]));
        when(() => cards.updateCard(any(), base: any(named: 'base')))
            .thenAnswer((call) async {
              current = call.positionalArguments.single as KanbanCard;
            });
        when(() => cards.deleteCard('offline-card')).thenAnswer((_) async {
          deleted = true;
        });
        var businessReads = 0;
        var disposed = false;
        await tester.runAsync(
          () => Supabase.initialize(
            url: 'https://example.supabase.co',
            publishableKey: 'public-key',
            accessToken: () async => 'fake-token',
            debug: false,
            authOptions: FlutterAuthClientOptions(
              autoRefreshToken: false,
              persistSession: false,
              detectSessionInUri: false,
              pkceAsyncStorage: _PkceStorage(),
            ),
            httpClient: MockClient((request) async {
              if ([
                'boards',
                'cards',
                'columns',
                'board_members',
              ].contains(request.url.pathSegments.last)) {
                businessReads++;
              }
              return http.Response(
                '[]',
                200,
                request: request,
                headers: {'content-type': 'application/json'},
              );
            }),
          ),
        );
        final boardBloc = BoardBloc(repository: boards);
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          await boardBloc.close();
          if (!disposed) {
            await tester.runAsync(() => Supabase.instance.dispose());
          }
        });
        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [
              NotificationModel(
                id: 'offline-notification',
                userId: 'user',
                actorId: 'owner',
                actorName: 'Thành viên',
                boardId: 'offline-board',
                cardId: 'offline-card',
                title: 'Công việc ngoại tuyến',
                message: 'Bạn được giao công việc.',
                type: 'ASSIGNED',
                isRead: true,
                createdAt: testCreatedAt,
              ),
            ],
            unreadCount: 0,
            currentFilter: 'all',
          ),
        );
        await tester.pumpWidget(
          RepositoryProvider<CardDetailBuilder>.value(
            value: createCardDetailBuilder(() => Supabase.instance.client),
            child: MultiBlocProvider(
              providers: [
                BlocProvider<BoardBloc>.value(value: boardBloc),
                BlocProvider<NotificationBloc>.value(
                  value: mockNotificationBloc,
                ),
              ],
              child: MaterialApp(
                home: NotificationScreen(
                  opener: NotificationNavigator(
                    boards: boards,
                    cardRepository: () => cards,
                    labelRepository: () => LabelRepositoryImpl(
                      remoteDataSource: LabelRemoteDataSourceImpl(
                        client: Supabase.instance.client,
                      ),
                    ),
                    currentAccountId: () => 'user',
                  ).open,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Công việc ngoại tuyến'));
        await tester.pumpAndSettle();
        expect(businessReads, 0);
        if (cached) {
          expect(find.byType(CardDetailScreen), findsOneWidget);
          final completion = find
              .byWidgetPredicate(
                (w) => w is InkWell && w.customBorder is CircleBorder,
              )
              .first;
          await tester.tap(completion);
          await tester.pump();
          final update = verify(
            () => cards.updateCard(captureAny(), base: original),
          );
          update.called(1);
          expect((update.captured.single as KanbanCard).isCompleted, isTrue);
          await tester.tap(find.byTooltip('Xóa thẻ'));
          await tester.pumpAndSettle();
          await tester.tap(find.widgetWithText(ElevatedButton, 'Xóa thẻ'));
          await tester.pumpAndSettle();
          verify(() => cards.deleteCard('offline-card')).called(1);
          expect(find.byType(CardDetailScreen), findsNothing);
        } else {
          expect(find.byType(CardDetailScreen), findsNothing);
          expect(find.byType(SnackBar), findsOneWidget);
          verifyNever(() => cards.updateCard(any(), base: any(named: 'base')));
        }
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 2));
        await tester.runAsync(() => Supabase.instance.dispose());
        disposed = true;
      },
    );
  }

  group('NotificationScreen Widget Tests', () {
    testWidgets(
      'TC_NOTIF_UI_001: Hiển thị đầy đủ Header và 3 tab Segmented Control',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        expect(find.text('Hoạt động & Thông báo'), findsOneWidget);
        expect(find.text('Đã đọc hết'), findsOneWidget);

        expect(find.text('Tất cả'), findsOneWidget);
        expect(find.text('Nhắc tên'), findsOneWidget);
        expect(find.text('Được giao việc'), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_002: Bấm chuyển đổi các tab gửi sự kiện NotificationFilterChanged',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread, testNotifRead],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Nhắc tên'));
        await tester.pump();
        verify(
          () => mockNotificationBloc.add(
            any(
              that: isA<NotificationFilterChanged>().having(
                (e) => e.filter,
                'filter',
                'mentions',
              ),
            ),
          ),
        ).called(1);

        await tester.tap(find.text('Được giao việc'));
        await tester.pump();
        verify(
          () => mockNotificationBloc.add(
            any(
              that: isA<NotificationFilterChanged>().having(
                (e) => e.filter,
                'filter',
                'assigned',
              ),
            ),
          ),
        ).called(1);

        await tester.tap(find.text('Tất cả'));
        await tester.pump();
        verify(
          () => mockNotificationBloc.add(
            any(
              that: isA<NotificationFilterChanged>().having(
                (e) => e.filter,
                'filter',
                'all',
              ),
            ),
          ),
        ).called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_003: Hiển thị đúng thông tin thẻ chưa đọc và thẻ đã đọc',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread, testNotifRead],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        expect(find.text('Giao việc thiết kế giao diện'), findsOneWidget);
        expect(
          find.text('Bạn được phân công làm nhiệm vụ mới'),
          findsOneWidget,
        );

        expect(find.text('Nhắc tên trong thảo luận'), findsOneWidget);
        expect(find.text('Trần Thị B đã nhắc đến bạn: @user'), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_004: Bấm nút Đánh dấu tất cả đã đọc phát sự kiện MarkAllAsRead',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Đã đọc hết'));
        await tester.pump();

        verify(() => mockNotificationBloc.add(any(that: isA<MarkAllAsRead>())))
            .called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_005: Nhấn giữ vào thẻ mở Bottom Sheet và chọn Đánh dấu đã đọc phát sự kiện MarkAsRead',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        // Nhấn giữ vào thẻ thông báo để mở Bottom Sheet thao tác nhanh
        await tester.longPress(find.text('Giao việc thiết kế giao diện'));
        await tester.pumpAndSettle();

        // Bấm chọn Đánh dấu đã đọc trong Bottom Sheet
        await tester.tap(find.text('Đánh dấu đã đọc'));
        await tester.pumpAndSettle();

        verify(
          () => mockNotificationBloc.add(
            any(that: isA<MarkAsRead>().having((e) => e.id, 'id', 'notif-1')),
          ),
        ).called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_006: Nhấn giữ vào thẻ mở Bottom Sheet và chọn Xóa thông báo phát sự kiện DeleteNotification',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        // Nhấn giữ vào thẻ thông báo để mở Bottom Sheet thao tác nhanh
        await tester.longPress(find.text('Giao việc thiết kế giao diện'));
        await tester.pumpAndSettle();

        // Bấm chọn Xóa thông báo trong Bottom Sheet
        await tester.tap(find.text('Xóa thông báo'));
        await tester.pumpAndSettle();

        verify(
          () => mockNotificationBloc.add(
            any(
              that: isA<DeleteNotification>().having(
                (e) => e.id,
                'id',
                'notif-1',
              ),
            ),
          ),
        ).called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_007: Hiển thị Trạng thái rỗng khi không có thông báo nào',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: const [],
            unreadCount: 0,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        expect(
          find.text('Không có thông báo nào trong mục này'),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.notifications_none_rounded), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_008: Hiển thị CircularProgressIndicator khi ở trạng thái NotificationLoading',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state)
            .thenReturn(const NotificationLoading());

        await tester.pumpWidget(buildTestScreen());
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_009: Hiển thị thông báo lỗi và nút Thử lại khi ở trạng thái NotificationError',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state)
            .thenReturn(const NotificationError('Lỗi kết nối máy chủ'));

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        expect(find.text('Lỗi kết nối máy chủ'), findsOneWidget);
        expect(find.text('Thử lại'), findsOneWidget);

        await tester.tap(find.text('Thử lại'));
        await tester.pump();

        verify(
          () => mockNotificationBloc.add(any(that: isA<LoadNotifications>())),
        ).called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_010: Chạm vào thẻ chưa đọc kích hoạt MarkAsRead và điều hướng mở chi tiết bảng khi có cardId/boardId',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        Board? navigatedBoard;
        await tester.pumpWidget(
          buildTestScreen(
            boardDetailBuilder: (board) {
              navigatedBoard = board;
              return Scaffold(
                appBar: AppBar(title: Text('Chi tiết bảng: ${board.title}')),
                body: Center(child: Text('Board ID: ${board.id}')),
              );
            },
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Giao việc thiết kế giao diện'));
        await tester.pumpAndSettle();

        verify(
          () => mockNotificationBloc.add(
            any(that: isA<MarkAsRead>().having((e) => e.id, 'id', 'notif-1')),
          ),
        ).called(1);
        expect(navigatedBoard, isNotNull);
        expect(navigatedBoard!.id, 'board-1');
        expect(
          find.text('Chi tiết bảng: Giao việc thiết kế giao diện'),
          findsOneWidget,
        );
        expect(find.text('Board ID: board-1'), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_011: Kéo RefreshIndicator gửi sự kiện LoadNotifications',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [testNotifUnread],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        await tester.drag(find.byType(ListView), const Offset(0, 300));
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));

        verify(
          () => mockNotificationBloc.add(any(that: isA<LoadNotifications>())),
        ).called(1);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_012: Thẻ thông báo nhắc tên đưa câu dẫn lên tiêu đề, hiển thị khung xám với @name màu xanh và avatar nền xám Slate',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mentionNotification = NotificationModel(
          id: 'notif-mention-1',
          userId: 'user-1',
          actorId: 'actor-99',
          actorName: 'Nguyen Quoc Khanh',
          boardId: 'board-1',
          cardId: 'card-1',
          title: 'Bạn được nhắc tên trong bình luận',
          type: 'MENTIONED',
          message: 'Nguyen Quoc Khanh đã nhắc tên bạn trong thẻ "Thiết kế màn hình chi tiết": "@11quckhanh làm xong chưa"',
          isRead: false,
          createdAt: testCreatedAt,
        );

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [mentionNotification],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        // Kiểm tra câu dẫn được đưa lên làm tiêu đề thông báo
        expect(
          find.text(
            'Nguyen Quoc Khanh đã nhắc tên bạn trong thẻ "Thiết kế màn hình chi tiết"',
          ),
          findsOneWidget,
        );

        // Kiểm tra avatar viết tắt chữ N và K
        expect(find.text('NK'), findsOneWidget);

        // Kiểm tra nội dung trích dẫn trong khung xám hiển thị @11quckhanh
        expect(find.textContaining('@11quckhanh'), findsOneWidget);

        // Kiểm tra có nút Trả lời nhanh trên thẻ thông báo
        expect(find.text('Trả lời'), findsOneWidget);
      },
    );

    testWidgets(
      'TC_NOTIF_UI_013: Bấm nút Trả lời trên thẻ thông báo gửi sự kiện MarkAsRead',
      (tester) async {
        setScreenDimensions(tester);
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final mentionNotification = NotificationModel(
          id: 'notif-reply-test',
          userId: 'user-1',
          actorId: 'actor-99',
          actorName: 'Nguyen Quoc Khanh',
          boardId: 'board-1',
          cardId: 'card-1',
          title: 'Bạn được nhắc tên trong bình luận',
          type: 'MENTIONED',
          message: 'Nguyen Quoc Khanh đã nhắc tên bạn trong thẻ "Thiết kế màn hình chi tiết": "@11quckhanh làm xong chưa"',
          isRead: false,
          createdAt: testCreatedAt,
        );

        when(() => mockNotificationBloc.state).thenReturn(
          NotificationLoaded(
            notifications: [mentionNotification],
            unreadCount: 1,
            currentFilter: 'all',
          ),
        );

        await tester.pumpWidget(buildTestScreen());
        await tester.pumpAndSettle();

        // Bấm nút Trả lời trên thẻ thông báo
        await tester.tap(find.text('Trả lời'));
        await tester.pump();

        // Xác nhận sự kiện MarkAsRead được gửi
        verify(
          () => mockNotificationBloc.add(
            any(
              that: isA<MarkAsRead>().having(
                (e) => e.id,
                'id',
                'notif-reply-test',
              ),
            ),
          ),
        ).called(1);
      },
    );
  });
}
