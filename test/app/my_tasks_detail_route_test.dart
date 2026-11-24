import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:taks_management_kanban/app/my_tasks_route.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/my_tasks_cubit.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/card_detail_builder.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/my_tasks_screen.dart';

class _Client extends Mock implements SupabaseClient {}

class _Boards extends Mock implements BoardRepository {}

class _Auth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  testWidgets(
    'Chi tiết từ Việc của tôi lưu lại tên ban đầu sau cập nhật ngoài, giữ trường không sửa',
    (tester) async {
      sqfliteFfiInit();
      final db = (await tester.runAsync(() async {
        await AppDatabase.instance.openAppDatabase(
          path: inMemoryDatabasePath,
          factory: databaseFactoryFfi,
        );
        return AppDatabase.instance
            .forAccount('me')
            .openAppDatabase(
              path: inMemoryDatabasePath,
              factory: databaseFactoryFfi,
            );
      }))!;
      AppDatabase.instance.accountIdProvider = () => 'me';
      addTearDown(() async {
        AppDatabase.instance.accountIdProvider = null;
        await AppDatabase.instance.close();
      });
      const channel = MethodChannel('dev.fluttercommunity.plus/connectivity');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => ['none'],
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final local = CardLocalDataSource(database: db);
      await tester.runAsync(
        () => BoardLocalDataSource(database: db).saveBoard(
          const BoardModel(id: 'b', title: 'Bảng thử', ownerId: 'me'),
        ),
      );
      await tester.runAsync(
        () => local.saveColumn(
          const ColumnModel(
            id: 'col',
            boardId: 'b',
            title: 'Cột thử',
            position: 1,
          ),
        ),
      );
      const original = CardModel(
        id: 'c',
        boardId: 'b',
        columnId: 'col',
        title: 'A',
        position: 1,
        assignees: [
          {'id': 'me', 'name': 'An'},
        ],
      );
      await tester.runAsync(() => local.saveCard(original));
      final auth = _Auth();
      when(() => auth.state).thenReturn(
        const AuthAuthenticated(
          UserProfile(id: 'me', email: 'me@example.test'),
        ),
      );
      addTearDown(auth.close);
      late CardBloc cards;
      late ModalRoute<dynamic> detailRoute;
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(
          value: auth,
          child: RepositoryProvider<CardDetailBuilder>.value(
            value:
                ({
                  required card,
                  required boardTitle,
                  required columns,
                  members,
                  required onUpdateCard,
                  required onDeleteCard,
                  initialScrollToComments,
                  targetCommentId,
                  autoFocusComment,
                  initialReplyUserName,
                }) => Builder(
                  builder: (context) {
                    cards = context.read<CardBloc>();
                    detailRoute = ModalRoute.of(context)!;
                    return Scaffold(
                      body: TextButton(
                        onPressed: () {
                          final latest =
                              (cards.state as CardLoaded).cards.single;
                          onUpdateCard(latest.copyWith(title: 'A'));
                        },
                        child: const Text('Lưu tên ban đầu'),
                      ),
                    );
                  },
                ),
            child: MaterialApp(
              theme: ThemeData(platform: TargetPlatform.android),
              home: MyTasksRoute(
                accountId: 'me',
                currentAccountId: () => 'me',
                client: _Client(),
                boards: _Boards(),
                onProfileTap: () {},
              ),
            ),
          ),
        ),
      );
      Future<void> settleUntil(bool Function() ready) async {
        for (var i = 0; i < 150 && !ready(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(ready(), isTrue);
      }

      await settleUntil(() => find.text('A').evaluate().isNotEmpty);
      await tester.tap(find.text('A'));
      await tester.pumpAndSettle();
      expect(detailRoute.transitionDuration, const Duration(milliseconds: 180));
      await settleUntil(() => cards.state is CardLoaded);
      await tester.runAsync(
        () => local.saveCard(
          original.copyWith(title: 'B', description: 'Mô tả mới'),
        ),
      );
      cards.add(const CardsFetchRequested('b', silent: true));
      await settleUntil(
        () =>
            cards.state is CardLoaded &&
            (cards.state as CardLoaded).cards.single.title == 'B',
      );
      await tester.tap(find.text('Lưu tên ban đầu'));
      await settleUntil(
        () =>
            cards.state is CardLoaded &&
            (cards.state as CardLoaded).cards.single.title == 'A',
      );
      for (var attempt = 0; attempt < 50; attempt++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump();
      }
      final saved = await tester.runAsync<CardModel?>(
        () => local.getCardById('c'),
      );
      expect(saved?.title, 'A');
      expect(saved?.description, 'Mô tả mới');
      final tasksCubit = tester
          .element(find.byType(MyTasksScreen, skipOffstage: false))
          .read<MyTasksCubit>();
      var localReadFinished = false;
      final returned = tasksCubit.stream.listen(
        (_) => localReadFinished = true,
      );
      addTearDown(returned.cancel);
      detailRoute.navigator!.pop();
      await tester.pumpAndSettle();
      await settleUntil(() => localReadFinished);
      expect(find.text('Việc của tôi'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
}
