import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_member_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_members_sheet.dart';

class _MockBoardRemote extends Mock implements BoardRemoteDataSource {}

class _MockNetwork extends Mock implements NetworkInfoService {}

class _MockMemberRepo extends Mock implements BoardMemberRepository {}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('BoardRepositoryImpl.updateBoardMemberRole', () {
    late Database db;
    late _MockBoardRemote remote;
    late _MockNetwork network;
    late BoardRepositoryImpl repository;

    setUp(() async {
      db = await AppDatabase.instance.openAppDatabase(
        path: inMemoryDatabasePath,
      );
      remote = _MockBoardRemote();
      network = _MockNetwork();
      repository = BoardRepositoryImpl(
        remoteDataSource: remote,
        localDataSource: BoardLocalDataSource(database: db),
        cardLocalDataSource: CardLocalDataSource(database: db),
        syncMetadata: SyncMetadataLocalDataSource(database: db),
        mutationQueue: MutationQueueLocalDataSource(database: db),
        networkInfo: network,
      );
    });

    tearDown(() async => db.close());

    test('Gọi remote đổi vai trò khi có mạng', () async {
      when(() => network.isConnected).thenAnswer((_) async => true);
      when(
        () => remote.updateBoardMemberRole(
          memberId: 'm-2',
          role: 'OBSERVER',
        ),
      ).thenAnswer((_) async {});

      await repository.updateBoardMemberRole(
        memberId: 'm-2',
        role: 'OBSERVER',
      );

      verify(
        () => remote.updateBoardMemberRole(
          memberId: 'm-2',
          role: 'OBSERVER',
        ),
      ).called(1);
    });

    test('Từ chối đổi vai trò khi ngoại tuyến và không gọi máy chủ', () async {
      when(() => network.isConnected).thenAnswer((_) async => false);

      await expectLater(
        () => repository.updateBoardMemberRole(
          memberId: 'm-2',
          role: 'OBSERVER',
        ),
        throwsA(
          isA<ServerFailure>().having(
            (e) => e.message,
            'message',
            'Cần kết nối mạng để đổi vai trò thành viên.',
          ),
        ),
      );

      verifyNever(
        () => remote.updateBoardMemberRole(
          memberId: any(named: 'memberId'),
          role: any(named: 'role'),
        ),
      );
    });

    test('Nguồn remote chặn nâng quyền thành OWNER trước khi gửi', () async {
      final dataSource = BoardRemoteDataSourceImpl(
        client: SupabaseClient('https://example.supabase.co', 'anon-key'),
      );
      await expectLater(
        () => dataSource.updateBoardMemberRole(
          memberId: 'm-2',
          role: 'OWNER',
        ),
        throwsA(isA<ValidationFailure>()),
      );
    });
  });

  group('BoardMembersSheet — Đổi vai trò thành viên', () {
    const board = Board(
      id: 'board-1',
      title: 'Bảng thử',
      ownerId: 'owner-1',
    );
    const ownerMember = BoardMember(
      id: 'bm-owner',
      boardId: 'board-1',
      userId: 'owner-1',
      role: 'OWNER',
      fullName: 'Chủ Bảng',
      email: 'owner@example.com',
    );
    const normalMember = BoardMember(
      id: 'bm-member',
      boardId: 'board-1',
      userId: 'user-2',
      role: 'MEMBER',
      fullName: 'Nguyễn An',
      email: 'an@example.com',
    );

    late _MockMemberRepo memberRepo;

    setUp(() {
      memberRepo = _MockMemberRepo();
      when(
        () => memberRepo.getPendingBoardInvitations('board-1'),
      ).thenAnswer((_) async => const []);
    });

    testWidgets(
      'Chủ bảng đổi vai trò Thành viên sang Quan sát và cập nhật lại danh sách',
      (tester) async {
        var currentMembers = <BoardMember>[ownerMember, normalMember];
        when(() => memberRepo.fetchBoardMembers('board-1')).thenAnswer(
          (_) async => currentMembers,
        );
        when(
          () => memberRepo.updateBoardMemberRole(
            memberId: 'bm-member',
            role: 'OBSERVER',
          ),
        ).thenAnswer((_) async {
          currentMembers = const [
            ownerMember,
            BoardMember(
              id: 'bm-member',
              boardId: 'board-1',
              userId: 'user-2',
              role: 'OBSERVER',
              fullName: 'Nguyễn An',
              email: 'an@example.com',
            ),
          ];
        });

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BoardMembersSheet(
                currentUserId: 'owner-1',
                board: board,
                memberRepository: memberRepo,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Chỉ có 1 nút đổi vai trò (của Nguyễn An), không có cho Chủ bảng.
        final roleButton = find.byTooltip('Đổi vai trò thành viên');
        expect(roleButton, findsOneWidget);

        await tester.tap(roleButton);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Quan sát').last);
        await tester.pumpAndSettle();

        verify(
          () => memberRepo.updateBoardMemberRole(
            memberId: 'bm-member',
            role: 'OBSERVER',
          ),
        ).called(1);
        expect(find.text('Đã cập nhật vai trò thành viên.'), findsOneWidget);
        expect(find.text('Quan sát'), findsOneWidget);
      },
    );

    testWidgets('Hiển thị thông báo lỗi tiếng Việt khi đổi vai trò thất bại', (
      tester,
    ) async {
      when(() => memberRepo.fetchBoardMembers('board-1')).thenAnswer(
        (_) async => const [ownerMember, normalMember],
      );
      when(
        () => memberRepo.updateBoardMemberRole(
          memberId: 'bm-member',
          role: 'OBSERVER',
        ),
      ).thenThrow(
        const ServerFailure('Cần kết nối mạng để đổi vai trò thành viên.'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardMembersSheet(
              currentUserId: 'owner-1',
              board: board,
              memberRepository: memberRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Đổi vai trò thành viên'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Quan sát').last);
      await tester.pumpAndSettle();

      expect(
        find.text('Cần kết nối mạng để đổi vai trò thành viên.'),
        findsOneWidget,
      );
    });

    testWidgets('Thành viên không phải chủ bảng không thấy nút đổi vai trò', (
      tester,
    ) async {
      when(() => memberRepo.fetchBoardMembers('board-1')).thenAnswer(
        (_) async => const [ownerMember, normalMember],
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BoardMembersSheet(
              currentUserId: 'user-2',
              board: board,
              memberRepository: memberRepo,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Đổi vai trò thành viên'), findsNothing);
    });
  });
}
