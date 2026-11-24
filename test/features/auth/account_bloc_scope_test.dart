import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/core/services/account_image_cache.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/app/kanban_app.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:taks_management_kanban/core/theme/theme_cubit.dart';
import 'package:taks_management_kanban/features/attachment/presentation/attachment_media_cache.dart';
import 'package:taks_management_kanban/app/navigation/app_navigation.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/domain/repositories/auth_repository.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/board_event.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_bloc.dart';
import 'package:taks_management_kanban/features/notification/presentation/bloc/notification_event.dart';
import 'package:taks_management_kanban/features/notification/domain/repositories/notification_repository.dart';

class _AuthRepository extends Mock implements AuthRepository {}

class _BoardRepository extends Mock implements BoardRepository {}

class _Channel extends Mock implements NotificationSubscription {}

class _NotificationRepository extends Mock implements NotificationRepository {}

class _Preferences extends Mock implements SharedPreferencesAsync {}

void main() {
  setUpAll(() => registerFallbackValue(_Channel()));
  testWidgets(
    'RA-04: Đổi tài khoản đóng BLoC cũ; cùng tài khoản giữ tài nguyên',
    (tester) async {
      final auth = _AuthRepository();
      String? account = 'account-a';
      when(() => auth.currentAccountId).thenAnswer((_) => account);
      when(() => auth.checkCurrentSession()).thenAnswer(
        (_) async => account == null
            ? null
            : UserProfile(id: account, email: '$account@example.com'),
      );
      when(() => auth.sessionChanges).thenAnswer((_) => const Stream.empty());
      final notifications = _NotificationRepository();
      final channels = <NotificationSubscription>[];
      when(() => notifications.getNotifications(any()))
          .thenAnswer((_) async => const Right([]));
      when(
        () => notifications.subscribeToNotifications(
          userId: any(named: 'userId'),
          onInserted: any(named: 'onInserted'),
          onUpdated: any(named: 'onUpdated'),
          onDeleted: any(named: 'onDeleted'),
        ),
      ).thenAnswer((_) {
        final channel = _Channel();
        channels.add(channel);
        return channel;
      });
      when(() => notifications.unsubscribe(any())).thenAnswer((_) async {});
      late BuildContext homeContext;
      final preferences = _Preferences();
      when(() => preferences.setString(any(), any())).thenAnswer((_) async {});
      when(() => preferences.getString(ThemeCubit.preferenceKey))
          .thenAnswer((_) async => 'dark');
      final themes = await ThemeCubit.restore(preferences: preferences);
      final home = Builder(
        builder: (context) {
          homeContext = context;
          context.read<BoardBloc>();
          context.read<NotificationBloc>();
          return const Scaffold(body: Text('Nội dung thử'));
        },
      );
      await tester.pumpWidget(
        KanbanApp(
          themeCubit: themes,
          authRepository: auth,
          boardRepository: _BoardRepository(),
          notificationRepository: notifications,
          home: home,
        ),
      );
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );
      await tester.pumpAndSettle();
      final bloc = homeContext.read<AuthBloc>();
      final boardA = homeContext.read<BoardBloc>();
      final notificationA = homeContext.read<NotificationBloc>();
      final mediaA = homeContext.read<AttachmentMediaCache>();
      final imagesA = homeContext.read<AccountImageCache>();
      mediaA.rememberUrl('private-path', 'signed-a');
      var darkRouteBuilds = 0;
      final draft = TextEditingController(text: 'Bản nháp giữ nguyên');
      addTearDown(draft.dispose);
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) {
            if (Theme.of(context).brightness == Brightness.dark) {
              darkRouteBuilds++;
            }
            return Scaffold(body: TextField(controller: draft));
          },
        ),
      );
      await tester.pumpAndSettle();
      final route = appNavigatorKey.currentState;
      await themes.selectMode(ThemeMode.dark);
      await tester.pumpAndSettle();
      expect(darkRouteBuilds, greaterThan(0));
      await themes.selectMode(ThemeMode.light);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.light,
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.light,
      );
      await themes.selectMode(ThemeMode.system);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.dark,
      );
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.light;
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(TextField))).brightness,
        Brightness.light,
      );
      expect(appNavigatorKey.currentState, same(route));
      expect(draft.text, 'Bản nháp giữ nguyên');
      expect(homeContext.read<AuthBloc>(), same(bloc));
      expect(homeContext.read<BoardBloc>(), same(boardA));
      expect(homeContext.read<NotificationBloc>(), same(notificationA));
      expect(homeContext.read<AttachmentMediaCache>(), same(mediaA));
      expect(homeContext.read<AccountImageCache>(), same(imagesA));
      expect(mediaA.displayUrl('private-path'), 'signed-a');
      verify(() => auth.checkCurrentSession()).called(1);
      verify(() => notifications.getNotifications(any())).called(1);
      appNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();
      bloc.add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      expect(homeContext.read<BoardBloc>(), same(boardA));
      expect(homeContext.read<NotificationBloc>(), same(notificationA));
      expect(homeContext.read<AttachmentMediaCache>(), same(mediaA));
      expect(homeContext.read<AccountImageCache>(), same(imagesA));

      account = 'account-b';
      bloc.add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      expect((bloc.state as AuthAuthenticated).user.id, 'account-b');
      expect(themes.state, ThemeMode.system);
      expect(homeContext.read<BoardBloc>(), isNot(same(boardA)));
      await tester.idle();
      expect(
        () => boardA.add(const BoardFetchListRequested()),
        throwsStateError,
      );
      expect(
        () => notificationA.add(const LoadNotifications('account-a')),
        throwsStateError,
      );
      verify(() => notifications.unsubscribe(channels.first)).called(1);
      final boardB = homeContext.read<BoardBloc>();
      final notificationB = homeContext.read<NotificationBloc>();
      expect(boardB, isNot(same(boardA)));
      expect(notificationB, isNot(same(notificationA)));
      final mediaB = homeContext.read<AttachmentMediaCache>();
      expect(mediaB, isNot(same(mediaA)));
      expect(homeContext.read<AccountImageCache>(), isNot(same(imagesA)));
      expect(mediaB.displayUrl('private-path'), 'private-path');

      BuildContext? routeContext;
      appNavigatorKey.currentState!.push(
        MaterialPageRoute<void>(
          builder: (context) {
            routeContext = context;
            return const Scaffold(body: Text('Trang thử'));
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(routeContext!.read<BoardBloc>(), same(boardB));
      expect(routeContext!.read<NotificationBloc>(), same(notificationB));
      appNavigatorKey.currentState!.pop();
      await tester.pumpAndSettle();

      account = null;
      bloc.add(const AuthCheckRequested());
      await tester.pumpAndSettle();
      await tester.idle();
      expect(themes.state, ThemeMode.system);
      expect(
        () => boardB.add(const BoardFetchListRequested()),
        throwsStateError,
      );
      expect(
        () => notificationB.add(const LoadNotifications('account-b')),
        throwsStateError,
      );
      verify(() => notifications.unsubscribe(channels.last)).called(1);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    },
    timeout: const Timeout(Duration(seconds: 15)),
  );
}
