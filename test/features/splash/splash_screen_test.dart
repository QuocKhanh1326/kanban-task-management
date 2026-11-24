import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/dashboard_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/features/splash/presentation/screens/splash_screen.dart';
import 'package:taks_management_kanban/app/navigation/app_navigation.dart';
import 'package:taks_management_kanban/app/app_splash_screen.dart';
import 'package:taks_management_kanban/core/widgets/kanban_logo.dart';

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockBoardBloc extends MockBloc<BoardEvent, BoardState>
    implements BoardBloc {}

class FakeAuthEvent extends Fake implements AuthEvent {}

class FakeBoardEvent extends Fake implements BoardEvent {}

void main() {
  late MockAuthBloc mockAuthBloc;
  late MockBoardBloc mockBoardBloc;

  setUpAll(() {
    registerFallbackValue(FakeAuthEvent());
    registerFallbackValue(FakeBoardEvent());
  });

  setUp(() {
    mockAuthBloc = MockAuthBloc();
    final repository = MockAuthRepository();
    when(() => repository.sessionChanges)
        .thenAnswer((_) => const Stream.empty());
    when(() => mockAuthBloc.repository).thenReturn(repository);
    mockBoardBloc = MockBoardBloc();
    when(() => mockBoardBloc.state).thenReturn(const BoardInitial());
  });

  Widget buildTestableSplashScreen({
    Duration totalDuration = const Duration(milliseconds: 300),
  }) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: mockAuthBloc),
        BlocProvider<BoardBloc>.value(value: mockBoardBloc),
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        home: AppSplashScreen(totalDuration: totalDuration),
      ),
    );
  }

  testWidgets(
    'RA-02B: Splash độc lập đợi callback và chỉ mở màn hình đích sau khi sẵn sàng',
    (tester) async {
      final ready = Completer<void>();
      var calls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            totalDuration: const Duration(milliseconds: 120),
            waitUntilReady: () {
              calls++;
              return ready.future;
            },
            destinationBuilder: (_) =>
                const Scaffold(body: Text('Màn hình đích')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      expect(calls, 1);
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.text('Màn hình đích'), findsNothing);
      ready.complete();
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsNothing);
      expect(find.text('Màn hình đích'), findsOneWidget);
      expect(calls, 1);
    },
  );

  testWidgets(
    'RA-02B: Callback chuẩn bị lỗi vẫn chuyển tới màn hình xử lý đích',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            totalDuration: const Duration(milliseconds: 120),
            waitUntilReady: () async =>
                throw StateError('Không chuẩn bị được phiên.'),
            destinationBuilder: (_) =>
                const Scaffold(body: Text('Màn hình xử lý phiên')),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Màn hình xử lý phiên'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('Màn hình xử lý phiên'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RA-02B: Đóng splash khi đang đợi không điều hướng sau callback muộn',
    (tester) async {
      final ready = Completer<void>();
      var destinations = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: SplashScreen(
            totalDuration: const Duration(milliseconds: 120),
            waitUntilReady: () => ready.future,
            destinationBuilder: (_) {
              destinations++;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pumpWidget(
        const MaterialApp(home: Text('Đã rời màn hình khởi động')),
      );
      ready.completeError(StateError('Kết quả chuẩn bị đến muộn.'));
      await tester.pumpAndSettle();
      expect(destinations, 0);
      expect(find.text('Đã rời màn hình khởi động'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'RA-02B: App giữ giới hạn chờ Auth bốn giây rồi để AuthGate xử lý',
    (tester) async {
      final events = StreamController<AuthState>.broadcast();
      addTearDown(events.close);
      when(() => mockAuthBloc.state).thenReturn(const AuthInitial());
      when(() => mockAuthBloc.stream).thenAnswer((_) => events.stream);
      await tester.pumpWidget(
        buildTestableSplashScreen(
          totalDuration: const Duration(milliseconds: 120),
        ),
      );
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump(const Duration(milliseconds: 3500));
      expect(find.byType(SplashScreen), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      events.add(const AuthUnauthenticated());
      await tester.pump();
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  group('SplashScreen Widget & Flow Tests', () {
    testWidgets('Hoạt ảnh vẽ logo bắt đầu từ đầu', (tester) async {
      when(() => mockAuthBloc.state).thenReturn(const AuthUnauthenticated());
      await tester.pumpWidget(buildTestableSplashScreen());

      final logoPainter = tester
          .widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((widget) => widget.painter)
          .whereType<KanbanLogoPainter>()
          .single;
      expect(logoPainter.progress, 0);

      await tester.pumpAndSettle();
    });

    testWidgets(
      'TC_SPLASH_001: Hiển thị đầy đủ logo phát sáng, tên app và slogan',
      (tester) async {
        when(() => mockAuthBloc.state).thenReturn(const AuthInitial());

        await tester.pumpWidget(
          buildTestableSplashScreen(
            totalDuration: const Duration(milliseconds: 300),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.text('KBoard'), findsOneWidget);
        expect(find.text('Quản lý công việc'), findsOneWidget);
        expect(find.text('Phiên bản 1.0.0'), findsOneWidget);
        expect(find.byType(CustomPaint), findsWidgets);

        await tester.pump(const Duration(milliseconds: 300));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'TC_SPLASH_002: Chuyển cảnh mượt mà sang LoginScreen khi người dùng chưa đăng nhập',
      (tester) async {
        when(() => mockAuthBloc.state).thenReturn(const AuthUnauthenticated());

        await tester.pumpWidget(
          buildTestableSplashScreen(
            totalDuration: const Duration(milliseconds: 200),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        // Ban đầu vẫn đang ở SplashScreen
        expect(find.byType(SplashScreen), findsOneWidget);

        // Chờ hoàn tất thời gian tối thiểu + hiệu ứng chuyển cảnh
        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        // Đã điều hướng vào LoginScreen
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'TC_SPLASH_003: Chuyển cảnh mượt mà sang DashboardScreen khi người dùng đã đăng nhập',
      (tester) async {
        final originalOnError = FlutterError.onError;
        FlutterError.onError = (details) {
          if (details.exceptionAsString().contains('A RenderFlex overflowed')) {
            return;
          }
          originalOnError?.call(details);
        };
        addTearDown(() {
          FlutterError.onError = originalOnError;
        });

        const mockUser = UserProfile(
          id: 'user-123',
          email: 'user@example.com',
          fullName: 'Test User',
        );
        when(() => mockAuthBloc.state)
            .thenReturn(const AuthAuthenticated(mockUser));

        await tester.pumpWidget(
          buildTestableSplashScreen(
            totalDuration: const Duration(milliseconds: 200),
          ),
        );
        await tester.pump(const Duration(milliseconds: 50));

        expect(find.byType(SplashScreen), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 200));
        await tester.pumpAndSettle();

        // Đã điều hướng vào DashboardScreen
        expect(find.byType(DashboardScreen), findsOneWidget);
      },
    );
  });
}
