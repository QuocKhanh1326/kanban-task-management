import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invitation.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_member_repository.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_invite_link.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/board_invite_link_repository.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_invitation_dialog.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_invite_link_manager.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_invite_link_entry.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/board_members_sheet.dart';

class _Links extends Mock implements BoardInviteLinkRepository {}

class _Members extends Mock implements BoardMemberRepository {}

void main() {
  final token = 'a' * 64;
  late _Links links;
  setUp(() {
    links = _Links();
    when(() => links.preview(token)).thenAnswer(
      (_) async => BoardInvitation(
        id: token,
        boardId: 'b',
        boardTitle: 'Bảng riêng tư',
        inviteeEmail: '',
        role: 'OBSERVER',
        status: 'PENDING',
      ),
    );
    when(() => links.accept(token)).thenAnswer((_) async => 'b');
  });
  for (final accept in [true, false]) {
    testWidgets(
      'Liên kết: ${accept ? 'chấp nhận' : 'từ chối'} chỉ cấp quyền khi đồng ý',
      (tester) async {
        final response = Completer<String>();
        when(() => links.accept(token)).thenAnswer((_) => response.future);
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showDialog<bool>(
                    context: context,
                    builder: (_) => BoardInvitationDialog.link(
                      invitationId: token,
                      repository: links,
                      isCurrentAccount: () => true,
                    ),
                  ),
                  child: const Text('Mở'),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Mở'));
        await tester.pumpAndSettle();
        verifyNever(() => links.accept(any()));
        await tester.tap(find.text(accept ? 'Chấp nhận' : 'Từ chối'));
        await tester.pump();
        if (accept) {
          expect(find.text('Đang xử lý…'), findsOneWidget);
          response.complete('b');
          await tester.pumpAndSettle();
          verify(() => links.accept(token)).called(1);
        } else {
          await tester.pumpAndSettle();
          verifyNever(() => links.accept(any()));
        }
        expect(find.byType(AlertDialog), findsNothing);
      },
    );
  }
  testWidgets('Liên kết hết hạn hoặc mất mạng giữ lỗi và cho tải lại', (
    tester,
  ) async {
    when(() => links.preview(token))
        .thenThrow(const ServerFailure('Liên kết đã hết hạn.'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BoardInvitationDialog.link(
            invitationId: token,
            repository: links,
            isCurrentAccount: () => true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Liên kết đã hết hạn.'), findsOneWidget);
    expect(find.text('Chấp nhận'), findsNothing);
    verifyNever(() => links.accept(any()));
  });
  for (final dark in [false, true]) {
    testWidgets('Tạo và thu hồi liên kết không tràn ở Sáng/Tối=$dark', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(393, 852);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      when(() => links.create('b', 'MEMBER')).thenAnswer(
        (_) async => BoardInviteLink(
          token: token,
          role: 'MEMBER',
          expiresAt: DateTime.utc(2026, 11, 26),
        ),
      );
      when(() => links.revoke('b')).thenAnswer((_) async {});
      await tester.pumpWidget(
        MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: Scaffold(
            body: BoardInviteLinkManager(boardId: 'b', repository: links),
          ),
        ),
      );
      expect(find.text('Tạo / lấy liên kết'), findsNothing);
      expect(find.textContaining('Thu hồi liên kết không xóa'), findsNothing);
      expect(
        tester.getRect(find.text('Thu hồi liên kết')).center.dy,
        tester.getRect(find.text('Tạo liên kết')).center.dy,
      );
      await tester.tap(find.text('Tạo liên kết'));
      await tester.pumpAndSettle();
      expect(find.text('Sao chép liên kết'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Sao chép liên kết'));
      await tester.pumpAndSettle();
      expect(copied, 'https://kboard-links.pages.dev/invite/$token');
      expect(find.text('Đã sao chép liên kết mời.'), findsOneWidget);
      await tester.tap(find.text('Thu hồi liên kết'));
      await tester.pumpAndSettle();
      expect(find.text('Xác nhận thu hồi liên kết'), findsOneWidget);
      expect(find.textContaining('Thu hồi liên kết không xóa'), findsOneWidget);
      verifyNever(() => links.revoke('b'));
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      verifyNever(() => links.revoke('b'));
      expect(find.text('Sao chép liên kết'), findsOneWidget);
      await tester.tap(find.text('Thu hồi liên kết'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      verify(() => links.revoke('b')).called(1);
      expect(find.text('Đã thu hồi liên kết mời.'), findsOneWidget);
      expect(find.text('Sao chép liên kết'), findsNothing);
    });
  }
  testWidgets('Dán liên kết sai không đóng hộp thoại', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: BoardInviteLinkEntry())),
    );
    await tester.enterText(find.byType(TextField), 'https://example.com');
    await tester.tap(find.text('Tiếp tục'));
    await tester.pumpAndSettle();
    expect(find.text('Liên kết bảng không hợp lệ.'), findsOneWidget);
  });
  testWidgets(
    'Chủ bảng công khai sao chép đúng liên kết và thông báo thành công',
    (tester) async {
      final members = _Members();
      const id = '8b985731-109a-493e-b5b0-5846c658c938';
      when(() => members.fetchBoardMembers(id)).thenAnswer((_) async => []);
      when(() => members.getPendingBoardInvitations(id))
          .thenAnswer((_) async => []);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'];
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        RepositoryProvider<BoardInviteLinkRepository>.value(
          value: links,
          child: MaterialApp(
            home: Scaffold(
              body: BoardMembersSheet(
                board: const Board(
                  id: id,
                  title: 'Công khai',
                  ownerId: 'a',
                  isPrivate: false,
                ),
                currentUserId: 'a',
                memberRepository: members,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final copy = find.byTooltip('Sao chép liên kết xem bảng');
      await tester.ensureVisible(copy);
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, 'https://kboard-links.pages.dev/board/$id');
      expect(find.byIcon(Icons.check_circle_outline), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);
    },
  );
  testWidgets('Mục tạo liên kết có tiêu đề và nút cộng mở hộp thoại', (
    tester,
  ) async {
    final members = _Members();
    when(() => members.fetchBoardMembers('b')).thenAnswer((_) async => []);
    when(() => members.getPendingBoardInvitations('b'))
        .thenAnswer((_) async => []);
    await tester.pumpWidget(
      RepositoryProvider<BoardInviteLinkRepository>.value(
        value: links,
        child: MaterialApp(
          home: Scaffold(
            body: BoardMembersSheet(
              board: const Board(id: 'b', title: 'Bảng thử', ownerId: 'a'),
              currentUserId: 'a',
              memberRepository: members,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Mời thành viên mới'), findsOneWidget);
    expect(find.text('Tạo liên kết mời bảng'), findsOneWidget);
    final add = find.byTooltip('Tạo liên kết mời bảng');
    expect(
      tester.getSize(find.widgetWithIcon(IconButton, Icons.add_rounded)).height,
      greaterThanOrEqualTo(48),
    );
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Tạo liên kết'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
