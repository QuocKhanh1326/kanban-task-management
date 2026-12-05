import 'notification_navigator.dart';

import 'board_invite_link_inbox.dart';
import '../core/services/network_info_service.dart';
import '../features/board/domain/repositories/board_invite_link_repository.dart';
import '../features/board/data/repositories/board_invite_link_repository_impl.dart';
import 'notification_push_scope.dart';
import '../features/notification/presentation/notification_opener.dart';
import '../features/notification/data/services/push_notification_service.dart';
import '../features/board/data/datasources/card_dependency_remote_data_source.dart';
import '../features/board/data/datasources/card_remote_data_source.dart';
import '../features/board/data/datasources/label_remote_data_source.dart';
import '../features/board/data/repositories/card_dependency_repository_impl.dart';
import '../features/board/data/repositories/card_repository_impl.dart';
import '../features/board/data/repositories/label_repository_impl.dart';
import '../features/board/domain/repositories/card_dependency_repository.dart';

import 'package:taks_management_kanban/features/notification/data/repositories/notification_repository_impl.dart';

import '../core/services/account_image_cache.dart';
import '../features/attachment/domain/repositories/cover_url_resolver.dart';
import '../features/attachment/data/services/cover_url_resolver.dart';
import '../features/attachment/data/datasources/attachment_remote_data_source.dart';
import '../features/attachment/presentation/attachment_media_cache.dart';
import 'card_detail_route.dart';
import '../features/board/presentation/card_detail_builder.dart';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:uuid/uuid.dart';

import '../core/errors/failures.dart';
import '../core/services/supabase_service.dart';
import '../core/theme/app_theme.dart';
import '../core/theme/theme_cubit.dart';
import '../features/auth/presentation/bloc/auth_bloc.dart';
import '../features/auth/presentation/bloc/auth_event.dart';
import '../features/auth/presentation/bloc/auth_state.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/board/presentation/bloc/board_bloc.dart';
import '../features/board/domain/repositories/board_repository.dart';
import '../features/notification/presentation/bloc/notification_bloc.dart';
import '../features/notification/presentation/bloc/notification_event.dart';
import '../features/notification/data/datasources/notification_remote_data_source.dart';
import '../features/notification/domain/entities/app_notification.dart';
import '../features/notification/domain/repositories/notification_repository.dart';
import 'app_splash_screen.dart';
import 'navigation/app_navigation.dart';
import 'board_detail_route.dart';
import 'my_tasks_route.dart';
import '../features/board/presentation/my_tasks_builder.dart';
import '../features/board/presentation/board_detail_builder.dart';

class KanbanApp extends StatelessWidget {
  final PushNotificationService? pushService;
  final NotificationOpener? notificationOpener;
  final AuthRepository authRepository;
  final BoardRepository boardRepository;
  final NotificationRepository? notificationRepository;
  final Widget? home;
  final BoardDetailBuilder? boardDetailBuilder;
  final ThemeCubit? themeCubit;

  const KanbanApp({
    super.key,
    this.pushService,
    this.notificationOpener,
    required this.authRepository,
    required this.boardRepository,
    this.notificationRepository,
    this.home,
    this.boardDetailBuilder,
    this.themeCubit,
  });

  NotificationRepository _resolveNotificationRepository() {
    if (notificationRepository != null) {
      return notificationRepository!;
    }
    try {
      final client = SupabaseService.instance.client;
      return NotificationRepositoryImpl(
        remoteDataSource: NotificationRemoteDataSourceImpl(client: client),
        client: client,
      );
    } catch (_) {
      return _FallbackNotificationRepository();
    }
  }

  @override
  Widget build(BuildContext context) {
    return BoardInviteLinkHost(
      child: BlocProvider<ThemeCubit>(
        create: (_) => themeCubit ?? ThemeCubit(),
        child: MultiRepositoryProvider(
          providers: [
            RepositoryProvider<BoardInviteLinkRepository>(
              create: (_) => BoardInviteLinkRepositoryImpl(
                client: SupabaseService.instance.client,
                network: NetworkInfoService(),
                currentAccountId: () => authRepository.currentAccountId,
              ),
            ),
            RepositoryProvider<CardDependencyRepository>(
              create: (_) => CardDependencyRepositoryImpl(
                remoteDataSource: CardDependencyRemoteDataSourceImpl(
                  client: SupabaseService.instance.client,
                ),
              ),
            ),
            RepositoryProvider<MyTasksBuilder>(
              create: (_) => (onProfileTap) {
                final account = authRepository.currentAccountId;
                if (account == null) return const SizedBox.shrink();
                return MyTasksRoute(
                  key: ValueKey(account),
                  accountId: account,
                  currentAccountId: () => authRepository.currentAccountId,
                  client: SupabaseService.instance.client,
                  boards: boardRepository,
                  onProfileTap: onProfileTap,
                );
              },
            ),
            RepositoryProvider<NotificationNavigator>(
              create: (_) => NotificationNavigator(
                boards: boardRepository,
                currentAccountId: () => authRepository.currentAccountId,
                cardRepository: () => CardRepositoryImpl(
                  remoteDataSource: CardRemoteDataSourceImpl(
                    client: SupabaseService.instance.client,
                  ),
                  parentRepository: boardRepository,
                ),
                labelRepository: () => LabelRepositoryImpl(
                  remoteDataSource: LabelRemoteDataSourceImpl(
                    client: SupabaseService.instance.client,
                  ),
                ),
              ),
            ),
            RepositoryProvider<NotificationOpener>(
              create: (context) =>
                  notificationOpener ??
                  context.read<NotificationNavigator>().open,
            ),
          ],
          child: RepositoryProvider<BoardDetailBuilder>.value(
            value:
                boardDetailBuilder ??
                (board) => BoardDetailRoute(
                  board: board,
                  boardRepository: boardRepository,
                  client: SupabaseService.instance.client,
                ),
            child: RepositoryProvider<CoverUrlResolver>.value(
              value: (source) => CoverUrlResolverImpl(
                AttachmentRemoteDataSourceImpl(
                  client: SupabaseService.instance.client,
                ),
              ).resolve(source),
              child: RepositoryProvider<CardDetailBuilder>.value(
                value: createCardDetailBuilder(
                  () => SupabaseService.instance.client,
                ),
                child: BlocProvider<AuthBloc>(
                  create: (_) =>
                      AuthBloc(repository: authRepository)
                        ..add(const AuthCheckRequested()),
                  child: _AccountBlocScope(
                    authRepository: authRepository,
                    boardRepository: boardRepository,
                    notificationRepository: _resolveNotificationRepository(),
                    pushService: pushService,
                    child: BlocBuilder<ThemeCubit, ThemeMode>(
                      builder: (context, mode) => MaterialApp(
                        navigatorKey: appNavigatorKey,
                        navigatorObservers: [appSnackBarObserver],
                        scaffoldMessengerKey: appScaffoldMessengerKey,
                        title: 'KBoard',
                        locale: const Locale('vi'),
                        supportedLocales: const [Locale('vi')],
                        localizationsDelegates:
                            GlobalMaterialLocalizations.delegates,

                        debugShowCheckedModeBanner: false,
                        theme: AppTheme.lightTheme,
                        darkTheme: AppTheme.darkTheme,
                        themeMode: mode,
                        home: home ?? const AppSplashScreen(),
                        onGenerateRoute: (settings) {
                          if (settings.name != null &&
                              settings.name!.contains('login-callback')) {
                            return MaterialPageRoute(
                              settings: settings,
                              builder: (context) {
                                WidgetsBinding.instance.addPostFrameCallback((
                                  _,
                                ) {
                                  if (Navigator.of(context).canPop()) {
                                    Navigator.of(context).pop();
                                  }
                                });
                                return const SizedBox.shrink();
                              },
                            );
                          }
                          return null;
                        },
                        onUnknownRoute: (settings) {
                          return MaterialPageRoute(
                            settings: settings,
                            builder: (_) => home ?? const AppSplashScreen(),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AccountBlocScope extends StatelessWidget {
  final PushNotificationService? pushService;
  final AuthRepository authRepository;
  final BoardRepository boardRepository;
  final NotificationRepository notificationRepository;
  final Widget child;

  const _AccountBlocScope({
    this.pushService,
    required this.authRepository,
    required this.boardRepository,
    required this.notificationRepository,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final accounts = BlocSelector<AuthBloc, AuthState, String?>(
      selector: (state) => switch (state) {
        AuthAuthenticated() => state.user.id,
        AuthUnauthenticated() => null,
        _ => authRepository.currentAccountId,
      },
      builder: (_, accountId) => MultiRepositoryProvider(
        providers: [
          RepositoryProvider<AttachmentMediaCache>.value(
            value: AttachmentMediaCache(),
          ),
          RepositoryProvider<AccountImageCache>.value(
            value: AccountImageCache(
              accountId ?? '_signed_out',
              currentAccountId: () => authRepository.currentAccountId,
              downloadPrivateAvatar: (path) => SupabaseService
                  .instance
                  .client
                  .storage
                  .from('avatars')
                  .download(path, cacheNonce: const Uuid().v4()),
            ),
          ),
        ],
        child: MultiBlocProvider(
          providers: [
            BlocProvider<BoardBloc>(
              key: ValueKey(accountId),
              create: (_) => BoardBloc(repository: boardRepository),
            ),
            BlocProvider<NotificationBloc>(
              key: ValueKey(accountId),
              create: (_) {
                final bloc = NotificationBloc(
                  repository: notificationRepository,
                );
                if (accountId != null) bloc.add(LoadNotifications(accountId));
                return bloc;
              },
            ),
          ],
          child: child,
        ),
      ),
    );
    return pushService == null
        ? accounts
        : NotificationPushScope(
            service: pushService!,
            repository: notificationRepository,
            child: accounts,
          );
  }
}

class _FallbackNotificationRepository implements NotificationRepository {
  @override
  Future<Either<Failure, AppNotification>> getNotificationById(
    String id,
  ) async => const Left(PermissionFailure('Không thể xác minh thông báo.'));

  @override
  String? get currentAccountId => null;
  @override
  Future<Either<Failure, List<AppNotification>>> getNotifications([
    String? userId,
  ]) async {
    return const Right([]);
  }

  @override
  Future<Either<Failure, void>> markAsRead(String id) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> markAllAsRead([String? userId]) async {
    return const Right(null);
  }

  @override
  Future<Either<Failure, void>> deleteNotification(String id) async {
    return const Right(null);
  }

  @override
  NotificationSubscription? subscribeToNotifications({
    required String userId,
    required void Function(AppNotification notification) onInserted,
    required void Function(AppNotification notification) onUpdated,
    required void Function(String id) onDeleted,
  }) {
    return null;
  }

  @override
  Future<void> unsubscribe(NotificationSubscription channel) async {}
}
