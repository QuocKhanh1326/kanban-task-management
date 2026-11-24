import 'dart:io';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;
import 'package:taks_management_kanban/app/card_detail_route.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/user_profile.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_event.dart';
import 'package:taks_management_kanban/features/auth/presentation/bloc/auth_state.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_state.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_bloc.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_state.dart';

class _Client extends Mock implements SupabaseClient {}

class _Auth extends Mock implements GoTrueClient {}

class _ProfileAuth extends MockBloc<AuthEvent, AuthState> implements AuthBloc {}

void main() {
  setUp(() async {
    sqfliteFfiInit();
    await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
  });
  tearDown(() => AppDatabase.instance.close());
  testWidgets(
    'Route tạo BLoC một lần, truyền viewer và đóng cả hai khi rời trang',
    (tester) async {
      final client = _Client();
      final auth = _Auth();
      when(() => client.auth).thenReturn(auth);
      when(() => auth.currentUser).thenReturn(
        User.fromJson({
          'id': 'viewer',
          'app_metadata': <String, dynamic>{},
          'user_metadata': {'avatar_url': 'avatar'},
          'aud': 'authenticated',
          'created_at': '2026-10-29T00:00:00Z',
        }),
      );
      late CommentBloc comments;
      late AttachmentBloc attachments;
      Future<void> settleRepositories() async {
        bool loaded() =>
            (comments.state is CommentLoaded ||
                comments.state is CommentFailureState) &&
            (attachments.state is AttachmentLoaded ||
                attachments.state is AttachmentFailureState);
        for (var i = 0; i < 100 && !loaded(); i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(loaded(), isTrue);
      }

      final captured = <CommentBloc>[];
      Widget host() => MaterialApp(
        home: CardDetailRoute(
          cardId: 'c',
          client: client,
          builder: (c, a, id, avatar) {
            comments = c;
            attachments = a;
            captured.add(c);
            return Scaffold(body: Text('$id/$avatar'));
          },
        ),
      );
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      await settleRepositories();
      expect(find.text('viewer/avatar'), findsOneWidget);
      final first = comments;
      await tester.pumpWidget(host());
      await tester.pumpAndSettle();
      expect(comments, same(first));
      final profileAuth = _ProfileAuth();
      when(() => profileAuth.state).thenReturn(
        const AuthAuthenticated(
          UserProfile(
            id: 'viewer',
            email: 'viewer@example.test',
            avatarUrl: 'avatars/viewer/new',
          ),
        ),
      );
      await tester.pumpWidget(
        BlocProvider<AuthBloc>.value(value: profileAuth, child: host()),
      );
      await tester.pumpAndSettle();
      expect(find.text('viewer/avatars/viewer/new'), findsOneWidget);
      await settleRepositories();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      for (var i = 0; i < 100 && !comments.isClosed; i++) {
        await tester.pump(const Duration(milliseconds: 10));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(comments.isClosed, isTrue);
      expect(attachments.isClosed, isTrue);
    },
  );
  test('Bảng và thông báo cùng dùng builder do app lắp', () {
    for (final path in [
      'lib/features/board/presentation/widgets/kanban_column_view.dart',
      'lib/app/notification_navigator.dart',
    ]) {
      expect(
        File(path).readAsStringSync(),
        contains('context.read<CardDetailBuilder>()('),
      );
    }
    final screen = File(
      'lib/features/board/presentation/screens/card_detail_screen.dart',
    ).readAsStringSync();
    for (final symbol in [
      'RepositoryImpl',
      'Supabase.instance',
      'RemoteDataSource',
      '_ownsCommentBloc',
      '_ownsAttachmentBloc',
    ]) {
      expect(screen, isNot(contains(symbol)));
    }
  });
}
