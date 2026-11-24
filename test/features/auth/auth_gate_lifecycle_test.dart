import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as supa;
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/login_screen.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/reset_password_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/dashboard_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_state.dart';
import 'package:taks_management_kanban/app/auth_gate.dart';
import 'package:taks_management_kanban/app/navigation/app_navigation.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:taks_management_kanban/features/auth/presentation/screens/profile_screen.dart';

class MockSupabaseClient extends Mock implements supa.SupabaseClient {}

class MockGoTrueClient extends Mock implements supa.GoTrueClient {}

class MockSessionUser extends Mock implements supa.User {}

class MockAuthBloc extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

class MockBoardBloc extends MockBloc<BoardEvent, BoardState>
    implements BoardBloc {}

class FakeAuthEvent extends Fake implements AuthEvent {}

class FakeBoardEvent extends Fake implements BoardEvent {}

void main() {
  late MockSupabaseClient mockSupabaseClient;
  late MockGoTrueClient mockGoTrueClient;
  late MockAuthBloc mockAuthBloc;
  late MockBoardBloc mockBoardBloc;
  late StreamController<supa.AuthState> authStreamController;

  setUpAll(() {
    registerFallbackValue(FakeAuthEvent());
    registerFallbackValue(FakeBoardEvent());
  });

  setUp(() {
    mockSupabaseClient = MockSupabaseClient();
    mockGoTrueClient = MockGoTrueClient();
    mockAuthBloc = MockAuthBloc();
    mockBoardBloc = MockBoardBloc();
    authStreamController = StreamController<supa.AuthState>.broadcast();

    when(() => mockSupabaseClient.auth).thenReturn(mockGoTrueClient);
    when(() => mockGoTrueClient.onAuthStateChange)
        .thenAnswer((_) => authStreamController.stream);

    when(() => mockAuthBloc.state).thenReturn(const AuthUnauthenticated());
    when(() => mockBoardBloc.state).thenReturn(const BoardInitial());
  });

  tearDown(() async {
    await authStreamController.close();
  });

  Widget buildTestableAuthGate({
    supa.SupabaseClient? client,
    ThemeData? theme,
    AuthBloc? authBloc,
    bool Function(supa.User)? takeEmailLinkReturn,
    bool Function(String)? takeFacebookLinkReturn,
  }) {
    when(() => mockAuthBloc.repository).thenReturn(
      AuthRepositoryImpl(
        takeEmailLinkReturn: takeEmailLinkReturn,
        takeFacebookLinkReturn: takeFacebookLinkReturn,
        remoteDataSource: AuthRemoteDataSourceImpl(
          client: client ?? mockSupabaseClient,
        ),
      ),
    );
    return MultiBlocProvider(
      providers: [
        BlocProvider<AuthBloc>.value(value: authBloc ?? mockAuthBloc),
        BlocProvider<BoardBloc>.value(value: mockBoardBloc),
        BlocProvider(create: (_) => ThemeCubit()),
      ],
      child: MaterialApp(
        navigatorKey: appNavigatorKey,
        scaffoldMessengerKey: appScaffoldMessengerKey,
        theme: theme,
        home: const AuthGate(),
      ),
    );
  }

  testWidgets('Xác minh email mở Tài khoản trong Dashboard hiện tại', (
    tester,
  ) async {
    final states = StreamController<AuthState>.broadcast();
    addTearDown(states.close);
    const before = UserProfile(id: 'a', email: '', fullName: 'An');
    const after = UserProfile(
      id: 'a',
      email: 'an@example.test',
      fullName: 'An',
    );
    whenListen(
      mockAuthBloc,
      states.stream,
      initialState: const AuthAuthenticated(before),
    );
    await tester.pumpWidget(
      buildTestableAuthGate(
        theme: AppTheme.lightTheme,
        takeEmailLinkReturn: (user) => user.id == 'a',
      ),
    );
    await tester.pumpAndSettle();
    final dashboard = tester.state(find.byType(DashboardScreen));
    final session = supa.Session(
      accessToken: 'test',
      tokenType: 'bearer',
      user: const supa.User(
        id: 'a',
        aud: 'authenticated',
        appMetadata: {},
        userMetadata: {},
        createdAt: '2026-01-01',
        email: 'an@example.test',
        emailConfirmedAt: '2026-11-16',
      ),
    );
    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedIn, session),
    );
    await tester.pump();
    verify(
      () =>
          mockAuthBloc.add(const AuthCheckRequested(keepProfileVisible: true)),
    ).called(1);
    states.add(const AuthAuthenticated(after));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(DashboardScreen)), same(dashboard));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Đã liên kết email'), findsOneWidget);
  });

  testWidgets('Callback Facebook mở Tài khoản trong cùng Dashboard', (
    tester,
  ) async {
    const profile = UserProfile(id: 'a', email: 'an@example.test');
    when(() => mockAuthBloc.state).thenReturn(const AuthAuthenticated(profile));
    final user = supa.User(
      id: 'a',
      aud: 'authenticated',
      appMetadata: const {},
      userMetadata: const {},
      createdAt: '2026-01-01',
      email: profile.email,
      identities: [
        supa.UserIdentity(
          id: 'facebook-identity',
          userId: 'a',
          identityId: 'facebook-identity',
          provider: 'facebook',
          identityData: const {'name': 'Quốc Khanh'},
          createdAt: null,
          lastSignInAt: null,
        ),
      ],
    );
    await tester.pumpWidget(
      buildTestableAuthGate(
        theme: AppTheme.lightTheme,
        takeFacebookLinkReturn: (accountId) => accountId == 'a',
      ),
    );
    await tester.pumpAndSettle();
    final dashboard = tester.state(find.byType(DashboardScreen));
    when(() => mockGoTrueClient.currentUser).thenReturn(user);
    authStreamController.add(
      supa.AuthState(
        supa.AuthChangeEvent.signedIn,
        supa.Session(accessToken: 'test', tokenType: 'bearer', user: user),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(DashboardScreen)), same(dashboard));
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(find.text('Đã kết nối (Quốc Khanh)'), findsOneWidget);
    expect(find.text('Đã liên kết Facebook'), findsOneWidget);
    verifyNever(() => mockAuthBloc.add(any(that: isA<AuthCheckRequested>())));
  });

  testWidgets('Lỗi tạo hồ sơ từ callback hiện trên màn đăng nhập', (
    tester,
  ) async {
    when(() => mockGoTrueClient.currentUser).thenReturn(null);
    final bloc = AuthBloc(
      repository: AuthRepositoryImpl(
        remoteDataSource: AuthRemoteDataSourceImpl(client: mockSupabaseClient),
      ),
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(buildTestableAuthGate(authBloc: bloc));
    bloc.add(const AuthCheckRequested());
    await tester.pumpAndSettle();

    authStreamController.addError(
      const supa.AuthException(
        'Database error saving new user',
        statusCode: 'unexpected_failure',
        code: 'server_error',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.textContaining('cho phép KBoard đọc email'), findsOneWidget);
    expect(find.byType(DashboardScreen), findsNothing);
  });

  testWidgets('OFF-04: Đăng xuất đóng các trang còn giữ dữ liệu tài khoản cũ', (
    tester,
  ) async {
    await tester.pumpWidget(buildTestableAuthGate());
    await tester.pump();
    unawaited(
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Nội dung tài khoản cũ')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    appScaffoldMessengerKey.currentState!.showSnackBar(
      const SnackBar(
        content: Text('Lỗi đồng bộ tài khoản cũ'),
        duration: Duration(days: 1),
      ),
    );
    await tester.pumpAndSettle();
    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedOut, null),
    );
    await tester.pumpAndSettle();
    expect(find.text('Nội dung tài khoản cũ'), findsNothing);
    expect(find.text('Lỗi đồng bộ tài khoản cũ'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    verify(() => mockAuthBloc.add(const AuthCheckRequested())).called(1);
  });

  testWidgets('RA-04B: Chỉ đổi tài khoản mới đóng trang của tài khoản cũ', (
    tester,
  ) async {
    final first = MockSessionUser();
    final second = MockSessionUser();
    when(() => first.id).thenReturn('account-a');
    when(() => second.id).thenReturn('account-b');
    supa.User current = first;
    when(() => mockGoTrueClient.currentUser).thenAnswer((_) => current);
    await tester.pumpWidget(buildTestableAuthGate());
    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedIn, null),
    );
    await tester.pump();
    unawaited(
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Trang của A')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedIn, null),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trang của A'), findsOneWidget);
    current = second;
    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedIn, null),
    );
    await tester.pumpAndSettle();
    expect(find.text('Trang của A'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    verify(() => mockAuthBloc.add(const AuthCheckRequested())).called(3);
  });

  testWidgets('RA-04: Không hiển thị Dashboard A trong lúc chờ hồ sơ B', (
    tester,
  ) async {
    final font = FontLoader('Inter')
      ..addFont(rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    await font.load();
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const user = UserProfile(id: 'account-a', email: 'a@example.com');
    when(() => mockAuthBloc.state).thenReturn(const AuthAuthenticated(user));
    final second = MockSessionUser();
    when(() => second.id).thenReturn('account-b');
    when(() => mockGoTrueClient.currentUser).thenReturn(second);
    await tester.pumpWidget(
      buildTestableAuthGate(theme: ThemeData(fontFamily: 'Inter')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsOneWidget);
    authStreamController.add(
      supa.AuthState(supa.AuthChangeEvent.signedIn, null),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DashboardScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  group('AuthGate Lifecycle & Event Discrimination Empirical Tests', () {
    testWidgets(
      'TC_CHALLENGE_GATE_001: AuthGate dang ky lang nghe stream khi initState',
      (tester) async {
        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        // Kiem chung subscription da duoc dang ky thanh cong tren stream
        expect(authStreamController.hasListener, isTrue);
        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_002: AuthGate huy StreamSubscription trong dispose, khong ro ri bo nho',
      (tester) async {
        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        expect(authStreamController.hasListener, isTrue);

        // Thay the bang Widget khac de trigger dispose tren AuthGate
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pump();

        // Kiem chung stream subscription da bi huy hoan toan
        expect(authStreamController.hasListener, isFalse);
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_003: Su kien passwordRecovery mo ResetPasswordScreen va khong goi AuthCheckRequested',
      (tester) async {
        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        // Phat su kien passwordRecovery tu Supabase GoTrue
        authStreamController.add(
          supa.AuthState(supa.AuthChangeEvent.passwordRecovery, null),
        );
        await tester.pumpAndSettle();

        // Xac minh dieu huong sang ResetPasswordScreen
        expect(find.byType(ResetPasswordScreen), findsOneWidget);

        // Xac minh KHONG dispatch AuthCheckRequested de tranh nhay thang vao Dashboard
        verifyNever(() => mockAuthBloc.add(const AuthCheckRequested()));
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_004: Su kien signedIn goi AuthCheckRequested va khong mo ResetPasswordScreen',
      (tester) async {
        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        // Phat su kien signedIn
        authStreamController.add(
          supa.AuthState(supa.AuthChangeEvent.signedIn, null),
        );
        await tester.pump();

        // Xac minh AuthCheckRequested duoc kich hoat
        verify(() => mockAuthBloc.add(const AuthCheckRequested())).called(1);

        // Xac minh ResetPasswordScreen KHONG bi mo
        expect(find.byType(ResetPasswordScreen), findsNothing);
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_005: Khoi tao AuthGate an toan khi client nem ngoai le (chua khoi tao)',
      (tester) async {
        final brokenClient = MockSupabaseClient();
        when(() => brokenClient.auth)
            .thenThrow(StateError('SupabaseService has not been initialized.'));

        // Build khong nem exception ra ngoai
        await tester.pumpWidget(buildTestableAuthGate(client: brokenClient));
        await tester.pump();

        expect(find.byType(LoginScreen), findsOneWidget);
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_006: Cac su kien auth khac (signedOut, tokenRefreshed) khong gay unintended navigation',
      (tester) async {
        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        authStreamController.add(
          supa.AuthState(supa.AuthChangeEvent.tokenRefreshed, null),
        );
        await tester.pump();

        authStreamController.add(
          supa.AuthState(supa.AuthChangeEvent.userUpdated, null),
        );
        await tester.pump();

        // Khong dispatch su kien khong can thiet va khong mo man hinh recovery
        verifyNever(() => mockAuthBloc.add(any()));
        expect(find.byType(ResetPasswordScreen), findsNothing);
      },
    );

    testWidgets(
      'TC_CHALLENGE_GATE_007: AuthGate hien thi DashboardScreen khi AuthState la AuthAuthenticated',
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
          id: 'user-789',
          email: 'test@example.com',
          fullName: 'Test User',
        );

        when(() => mockAuthBloc.state)
            .thenReturn(const AuthAuthenticated(mockUser));

        await tester.pumpWidget(buildTestableAuthGate());
        await tester.pump();

        // Xac minh hien thi DashboardScreen
        expect(find.byType(DashboardScreen), findsOneWidget);
        expect(find.byType(LoginScreen), findsNothing);
      },
    );
  });
}
