import 'package:taks_management_kanban/features/comment/data/repositories/empty_comment_repository.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/core/theme/app_theme.dart';
import 'package:taks_management_kanban/core/widgets/app_snack_bar.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/card_repository.dart';

import 'dart:io';
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// Dùng HTTP giả lập để kiểm tra màn hình không tự ghi Supabase lần thứ hai.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_bloc.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_event.dart';
import 'package:taks_management_kanban/features/comment/presentation/bloc/comment_state.dart';
import 'package:taks_management_kanban/features/attachment/domain/entities/attachment.dart';
import 'package:taks_management_kanban/features/attachment/domain/repositories/attachment_repository.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_bloc.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_event.dart';
import 'package:taks_management_kanban/features/attachment/presentation/bloc/attachment_state.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_preview_dialog.dart';
import 'package:taks_management_kanban/features/attachment/presentation/widgets/attachment_section_widget.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_subtask.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/card_detail_screen.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_comment_bar.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_subtasks_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_assignees_section.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_labels_section.dart';
import 'package:taks_management_kanban/features/board/presentation/screens/label_management_screen.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_member.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_label.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/label_state.dart';

class MockAttachmentBloc extends MockBloc<AttachmentEvent, AttachmentState>
    implements AttachmentBloc {}

class MockAttachmentRepository extends Mock implements AttachmentRepository {
  @override
  Future<Either<Failure, File>> getAttachmentFile(
    Attachment attachment,
  ) async =>
      const Left(NotFoundFailure('Chưa tải nội dung trong ca kiểm thử này.'));

  @override
  Stream<List<Attachment>> watchAttachments(String cardId) async* {
    final result = await getAttachments(cardId);
    yield result.fold((failure) => throw failure, (items) => items);
  }
}

class MockCommentBloc extends MockBloc<CommentEvent, CommentState>
    implements CommentBloc {}

class MockCardBloc extends MockBloc<CardEvent, CardState> implements CardBloc {}

class _PermissionCardRepository extends Mock implements CardRepository {}

class MockSectionLabelBloc extends MockBloc<LabelEvent, LabelState>
    implements LabelBloc {}

class MemoryPkceStorage extends GotrueAsyncStorage {
  final values = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => values[key];
  @override
  Future<void> setItem({required String key, required String value}) async {
    values[key] = value;
  }

  @override
  Future<void> removeItem({required String key}) async {
    values.remove(key);
  }
}

void main() {
  late MockAttachmentBloc mockAttachmentBloc;
  late MockAttachmentRepository mockRepository;

  final sampleAttachments = [
    Attachment(
      id: 'att-1',
      cardId: 'card-1',
      uploadedBy: 'user-1',
      fileName: 'bao_cao_tai_chinh.pdf',
      fileUrl: 'board-1/card-1/1700000000_bao_cao.pdf',
      fileType: 'application/pdf',
      fileSize: 2 * 1024 * 1024, // 2MB
      createdAt: DateTime(2026, 10, 10, 8, 30),
    ),
    Attachment(
      id: 'att-2',
      cardId: 'card-1',
      uploadedBy: 'user-1',
      fileName: 'anh_giao_dien.png',
      fileUrl: 'board-1/card-1/1700000001_anh.png',
      fileType: 'image/png',
      fileSize: 512 * 1024, // 512KB
      createdAt: DateTime(2026, 10, 10, 9, 0),
    ),
  ];

  setUp(() {
    mockAttachmentBloc = MockAttachmentBloc();
    mockRepository = MockAttachmentRepository();
    when(() => mockAttachmentBloc.repository).thenReturn(mockRepository);
  });

  group('AttachmentPreviewDialog Pinch-to-zoom Tests', () {
    testWidgets('1. Hiển thị InteractiveViewer hỗ trợ thu phóng và tên tệp', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AttachmentPreviewDialog(
              imageUrl: 'https://example.com/test.png',
              fileName: 'anh_test.png',
              onSetAsCover: () {},
              onDownload: () {},
            ),
          ),
        ),
      );

      // Xác minh tiêu đề tệp
      expect(find.text('anh_test.png'), findsOneWidget);

      // Xác minh InteractiveViewer hỗ trợ pinch-to-zoom
      final viewerFinder = find.byType(InteractiveViewer);
      expect(viewerFinder, findsOneWidget);

      final InteractiveViewer viewer = tester.widget(viewerFinder);
      expect(viewer.panEnabled, isTrue);
      expect(viewer.minScale, 0.5);
      expect(viewer.maxScale, 4.0);

      // Xác minh các nút công thái học
      expect(find.byTooltip('Đặt làm ảnh bìa'), findsOneWidget);
      expect(find.byTooltip('Tải về máy'), findsOneWidget);
      expect(find.byTooltip('Đóng'), findsOneWidget);
      expect(
        find.text('Chụm hoặc vuốt hai ngón tay để phóng to / thu nhỏ ảnh'),
        findsOneWidget,
      );
    });

    testWidgets(
      '2. Kích hoạt callback onSetAsCover khi bấm nút Đặt làm ảnh bìa',
      (WidgetTester tester) async {
        bool setCoverCalled = false;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: AttachmentPreviewDialog(
                imageUrl: 'https://example.com/test.png',
                fileName: 'anh_test.png',
                onSetAsCover: () {
                  setCoverCalled = true;
                },
              ),
            ),
          ),
        );

        await tester.tap(find.byTooltip('Đặt làm ảnh bìa'));
        await tester.pump();

        expect(setCoverCalled, isTrue);
      },
    );

    testWidgets(
      '3. Dòng gợi ý cử chỉ không bị tràn ngang trên màn hình hẹp hoặc chữ phóng to',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(360, 800),
                textScaler: TextScaler.linear(1.2),
              ),
              child: const Scaffold(
                body: AttachmentPreviewDialog(
                  imageUrl: 'https://example.com/test.png',
                  fileName: 'anh_test.png',
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(
          find.text('Chụm hoặc vuốt hai ngón tay để phóng to / thu nhỏ ảnh'),
          findsOneWidget,
        );
      },
    );
  });

  group('AttachmentSectionWidget UI Integration Tests', () {
    testWidgets(
      'Người quan sát đọc chi tiết thẻ và vẫn nhìn thấy ô bình luận',
      (tester) async {
        final comments = MockCommentBloc();
        when(() => comments.state).thenReturn(const CommentInitial());
        when(() => mockAttachmentBloc.state)
            .thenReturn(AttachmentLoaded([sampleAttachments.first]));
        await tester.pumpWidget(
          MaterialApp(
            home: CardDetailScreen(
              card: const KanbanCard(
                id: 'card',
                boardId: 'board',
                columnId: 'column',
                title: 'Thẻ thử',
                position: 1,
                description: 'Mô tả đã lưu',
              ),
              boardTitle: 'Bảng thử',
              columns: const [],
              members: const [
                BoardMember(
                  id: 'm',
                  boardId: 'board',
                  userId: 'observer',
                  role: 'OBSERVER',
                ),
              ],
              currentUserId: 'observer',
              onUpdateCard: (_) => fail('Người quan sát không được ghi thẻ.'),
              onDeleteCard: () => fail('Người quan sát không được xóa thẻ.'),
              attachmentBloc: mockAttachmentBloc,
              commentBloc: comments,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Thẻ thử'), findsOneWidget);
        expect(find.text('Mô tả đã lưu'), findsOneWidget);
        expect(find.byType(CardCommentBar), findsOneWidget);
        expect(find.byTooltip('Xóa thẻ'), findsNothing);
        expect(find.text('Thêm nhãn'), findsNothing);
        expect(find.byIcon(Icons.person_add_alt_1_outlined), findsNothing);
        final editable = tester.widgetList<EditableText>(
          find.byType(EditableText),
        );
        expect(
          editable
              .where((field) => field.controller.text == 'Thẻ thử')
              .single
              .readOnly,
          isTrue,
        );
        final filename = find.text(sampleAttachments.first.fileName);
        await tester.scrollUntilVisible(
          filename.hitTestable(),
          160,
          scrollable: find
              .descendant(
                of: find.byType(CustomScrollView),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        expect(find.byTooltip('Thêm tệp đính kèm'), findsNothing);
        await tester.tap(find.byTooltip('Tùy chọn tệp đính kèm'));
        await tester.pumpAndSettle();
        expect(find.text('Tải tệp xuống'), findsOneWidget);
        expect(find.text('Xóa tệp'), findsNothing);
      },
    );

    testWidgets('SnackBar chi tiết nằm trên ô bình luận khi mở bàn phím', (
      tester,
    ) async {
      final states = StreamController<AttachmentState>();
      addTearDown(states.close);
      whenListen(
        mockAttachmentBloc,
        states.stream,
        initialState: const AttachmentInitial(),
      );
      final comments = MockCommentBloc();
      when(() => comments.state).thenReturn(const CommentInitial());
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpWidget(
        MaterialApp(
          home: CardDetailScreen(
            card: const KanbanCard(
              id: 'card-1',
              boardId: 'board-1',
              columnId: 'column-1',
              title: 'Thẻ kiểm tra',
              position: 1,
            ),
            boardTitle: 'Bảng thử',
            columns: const [],
            members: const [],
            onUpdateCard: (_) {},
            onDeleteCard: () {},
            attachmentBloc: mockAttachmentBloc,
            commentBloc: comments,
          ),
        ),
      );
      await tester.pump();
      states.add(const AttachmentFailureState('Không thể lưu tệp.'));
      await tester.pumpAndSettle();
      final composer = tester.getRect(find.byType(CardCommentBar));
      final bar = tester.getRect(find.byType(SnackBar));
      expect(bar.bottom, lessThanOrEqualTo(composer.top));
    });

    testWidgets('Đổi trang xóa thông báo cũ và giữ cảnh báo toàn ứng dụng', (
      tester,
    ) async {
      final messenger = GlobalKey<ScaffoldMessengerState>();
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          scaffoldMessengerKey: messenger,
          navigatorObservers: [AppSnackBarNavigatorObserver(messenger)],
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () {
                  showAppSnackBar(context, 'Lỗi màn cũ');
                  showAppSnackBar(context, 'Lỗi cũ đang chờ');
                  showAppSnackBarOn(messenger.currentState, 'Lỗi đồng bộ');
                },
                child: const Text('Hiện lỗi'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Hiện lỗi'));
      await tester.pumpAndSettle();
      expect(find.text('Lỗi màn cũ'), findsOneWidget);

      navigator.currentState!.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('Màn mới')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Lỗi màn cũ'), findsNothing);
      expect(find.text('Lỗi cũ đang chờ'), findsNothing);
      expect(find.text('Lỗi đồng bộ'), findsOneWidget);
    });

    testWidgets('Đổi ảnh bìa chỉ cập nhật ảnh, lỗi tệp dùng SnackBar nổi', (
      tester,
    ) async {
      final states = StreamController<AttachmentState>();
      addTearDown(states.close);
      whenListen(
        mockAttachmentBloc,
        states.stream,
        initialState: const AttachmentInitial(),
      );
      String? cover;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: Scaffold(
            body: BlocProvider<AttachmentBloc>.value(
              value: mockAttachmentBloc,
              child: AttachmentSectionWidget(
                cardId: 'card-1',
                boardId: 'board-1',
                onCoverChanged: (value) => cover = value,
              ),
            ),
          ),
        ),
      );

      states.add(const AttachmentCoverUpdated('cover'));
      await tester.pump();
      expect(cover, 'cover');
      expect(find.byType(SnackBar), findsNothing);

      states.add(const AttachmentFailureState('Không thể lưu tệp.'));
      await tester.pump();
      await tester.pumpAndSettle();
      final bar = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(bar.behavior, SnackBarBehavior.floating);
      expect(bar.duration, const Duration(seconds: 5));
      expect(bar.backgroundColor, isNull);
      expect(find.byIcon(Icons.error_outline), findsOneWidget);

      states.add(const AttachmentInitial());
      states.add(const AttachmentFailureState('Không thể lưu tệp.'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsNothing);
    });
    testWidgets(
      '3. Hiển thị danh sách tệp đính kèm với định dạng KB/MB và icon MIME',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state)
            .thenReturn(AttachmentLoaded(sampleAttachments));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BlocProvider<AttachmentBloc>.value(
                value: mockAttachmentBloc,
                child: AttachmentSectionWidget(
                  boardId: 'board-1',
                  cardId: 'card-1',
                  onCoverChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        // Xác minh tiêu đề khu vực và nút dấu + bên phải
        expect(find.text('TỆP ĐÍNH KÈM (2)'), findsOneWidget);
        expect(find.byTooltip('Thêm tệp đính kèm'), findsOneWidget);
        expect(find.byIcon(Icons.add_rounded), findsOneWidget);

        // Xác minh 2 nhóm tách biệt: Tệp đính kèm hình ảnh & Các tệp đính kèm
        expect(find.text('Tệp đính kèm hình ảnh'), findsOneWidget);
        expect(find.text('Các tệp đính kèm'), findsOneWidget);

        // Xác minh hiển thị tên các tệp
        expect(find.text('bao_cao_tai_chinh.pdf'), findsOneWidget);
        expect(find.text('anh_giao_dien.png'), findsOneWidget);

        // Xác minh dung lượng định dạng
        expect(find.text('2.0 MB'), findsOneWidget);
        expect(find.text('512.0 KB'), findsOneWidget);

        // Xác minh icon định dạng
        expect(find.byIcon(Icons.picture_as_pdf_rounded), findsOneWidget);
        expect(find.byIcon(Icons.image_rounded), findsOneWidget);
      },
    );

    testWidgets('4. Không hiển thị thông báo khi chưa có tệp đính kèm nào', (
      WidgetTester tester,
    ) async {
      when(() => mockAttachmentBloc.state)
          .thenReturn(const AttachmentLoaded([]));

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BlocProvider<AttachmentBloc>.value(
              value: mockAttachmentBloc,
              child: AttachmentSectionWidget(
                boardId: 'board-1',
                cardId: 'card-1',
                onCoverChanged: (_) {},
              ),
            ),
          ),
        ),
      );

      expect(find.text('Chưa có tệp đính kèm nào.'), findsNothing);
      expect(find.text('TỆP ĐÍNH KÈM (0)'), findsOneWidget);
    });

    testWidgets('Chỉ dựng ảnh gần vùng nhìn thấy và cuộn được đến ảnh cuối', (
      tester,
    ) async {
      when(() => mockAttachmentBloc.state).thenReturn(
        AttachmentLoaded(
          List.generate(
            20,
            (index) => Attachment(
              id: 'image-$index',
              cardId: 'card-1',
              uploadedBy: 'user-1',
              fileName: 'ảnh-$index.png',
              fileUrl: 'ảnh-$index.png',
              fileType: 'image/png',
              fileSize: 512,
              createdAt: DateTime.utc(2026, 11, 13),
            ),
          ),
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BlocProvider<AttachmentBloc>.value(
              value: mockAttachmentBloc,
              child: AttachmentSectionWidget(
                boardId: 'board-1',
                cardId: 'card-1',
                onCoverChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      expect(find.text('TỆP ĐÍNH KÈM (20)'), findsOneWidget);
      expect(find.text('ảnh-0.png'), findsOneWidget);
      expect(find.text('ảnh-19.png'), findsNothing);

      final position = tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position;
      position.jumpTo(position.maxScrollExtent);
      await tester.pumpAndSettle();
      final viewport = tester.getRect(find.byType(CustomScrollView));
      expect(
        viewport.contains(tester.getCenter(find.text('ảnh-19.png'))),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      '5. Hiển thị thanh tiến độ LinearProgressIndicator khi đang tải',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state)
            .thenReturn(const AttachmentLoading());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BlocProvider<AttachmentBloc>.value(
                value: mockAttachmentBloc,
                child: AttachmentSectionWidget(
                  boardId: 'board-1',
                  cardId: 'card-1',
                  onCoverChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(
          find.text('Đang xử lý tệp... Vui lòng đợi trong giây lát.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      '6. Không hiển thị banner ảnh bìa trùng lặp trong AttachmentSectionWidget khi có coverUrl',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state).thenReturn(
          AttachmentLoaded(
            sampleAttachments,
            coverUrl: 'https://example.com/cover.jpg',
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BlocProvider<AttachmentBloc>.value(
                value: mockAttachmentBloc,
                child: AttachmentSectionWidget(
                  boardId: 'board-1',
                  cardId: 'card-1',
                  coverUrl: 'https://example.com/cover.jpg',
                  onCoverChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        expect(find.text('Ảnh bìa hiện tại'), findsNothing);
      },
    );

    testWidgets(
      '7. Mở menu 3 chấm dọc và hiển thị hộp thoại xác nhận xóa tệp với 100% tiếng Việt',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state)
            .thenReturn(AttachmentLoaded(sampleAttachments));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BlocProvider<AttachmentBloc>.value(
                value: mockAttachmentBloc,
                child: AttachmentSectionWidget(
                  boardId: 'board-1',
                  cardId: 'card-1',
                  onCoverChanged: (_) {},
                ),
              ),
            ),
          ),
        );

        // Nhấn nút menu 3 chấm dọc của tệp đầu tiên
        final moreButtons = find.byTooltip('Tùy chọn tệp đính kèm');
        expect(moreButtons, findsNWidgets(2));
        await tester.tap(moreButtons.first);
        await tester.pumpAndSettle();

        // Chọn mục "Xóa tệp" trong menu
        await tester.tap(find.text('Xóa tệp'));
        await tester.pumpAndSettle();

        // Xác minh dialog xác nhận hiển thị
        expect(find.text('Xác nhận xóa tệp'), findsOneWidget);
        expect(find.byIcon(Icons.delete_forever_rounded), findsOneWidget);
        final cancel = find.widgetWithText(OutlinedButton, 'Hủy');
        final confirm = find.widgetWithText(ElevatedButton, 'Xóa tệp');
        expect(tester.getSize(cancel), tester.getSize(confirm));
        expect(
          find.textContaining('Bạn có chắc chắn muốn xóa tệp'),
          findsOneWidget,
        );
        expect(find.text('Hủy'), findsOneWidget);
        expect(find.text('Xóa tệp'), findsOneWidget);
      },
    );

    testWidgets(
      '8. Nhấn nút dấu + mở Bottom Sheet phẳng gồm 2 mục Chụp ảnh và Tệp',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state)
            .thenReturn(AttachmentLoaded(sampleAttachments));

        final theme = ValueNotifier(AppTheme.lightTheme);
        addTearDown(theme.dispose);
        await tester.pumpWidget(
          ValueListenableBuilder<ThemeData>(
            valueListenable: theme,
            builder: (_, value, _) => MaterialApp(
              theme: value,
              home: Scaffold(
                body: BlocProvider<AttachmentBloc>.value(
                  value: mockAttachmentBloc,
                  child: AttachmentSectionWidget(
                    boardId: 'board-1',
                    cardId: 'card-1',
                    onCoverChanged: (_) {},
                  ),
                ),
              ),
            ),
          ),
        );

        // Nhấn vào nút + (Thêm tệp đính kèm)
        await tester.tap(find.byTooltip('Thêm tệp đính kèm'));
        await tester.pumpAndSettle();

        // Xác minh Bottom Sheet hiển thị gọn gàng đúng 2 mục: Chụp ảnh và Tệp
        expect(find.text('Chụp ảnh'), findsOneWidget);
        expect(find.text('Tệp'), findsOneWidget);
        expect(find.byIcon(Icons.camera_alt_outlined), findsOneWidget);
        expect(find.byIcon(Icons.attach_file_rounded), findsNWidgets(2));
        final material = find
            .descendant(
              of: find.byType(BottomSheet),
              matching: find.byType(Material),
            )
            .first;
        for (final value in [AppTheme.darkTheme, AppTheme.lightTheme]) {
          theme.value = value;
          await tester.pumpAndSettle();
          expect(
            tester.widget<Material>(material).color,
            value.colorScheme.surface,
          );
          expect(
            tester.widget<Text>(find.text('Chụp ảnh')).style!.color,
            value.colorScheme.onSurface,
          );
        }
      },
    );
  });

  group('CardDetailScreen Attachment Integration Tests', () {
    testWidgets('Đọc lại số tệp không đổi không báo thẻ vừa được sửa', (
      tester,
    ) async {
      final states = StreamController<AttachmentState>();
      addTearDown(states.close);
      whenListen(
        mockAttachmentBloc,
        states.stream,
        initialState: const AttachmentInitial(),
      );
      final comments = MockCommentBloc();
      when(() => comments.state)
          .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
      final changed = <KanbanCard>[];
      await tester.pumpWidget(
        MaterialApp(
          home: CardDetailScreen(
            card: const KanbanCard(
              id: 'card-1',
              boardId: 'board-1',
              columnId: 'col-1',
              title: 'Thẻ thử',
              position: 1,
            ),
            boardTitle: 'Bảng',
            columns: const [],
            onUpdateCard: changed.add,
            onDeleteCard: () {},
            attachmentBloc: mockAttachmentBloc,
            commentBloc: comments,
          ),
        ),
      );
      await tester.scrollUntilVisible(
        find.byTooltip('Thêm tệp đính kèm'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      states.add(const AttachmentLoaded([]));
      await tester.pump();
      expect(changed, isEmpty);

      states.add(AttachmentLoaded(sampleAttachments));
      await tester.pump();
      expect(changed.single.attachmentsCount, 2);
      await tester.pump(const Duration(seconds: 2));
    });

    Future<void> openEditSections(
      WidgetTester tester,
      List<KanbanCard> changed, {
      List<BoardMember> members = const [],
      LabelBloc? labelBloc,
      KanbanCard? card,
    }) async {
      final comments = MockCommentBloc();
      when(() => comments.state)
          .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
      when(() => mockAttachmentBloc.state)
          .thenReturn(const AttachmentLoaded([]));
      final screen = CardDetailScreen(
        card:
            card ??
            const KanbanCard(
              id: 'edit-sections',
              boardId: 'board-a',
              columnId: 'column-a',
              title: 'Thẻ',
              description: 'Mô tả gốc',
              position: 1,
            ),
        boardTitle: 'Bảng',
        columns: const [],
        members: members,
        onUpdateCard: changed.add,
        onDeleteCard: () {},
        attachmentBloc: mockAttachmentBloc,
        commentBloc: comments,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: TargetPlatform.android),
          home: labelBloc == null
              ? screen
              : BlocProvider<LabelBloc>.value(value: labelBloc, child: screen),
        ),
      );
    }

    testWidgets('Chi tiết thẻ chỉ dựng việc phụ gần vùng cuộn', (tester) async {
      await openEditSections(
        tester,
        [],
        card: KanbanCard(
          id: 'checklist',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Thẻ thử',
          position: 1,
          subtasks: List.generate(
            100,
            (i) => CardSubtask(
              id: 'subtask-$i',
              cardId: 'checklist',
              title: 'Việc phụ thử $i',
              position: i.toDouble(),
            ),
          ),
        ),
      );
      expect(find.text('Việc phụ thử 99').evaluate().length, 0);
      final scroll = find
          .descendant(
            of: find.byType(CustomScrollView),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Việc phụ thử 99'),
        400,
        scrollable: scroll,
      );
      expect(find.text('Việc phụ thử 99'), findsOneWidget);
    });

    testWidgets(
      'RA-06E: Modal gán/gỡ người phụ trách cập nhật entity từ section',
      (tester) async {
        final changed = <KanbanCard>[];
        await openEditSections(
          tester,
          changed,
          members: const [
            BoardMember(
              id: 'member',
              boardId: 'board-a',
              userId: 'user',
              fullName: 'Khánh',
            ),
          ],
        );
        final button = find.descendant(
          of: find.byType(CardAssigneesSection),
          matching: find.byIcon(Icons.person_add_alt_1_outlined),
        );
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('GIAO VIỆC CHO THÀNH VIÊN'), findsOneWidget);
        await tester.tap(find.text('Khánh'));
        await tester.pumpAndSettle();
        expect(changed.last.assignees.single.id, 'user');
        expect(changed.last.assignees.single.name, 'Khánh');
        expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
        await tester.tap(find.text('Khánh'));
        await tester.pumpAndSettle();
        expect(changed.last.assignees, isEmpty);
        expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
        expect(changed.last.description, 'Mô tả gốc');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('RA-06E: Mở quản lý nhãn và chọn nhãn cập nhật thẻ', (
      tester,
    ) async {
      final changed = <KanbanCard>[];
      final labels = MockSectionLabelBloc();
      whenListen(
        labels,
        const Stream<LabelState>.empty(),
        initialState: const LabelLoaded(
          labels: [
            BoardLabel(
              id: 'label',
              boardId: 'board-a',
              name: 'Nhãn thử',
              colorHex: '#123456',
            ),
          ],
        ),
      );
      await openEditSections(tester, changed, labelBloc: labels);
      final button = find.descendant(
        of: find.byType(CardLabelsSection),
        matching: find.text('Thêm nhãn'),
      );
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(find.byType(LabelManagementScreen), findsOneWidget);
      final route = ModalRoute.of(
        tester.element(find.byType(LabelManagementScreen)),
      )!;
      expect(route.transitionDuration, const Duration(milliseconds: 180));
      await tester.tap(find.text('Nhãn thử'));
      await tester.pumpAndSettle();
      expect(changed.last.labels.single.id, 'label');
      expect(changed.last.description, 'Mô tả gốc');
      Navigator.of(tester.element(find.byType(LabelManagementScreen))).pop();
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(CardLabelsSection),
          matching: find.text('Nhãn thử'),
        ),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'RA-06D: Tiêu đề rỗng được khôi phục, lưu và hoàn thành giữ trường khác',
      (tester) async {
        final changed = <KanbanCard>[];
        await openEditSections(tester, changed);
        final title = find.widgetWithText(TextFormField, 'Thẻ');
        await tester.tap(title);
        await tester.enterText(title, '   ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(changed, isEmpty);
        expect(find.widgetWithText(TextFormField, 'Thẻ'), findsOneWidget);
        await tester.enterText(title, '  Tiêu đề mới  ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        expect(changed.single.title, 'Tiêu đề mới');
        final completion = find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.constraints?.maxWidth == 22 &&
              widget.constraints?.maxHeight == 22,
        );
        await tester.tap(completion);
        await tester.pump();
        expect(changed.last.isCompleted, isTrue);
        expect(changed.last.title, 'Tiêu đề mới');
        expect(changed.last.description, 'Mô tả gốc');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('RA-06C: Hủy mô tả khôi phục nội dung gốc và không phát ghi', (
      tester,
    ) async {
      final changed = <KanbanCard>[];
      await openEditSections(tester, changed);
      final description = find.widgetWithText(TextFormField, 'Mô tả gốc');
      await tester.ensureVisible(description);
      await tester.tap(description);
      await tester.enterText(description, 'Bản nháp cần hủy');
      await tester.pump();
      await tester.tap(find.byTooltip('Hủy chỉnh sửa mô tả'));
      await tester.pump();
      expect(find.widgetWithText(TextFormField, 'Mô tả gốc'), findsOneWidget);
      expect(changed, isEmpty);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Tạo danh sách công việc riêng và giữ công việc phụ cũ', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final changed = <KanbanCard>[];
      await openEditSections(
        tester,
        changed,
        card: const KanbanCard(
          id: 'edit-sections',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Thẻ',
          position: 1,
          subtasks: [
            CardSubtask(
              id: 'legacy-item',
              cardId: 'edit-sections',
              title: 'Việc phụ A',
              position: 1,
            ),
          ],
          subtasksCount: 1,
        ),
      );
      final addList = find.text('Thêm danh sách công việc');
      await tester.ensureVisible(addList);
      await tester.tap(addList);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Tên danh sách'),
        'Kiểm thử',
      );
      await tester.tap(find.text('Tạo danh sách'));
      await tester.pumpAndSettle();
      expect(find.text('Kiểm thử'), findsOneWidget);
      expect(
        changed.last.subtasks.map((task) => task.title),
        contains('Việc phụ A'),
      );
      final list = changed.last.checklists.single;
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Việc phụ A'), findsOneWidget);
      final item = find
          .widgetWithText(TextField, '+ Thêm mục checklist...')
          .last;
      await tester.ensureVisible(item);
      await tester.enterText(item, 'Kiểm tra danh sách');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(changed.last.subtasks.last.checklistId, list.id);
      await tester.ensureVisible(find.text('Kiểm thử'));
      await tester.tap(find.text('Kiểm thử'));
      await tester.pumpAndSettle();
      expect(find.text('Kiểm tra danh sách'), findsNothing);
      expect(find.text('Việc phụ A'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('Đổi tên và xác nhận xóa đúng danh sách, giữ mục mặc định', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(800, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final changed = <KanbanCard>[];
      await openEditSections(
        tester,
        changed,
        card: const KanbanCard(
          id: 'edit-sections',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Thẻ',
          position: 1,
          checklists: [(id: 'list', title: 'Tên cũ')],
          subtasks: [
            CardSubtask(
              id: 'legacy',
              cardId: 'edit-sections',
              title: 'Giữ lại',
              position: 1,
            ),
            CardSubtask(
              id: 'grouped',
              cardId: 'edit-sections',
              title: 'Xóa cùng nhóm',
              position: 2,
              checklistId: 'list',
              isCompleted: true,
            ),
          ],
          subtasksCount: 2,
          completedSubtasksCount: 1,
        ),
      );
      final menu = find.byTooltip('Tùy chọn danh sách').last;
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đổi tên danh sách'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(
        tester
            .widget<TextField>(
              find.byKey(const ValueKey('checklist-name:list')),
            )
            .controller!
            .selection,
        TextSelection.collapsed(offset: 'Tên cũ'.length),
      );
      await tester.enterText(
        find.byKey(const ValueKey('checklist-name:list')),
        '  Tên mới  ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(changed.last.checklists.single.title, 'Tên mới');
      expect(changed.last.subtasks.length, 2);
      final changesBeforeEmpty = changed.length;
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đổi tên danh sách'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('checklist-name:list')),
        '   ',
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(changed.length, changesBeforeEmpty);
      expect(find.text('Tên mới'), findsOneWidget);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đổi tên danh sách'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('checklist-name:list')),
        'Tên khi rời ô',
      );
      await tester.tap(find.text('CÔNG VIỆC PHỤ'));
      await tester.pumpAndSettle();
      expect(changed.last.checklists.single.title, 'Tên khi rời ô');
      expect(find.byKey(const ValueKey('checklist-name:list')), findsNothing);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa danh sách'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hủy'));
      await tester.pumpAndSettle();
      expect(changed.last.checklists, isNotEmpty);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa danh sách'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xóa danh sách').last);
      await tester.pumpAndSettle();
      expect(changed.last.checklists, isEmpty);
      expect(changed.last.subtasks.single.id, 'legacy');
      expect(changed.last.subtasksCount, 1);
      expect(changed.last.completedSubtasksCount, 0);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    for (final rename in [true, false]) {
      testWidgets(
        'Nhóm mặc định có menu và ${rename ? 'đổi tên trực tiếp' : 'xóa cả nhóm'} không xuất hiện lại',
        (tester) async {
          tester.view.physicalSize = const Size(800, 1800);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final changed = <KanbanCard>[];
          await openEditSections(
            tester,
            changed,
            card: const KanbanCard(
              id: 'edit-sections',
              boardId: 'board-a',
              columnId: 'column-a',
              title: 'Thẻ',
              position: 1,
              checklists: [(id: 'other', title: 'Nhóm khác')],
              subtasks: [
                CardSubtask(
                  id: 'legacy',
                  cardId: 'edit-sections',
                  title: 'Việc cũ',
                  position: 1,
                  isCompleted: true,
                ),
                CardSubtask(
                  id: 'other-task',
                  cardId: 'edit-sections',
                  title: 'Mục nhóm khác',
                  position: 2,
                  checklistId: 'other',
                ),
              ],
              subtasksCount: 2,
              completedSubtasksCount: 1,
            ),
          );
          final header = find.byKey(const ValueKey('checklist-header:default'));
          final menu = find.descendant(
            of: header,
            matching: find.byTooltip('Tùy chọn danh sách'),
          );
          await tester.ensureVisible(header);
          expect(menu, findsOneWidget);
          await tester.tap(menu);
          await tester.pumpAndSettle();
          await tester.tap(
            find.text(rename ? 'Đổi tên danh sách' : 'Xóa danh sách'),
          );
          await tester.pumpAndSettle();
          if (rename) {
            expect(find.byType(AlertDialog), findsNothing);
            await tester.enterText(
              find.byKey(const ValueKey('checklist-name:default')),
              'Nhóm đã đổi tên',
            );
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pumpAndSettle();
            final card = changed.last;
            final list = card.checklists.singleWhere(
              (list) => list.title == 'Nhóm đã đổi tên',
            );
            expect(card.subtasks.first.id, 'legacy');
            expect(card.subtasks.first.isCompleted, isTrue);
            expect(card.subtasks.first.checklistId, list.id);
            expect(card.subtasks.last.checklistId, 'other');
            expect(card.subtasksCount, 2);
          } else {
            await tester.tap(find.text('Xóa danh sách').last);
            await tester.pumpAndSettle();
            expect(changed.last.subtasks.single.id, 'other-task');
            expect(changed.last.checklists.single.id, 'other');
            expect(changed.last.subtasksCount, 1);
            expect(changed.last.completedSubtasksCount, 0);
          }
          expect(header, findsNothing);
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 2));
        },
      );
    }

    testWidgets('Sửa lại được mô tả đã định dạng sau khi lưu', (tester) async {
      final changed = <KanbanCard>[];
      await openEditSections(tester, changed);
      final field = find.widgetWithText(TextFormField, 'Mô tả gốc');
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.enterText(field, '**Cần kiểm tra**');
      await tester.pump();
      await tester.tap(find.byTooltip('Lưu mô tả'));
      await tester.pumpAndSettle();
      expect(changed.single.description, '**Cần kiểm tra**');

      final preview = find.text('Cần kiểm tra', findRichText: true);
      await tester.ensureVisible(preview);
      await tester.tap(preview);
      await tester.pumpAndSettle();
      expect(
        find.widgetWithText(TextFormField, '**Cần kiểm tra**'),
        findsOneWidget,
      );
      expect(find.byTooltip('In đậm'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('RA-06L: Thêm việc phụ trên màn hình trả thứ tự đã chuẩn hóa', (
      tester,
    ) async {
      final changed = <KanbanCard>[];
      await openEditSections(
        tester,
        changed,
        card: const KanbanCard(
          id: 'edit-sections',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Thẻ',
          position: 1,
          subtasks: [
            CardSubtask(
              id: 'old-task',
              cardId: 'edit-sections',
              title: 'Đã làm',
              position: 1e25,
              isCompleted: true,
            ),
          ],
        ),
      );
      final section = find.byType(CardSubtasksSection);
      final input = find.descendant(
        of: section,
        matching: find.byType(TextField),
      );
      await tester.scrollUntilVisible(
        input,
        250,
        scrollable: find
            .descendant(
              of: find.byType(CustomScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.enterText(input, 'Mới');
      await tester.tap(
        find.descendant(of: section, matching: find.byIcon(Icons.add)),
      );
      await tester.pump();
      expect(changed.single.subtasks.map((s) => s.position), [65536, 131072]);
      expect(changed.single.subtasks.first.id, 'old-task');
      expect(changed.single.completedSubtasksCount, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'RA-06C: Thêm, tích và xóa việc phụ cập nhật entity qua màn hình',
      (tester) async {
        final changed = <KanbanCard>[];
        await openEditSections(
          tester,
          changed,
          card: const KanbanCard(
            id: 'edit-sections',
            boardId: 'board-a',
            columnId: 'column-a',
            title: 'Thẻ',
            description: 'Mô tả gốc',
            position: 1,
            checklists: [(id: 'test-list', title: 'Danh sách')],
          ),
        );
        await tester.ensureVisible(find.text('Danh sách'));
        await tester.tap(find.text('Danh sách'));
        await tester.pumpAndSettle();
        final section = find.byType(CardSubtasksSection);
        final input = find.descendant(
          of: section,
          matching: find.byType(TextField),
        );
        await tester.scrollUntilVisible(
          input,
          140,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.enterText(input, '  Việc phụ mới  ');
        await tester.tap(
          find.descendant(of: section, matching: find.byIcon(Icons.add)),
        );
        await tester.pump();
        final created = changed.single.subtasks.single;
        expect(created.title, 'Việc phụ mới');
        expect(created.cardId, 'edit-sections');
        expect(
          created.id,
          matches(
            RegExp(
              r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
            ),
          ),
        );
        expect(created.position, 65536);
        expect(tester.widget<TextField>(input).controller!.text, isEmpty);
        final checkbox = find.descendant(
          of: section,
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is Container &&
                widget.constraints?.maxWidth == 16 &&
                widget.constraints?.maxHeight == 16,
          ),
        );
        await tester.ensureVisible(checkbox);
        await tester.tap(checkbox);
        await tester.pump();
        expect(changed.last.subtasks.single.id, created.id);
        expect(
          [changed.last.subtasksCount, changed.last.completedSubtasksCount],
          [1, 1],
        );
        await tester.tap(
          find.descendant(of: section, matching: find.byIcon(Icons.close)),
        );
        await tester.pump();
        expect(changed, hasLength(3));
        expect(changed.last.subtasks, isEmpty);
        expect(
          [changed.last.subtasksCount, changed.last.completedSubtasksCount],
          [0, 0],
        );
        expect(changed.last.description, 'Mô tả gốc');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    testWidgets('OFF-05-R02: Xóa hết mô tả phát ra ý định xóa tường minh', (
      tester,
    ) async {
      final comments = MockCommentBloc();
      when(() => comments.state)
          .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
      when(() => mockAttachmentBloc.state)
          .thenReturn(const AttachmentLoaded([]));
      final changed = <KanbanCard>[];
      await tester.pumpWidget(
        MaterialApp(
          home: CardDetailScreen(
            card: const KanbanCard(
              id: 'clear-description',
              boardId: 'board-a',
              columnId: 'column-a',
              title: 'Thẻ',
              description: 'Mô tả cũ',
              position: 1,
            ),
            boardTitle: 'Bảng',
            columns: const [],
            onUpdateCard: changed.add,
            onDeleteCard: () {},
            attachmentBloc: mockAttachmentBloc,
            commentBloc: comments,
          ),
        ),
      );
      final description = find.widgetWithText(TextFormField, 'Mô tả cũ');
      await tester.ensureVisible(description);
      await tester.tap(description);
      await tester.enterText(description, '');
      await tester.pump();
      await tester.tap(find.byTooltip('Lưu mô tả'));
      await tester.pump();
      expect(changed, hasLength(1));
      expect(changed.single.description, isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      'U12: Thẻ mất quyền hiện lý do, ngừng sửa và không tự quay lại',
      (tester) async {
        const card = KanbanCard(
          id: 'revoked',
          boardId: 'board-a',
          columnId: 'column-a',
          title: 'Thẻ thử',
          position: 1,
        );
        final repository = _PermissionCardRepository();
        when(() => repository.watchCards('board-a')).thenAnswer(
          (_) => Stream.error(
            const PermissionFailure('Bạn không còn quyền truy cập bảng.'),
          ),
        );
        final cards = CardBloc(repository: repository);
        addTearDown(cards.close);
        cards.emit(const CardLoaded([card]));
        final comments = MockCommentBloc();
        when(() => comments.state)
            .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
        when(() => mockAttachmentBloc.state)
            .thenReturn(const AttachmentLoaded([]));
        final changed = <KanbanCard>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(),
            home: BlocProvider<CardBloc>.value(
              value: cards,
              child: CardDetailScreen(
                card: card,
                boardTitle: 'Bảng',
                columns: const [],
                onUpdateCard: changed.add,
                onDeleteCard: () {},
                attachmentBloc: mockAttachmentBloc,
                commentBloc: comments,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        cards.add(const CardsFetchRequested('board-a', silent: true));
        await tester.pumpAndSettle();
        expect(find.byType(CardDetailScreen), findsOneWidget);
        expect(find.text('Bạn không còn quyền truy cập bảng.'), findsOneWidget);
        expect(find.text('Thẻ đã được xóa.'), findsNothing);
        expect(find.byType(TextFormField), findsNothing);
        expect(changed, isEmpty);
        final message = find.text('Bạn không còn quyền truy cập bảng.');
        final text = tester.widget<Text>(message);
        final color = DefaultTextStyle.of(tester.element(message)).style
            .merge(text.style)
            .color!;
        final background = tester
            .widget<Scaffold>(find.byType(Scaffold))
            .backgroundColor!;
        final first = background.computeLuminance(),
            second = color.computeLuminance();
        final contrast = first > second
            ? (first + .05) / (second + .05)
            : (second + .05) / (first + .05);
        expect(contrast, greaterThanOrEqualTo(4.5));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 2));
      },
    );

    for (final overlay in [false, true]) {
      testWidgets(
        'Thẻ đã xóa: giữ thông báo đến khi người dùng tự quay lại, có hộp thoại: $overlay',
        (tester) async {
          const card = KanbanCard(
            id: 'revoked',
            boardId: 'board-a',
            columnId: 'column-a',
            title: 'Nội dung bị thu hồi',
            position: 1,
          );
          final cards = MockCardBloc();
          final states = StreamController<CardState>.broadcast();
          addTearDown(states.close);
          when(() => cards.state).thenReturn(const CardLoaded([card]));
          when(() => cards.stream).thenAnswer((_) => states.stream);
          final comments = MockCommentBloc();
          when(() => comments.state)
              .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
          when(() => mockAttachmentBloc.state)
              .thenReturn(const AttachmentLoaded([]));
          final changes = <KanbanCard>[];
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BlocProvider<CardBloc>.value(
                        value: cards,
                        child: CardDetailScreen(
                          card: card,
                          boardTitle: 'Bảng',
                          columns: const [],
                          onUpdateCard: changes.add,
                          onDeleteCard: () {},
                          attachmentBloc: mockAttachmentBloc,
                          commentBloc: comments,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Mở thẻ'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Mở thẻ'));
          await tester.pumpAndSettle();
          states.add(const CardFailureState('Lỗi kết nối tạm thời.'));
          await tester.pump();
          expect(find.byType(CardDetailScreen), findsOneWidget);
          if (overlay) {
            showDialog<void>(
              context: tester.element(find.byType(CardDetailScreen)),
              builder: (_) =>
                  const AlertDialog(title: Text('Hộp thoại của thẻ')),
            );
            await tester.pumpAndSettle();
          } else {
            final title = find.widgetWithText(
              TextFormField,
              'Nội dung bị thu hồi',
            );
            await tester.enterText(title, 'Bản nháp chưa lưu');
            await tester.pump();
          }
          states.add(const CardLoaded([]));
          await tester.pumpAndSettle();
          expect(find.byType(CardDetailScreen), findsOneWidget);
          expect(find.text('Thẻ đã được xóa.'), findsOneWidget);
          expect(find.byType(TextFormField), findsNothing);
          expect(find.text('Hộp thoại của thẻ'), findsNothing);
          expect(changes, isEmpty);
          expect(
            tester
                .widget<IconButton>(
                  find.widgetWithIcon(IconButton, Icons.delete_outline),
                )
                .onPressed,
            isNull,
          );
          if (overlay) {
            Navigator.of(tester.element(find.byType(CardDetailScreen))).pop();
          } else {
            await tester.tap(find.byTooltip('Quay lại'));
          }
          await tester.pumpAndSettle();
          expect(find.byType(CardDetailScreen), findsNothing);
          expect(find.text('Mở thẻ'), findsOneWidget);
          expect(changes, isEmpty);
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          expect(states.hasListener, isFalse);
        },
      );
    }

    for (final dirty in [false, true]) {
      testWidgets(
        'Hai thiết bị: chi tiết nhận nội dung mới, bản nháp tiêu đề=$dirty',
        (tester) async {
          const card = KanbanCard(
            id: 'live-card',
            boardId: 'board',
            columnId: 'col',
            title: 'Tiêu đề cũ',
            description: 'Mô tả cũ',
            position: 1,
          );
          final states = StreamController<CardState>.broadcast();
          final cards = MockCardBloc();
          final comments = MockCommentBloc();
          whenListen(
            cards,
            states.stream,
            initialState: const CardLoaded([card]),
          );
          when(() => comments.state)
              .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
          when(() => mockAttachmentBloc.state)
              .thenReturn(const AttachmentLoaded([]));
          final changes = <KanbanCard>[];
          await tester.pumpWidget(
            MaterialApp(
              home: Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => BlocProvider<CardBloc>.value(
                        value: cards,
                        child: CardDetailScreen(
                          card: card,
                          boardTitle: 'Bảng',
                          columns: const [],
                          onUpdateCard: changes.add,
                          onDeleteCard: () {},
                          attachmentBloc: mockAttachmentBloc,
                          commentBloc: comments,
                        ),
                      ),
                    ),
                  ),
                  child: const Text('Mở thẻ trực tiếp'),
                ),
              ),
            ),
          );
          await tester.tap(find.text('Mở thẻ trực tiếp'));
          await tester.pumpAndSettle();
          if (dirty) {
            await tester.enterText(
              find.widgetWithText(TextFormField, 'Tiêu đề cũ'),
              'Bản nháp của B',
            );
          }
          states.add(
            CardLoaded([
              card.copyWith(title: 'Tiêu đề từ A', description: 'Mô tả từ A'),
            ]),
          );
          await tester.pumpAndSettle();
          expect(
            find.text(dirty ? 'Bản nháp của B' : 'Tiêu đề từ A'),
            findsOneWidget,
          );
          expect(find.text('Mô tả từ A'), findsOneWidget);
          expect(
            changes,
            isEmpty,
            reason: 'Cập nhật từ xa không phát lại thành chỉnh sửa local.',
          );
          if (dirty) {
            await tester.testTextInput.receiveAction(TextInputAction.done);
            await tester.pump();
            expect(changes.single.title, 'Bản nháp của B');
            expect(changes.single.description, 'Mô tả từ A');
          }
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          await states.close();
          await cards.close();
          await comments.close();
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('Rà soát 4: Hoàn thành thẻ chỉ đi qua callback Repository', (
      tester,
    ) async {
      var directWrites = 0;
      final changed = <KanbanCard>[];
      await tester.runAsync(
        () => Supabase.initialize(
          url: 'https://example.supabase.co',
          publishableKey: 'public-key',
          accessToken: () async => 'fake-token',
          authOptions: FlutterAuthClientOptions(
            autoRefreshToken: false,
            persistSession: false,
            detectSessionInUri: false,
            pkceAsyncStorage: MemoryPkceStorage(),
          ),
          debug: false,
          httpClient: MockClient((request) async {
            if (request.url.path.endsWith('/cards') &&
                request.method == 'PATCH') {
              directWrites++;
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
      addTearDown(() => tester.runAsync(() => Supabase.instance.dispose()));
      final comments = MockCommentBloc();
      when(() => comments.state)
          .thenReturn(const CommentLoaded(comments: [], activityLogs: []));
      when(() => mockAttachmentBloc.state)
          .thenReturn(const AttachmentLoaded([]));
      await tester.pumpWidget(
        MaterialApp(
          home: CardDetailScreen(
            card: const KanbanCard(
              id: 'single-write',
              boardId: 'board-a',
              columnId: 'column-a',
              title: 'Một đường ghi',
              position: 1,
            ),
            boardTitle: 'Bảng',
            columns: const [],
            onUpdateCard: changed.add,
            onDeleteCard: () {},
            attachmentBloc: mockAttachmentBloc,
            commentBloc: comments,
          ),
        ),
      );
      await tester.pump();
      final completion = find
          .byWidgetPredicate(
            (w) => w is InkWell && w.customBorder is CircleBorder,
          )
          .first;
      await tester.tap(completion);
      await tester.pump(const Duration(milliseconds: 100));
      expect(changed, hasLength(1));
      expect(changed.single.isCompleted, isTrue);
      expect(directWrites, 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets(
      '8. CardDetailScreen tích hợp AttachmentSectionWidget và Banner ảnh bìa',
      (WidgetTester tester) async {
        when(() => mockAttachmentBloc.state).thenReturn(
          AttachmentLoaded(
            sampleAttachments,
            coverUrl: 'https://example.com/cover.jpg',
          ),
        );

        const card = KanbanCard(
          id: 'card-1',
          columnId: 'col-1',
          boardId: 'board-1',
          title: 'Chi tiết thẻ test',
          position: 1000.0,
          coverUrl: 'https://example.com/cover.jpg',
        );

        final ownedComments = CommentBloc(repository: EmptyCommentRepository());
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: CardDetailScreen(
                card: card,
                boardTitle: 'Bảng Dự Án',
                columns: const [],
                members: const [],
                onUpdateCard: (_) {},
                onDeleteCard: () {},
                attachmentBloc: mockAttachmentBloc,
                commentBloc: ownedComments,
              ),
            ),
          );

          await tester.pump();

          // Xác minh tiêu đề thẻ
          expect(find.text('Chi tiết thẻ test'), findsOneWidget);

          // Xác minh nút gỡ ảnh bìa ở banner
          expect(find.byTooltip('Gỡ ảnh bìa'), findsOneWidget);

          // Khu vực đính kèm nằm bên dưới trình chỉnh sửa và ảnh bìa.
          await tester.scrollUntilVisible(
            find.byTooltip('Thêm tệp đính kèm'),
            250,
            scrollable: find
                .descendant(
                  of: find.byType(CustomScrollView),
                  matching: find.byType(Scrollable),
                )
                .first,
          );
          expect(find.byType(AttachmentSectionWidget), findsOneWidget);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump(const Duration(seconds: 2));
          await tester.runAsync(ownedComments.close);
        }
      },
    );
  });
}
