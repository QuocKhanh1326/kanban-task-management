import 'navigation/app_navigation.dart';

import 'package:taks_management_kanban/features/notification/data/repositories/notification_repository_impl.dart';
import 'package:flutter/material.dart';

import 'kanban_app.dart';
import '../core/theme/theme_cubit.dart';
import '../core/database/app_database.dart';
import '../core/database/sync_metadata_local_data_source.dart';
import '../features/board/data/repositories/my_tasks_repository_impl.dart';
import '../features/board/data/sync/mutation_queue_local_data_source.dart';
import '../core/services/network_info_service.dart';
import '../features/board/data/sync/offline_sync_worker.dart';
import '../features/notification/data/services/push_notification_service.dart';
import '../core/services/supabase_service.dart';
import 'offline_sync_scope.dart';
import '../features/auth/data/datasources/auth_remote_data_source.dart';
import '../features/auth/data/datasources/auth_local_data_source.dart';
import '../features/auth/data/repositories/auth_repository_impl.dart';
import '../features/board/data/datasources/board_remote_data_source.dart';
import '../features/board/data/datasources/offline_mutation_remote_data_source.dart';
import '../features/board/data/repositories/board_repository_impl.dart';
import '../features/board/data/repositories/offline_cache_reconciler.dart';
import '../features/notification/data/datasources/notification_remote_data_source.dart';

Future<void> bootstrapApplication() async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeFuture = ThemeCubit.restore();

  // Khởi tạo kết nối Supabase Backend
  await SupabaseService.initialize();
  AppDatabase.instance.accountIdProvider = () =>
      SupabaseService.instance.currentUser?.id;

  final client = SupabaseService.instance.client;
  final network = NetworkInfoService();
  final authRemoteDataSource = AuthRemoteDataSourceImpl(
    client: client,
    authRedirect: SupabaseService.instance.authRedirect,
  );
  final authRepository = AuthRepositoryImpl(
    remoteDataSource: authRemoteDataSource,
    takeEmailLinkReturn: (user) => SupabaseService.instance.authRedirect
        .takeVerifiedEmail(user.id, user.email),
    takeFacebookLinkReturn:
        SupabaseService.instance.authRedirect.takeFacebookLinkReturn,
    localDataSource: AuthLocalDataSource(
      currentAccountId: () => client.auth.currentUser?.id,
    ),
    networkInfo: network,
    beforeLogout: (accountId) => PushNotificationService.instance
        .unregisterDeviceToken(accountId, client: client),
  );

  final boardRemoteDataSource = BoardRemoteDataSourceImpl(client: client);
  final boardRepository = BoardRepositoryImpl(
    remoteDataSource: boardRemoteDataSource,
    networkInfo: network,
  );

  final notificationRemoteDataSource = NotificationRemoteDataSourceImpl(
    client: client,
  );
  final notificationRepository = NotificationRepositoryImpl(
    remoteDataSource: notificationRemoteDataSource,
    client: client,
  );

  final worker = OfflineSyncWorker(
    queue: MutationQueueLocalDataSource(),
    send: OfflineMutationRemoteDataSource(client).send,
    reconcile: (sendPending) async {
      if (await OfflineCacheReconciler(client)
          .reconcile(sendPending: sendPending)) {
        await SyncMetadataLocalDataSource().setLastSyncedAt(
          MyTasksRepositoryImpl.snapshotKey,
          DateTime.now().toUtc(),
        );
      }
    },
    isConnected: () => network.isConnected,
    accountId: () => client.auth.currentUser?.id,
    connectivityChanges: network.onConnectivityChanged,
    accountChanges: client.auth.onAuthStateChange.map(
      (event) => event.session?.user.id,
    ),
  );
  final theme = await themeFuture;
  runApp(
    OfflineSyncScope(
      worker: worker,
      client: client,
      onError: (message, retry) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          showSyncFailure(message, retry);
        });
      },
      child: KanbanApp(
        themeCubit: theme,
        pushService: PushNotificationService.instance,
        authRepository: authRepository,
        boardRepository: boardRepository,
        notificationRepository: notificationRepository,
      ),
    ),
  );
}
