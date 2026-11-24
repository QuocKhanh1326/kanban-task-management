import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:taks_management_kanban/core/services/account_image_cache.dart';
import 'package:taks_management_kanban/core/widgets/account_image_provider.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_cover_banner_widget.dart';
import 'package:taks_management_kanban/features/board/presentation/widgets/card_feed_avatar.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Uint8List png;
  setUpAll(() async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawColor(const ui.Color(0xFF123456), ui.BlendMode.src);
    final picture = recorder.endRecording();
    final image = await picture.toImage(1, 1);
    png = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer
        .asUint8List();
    image.dispose();
    picture.dispose();
  });
  late Directory folder;
  var account = 'A';
  setUp(() async {
    folder = await Directory.systemTemp.createTemp('kanban_image_test_');
    account = 'A';
  });
  tearDown(() => folder.delete(recursive: true));

  test('Avatar thành viên khác dùng lại cache sau mở lại ngoại tuyến và đổi phiên không đọc được', () async {
    var active = 'viewer';
    var calls = 0;
    final cache = AccountImageCache(
      'viewer',
      rootDirectory: folder,
      currentAccountId: () => active,
      downloadPrivateAvatar: (path) async {
        expect(path, 'owner/image');
        calls++;
        return png;
      },
    );
    expect(await cache.privateAvatarBytes('avatars/owner/image'), png);
    expect(await cache.privateAvatarBytes('avatars/owner/image'), png);
    expect(calls, 1);
    final offline = AccountImageCache(
      'viewer',
      rootDirectory: folder,
      currentAccountId: () => active,
      downloadPrivateAvatar: (_) async =>
          throw const SocketException('Ngoại tuyến'),
    );
    expect(await offline.privateAvatarBytes('avatars/owner/image'), png);
    active = 'other';
    expect(await cache.privateAvatarBytes('avatars/owner/image'), isNull);
    expect(await offline.privateAvatarBytes('avatars/owner/image'), isNull);
  });
  test('Avatar chính chủ dùng lại cache sau mở lại ngoại tuyến và đổi phiên không đọc được', () async {
    var calls = 0;
    final cache = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      downloadPrivateAvatar: (_) async {
        calls++;
        return png;
      },
    );
    expect(await cache.privateAvatarBytes('avatars/A/photo'), png);
    expect(await cache.privateAvatarBytes('avatars/A/photo'), png);
    expect(calls, 1);
    final offline = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      downloadPrivateAvatar: (_) async =>
          throw const SocketException('Ngoại tuyến'),
    );
    expect(await offline.privateAvatarBytes('avatars/A/photo'), png);
    expect(await offline.privateAvatarBytes('avatars/A/new-photo'), isNull);
    account = 'B';
    expect(await offline.privateAvatarBytes('avatars/A/photo'), isNull);
    final other = AccountImageCache(
      'B',
      rootDirectory: folder,
      currentAccountId: () => account,
      downloadPrivateAvatar: (_) async =>
          throw const SocketException('Ngoại tuyến'),
    );
    expect(await other.privateAvatarBytes('avatars/A/photo'), isNull);
  });
  test('Không ghi avatar chính chủ nếu đổi tài khoản trong lúc tải', () async {
    final response = Completer<Uint8List>();
    final cache = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      downloadPrivateAvatar: (_) => response.future,
    );
    final pending = cache.privateAvatarBytes('avatars/A/photo');
    await pumpEventQueue();
    account = 'B';
    response.complete(png);
    expect(await pending, isNull);
    account = 'A';
    final offline = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      downloadPrivateAvatar: (_) async =>
          throw const SocketException('Ngoại tuyến'),
    );
    expect(await offline.privateAvatarBytes('avatars/A/photo'), isNull);
  });
  testWidgets(
    'Bìa và avatar sau khởi động lại đọc đĩa khi đã xóa cache RAM và mất mạng',
    (tester) async {
      Future<void> settleImages({bool Function()? ready}) async {
        for (var i = 0; i < 30; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          if (PaintingBinding.instance.imageCache.pendingImageCount == 0 &&
              (ready?.call() ?? true)) {
            return;
          }
        }
        expect(PaintingBinding.instance.imageCache.pendingImageCount, 0);
        if (ready != null) expect(ready(), isTrue);
      }

      var onlineCalls = 0;
      var offlineCalls = 0;
      const cover = 'https://example.test/cover.png';
      const avatar = 'https://example.test/avatar.png';
      final online = AccountImageCache(
        'A',
        rootDirectory: folder,
        currentAccountId: () => account,
        download: (_) async {
          onlineCalls++;
          return png;
        },
      );
      Widget host(AccountImageCache cache) =>
          RepositoryProvider<AccountImageCache>.value(
            value: cache,
            child: const MaterialApp(
              home: Scaffold(
                body: Column(
                  children: [
                    CardCoverBannerWidget(coverUrl: cover, height: 100),
                    CardFeedAvatar(
                      avatarUrl: avatar,
                      userName: 'Nguyễn Văn An',
                    ),
                  ],
                ),
              ),
            ),
          );
      await tester.runAsync(
        () => Future.wait([online.fileFor(cover), online.fileFor(avatar)]),
      );
      await tester.pumpWidget(host(online));
      await settleImages();
      expect(onlineCalls, 2);
      await tester.pumpWidget(const SizedBox());
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      final restarted = AccountImageCache(
        'A',
        rootDirectory: folder,
        currentAccountId: () => account,
        download: (_) async {
          offlineCalls++;
          throw const SocketException('Ngoại tuyến');
        },
      );
      await tester.runAsync(
        () =>
            Future.wait([restarted.fileFor(cover), restarted.fileFor(avatar)]),
      );
      await tester.pumpWidget(host(restarted));
      await settleImages();
      expect(offlineCalls, 0);
      for (final (widgetType, url) in [
        (CardCoverBannerWidget, cover),
        (CardFeedAvatar, avatar),
      ]) {
        final section = find.byType(widgetType);
        final image = tester.widget<Image>(
          find.descendant(of: section, matching: find.byType(Image)),
        );
        final provider = image.image as AccountImageProvider;
        expect(provider.url, url);
        expect(provider.cache, same(restarted));
        final rendered = tester.widget<RawImage>(
          find.descendant(of: section, matching: find.byType(RawImage)),
        );
        expect(rendered.image, isNotNull, reason: '$widgetType phải hiện ảnh.');
      }
      expect(find.text('Không thể tải ảnh bìa'), findsNothing);
      expect(tester.takeException(), isNull);
      account = 'B';
      final switched = AccountImageCache(
        'B',
        rootDirectory: folder,
        currentAccountId: () => account,
        download: (_) async => throw const SocketException('Ngoại tuyến'),
      );
      await tester.pumpWidget(host(switched));
      final avatarSection = find.byType(CardFeedAvatar);
      final switchedAvatar =
          tester
                  .widget<Image>(
                    find.descendant(
                      of: avatarSection,
                      matching: find.byType(Image),
                    ),
                  )
                  .image
              as AccountImageProvider;
      expect(switchedAvatar.cache, same(switched));
      final fallback = find.descendant(
        of: avatarSection,
        matching: find.text('NA'),
      );
      await settleImages(
        ready: () =>
            fallback.evaluate().isNotEmpty &&
            find.text('Không thể tải ảnh bìa').evaluate().isNotEmpty,
      );
      expect(fallback, findsOneWidget);
      expect(
        find.descendant(of: avatarSection, matching: find.byType(RawImage)),
        findsNothing,
      );
      expect(find.text('Không thể tải ảnh bìa'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
      await settleImages();
    },
  );
  test('Ảnh đã xem tồn tại sau tạo lại cache khi offline; URL ký mới dùng cùng object', () async {
    var downloads = 0;
    final online = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async {
        downloads++;
        return png;
      },
    );
    const path =
        'https://example.test/storage/v1/object/sign/covers/board/photo.png';
    final first = await online.fileFor('$path?token=old');
    expect(first, isNotNull);
    final restarted = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => throw const SocketException('Ngoại tuyến'),
    );
    final offline = await restarted.fileFor('$path?token=new');
    expect(offline?.path, first!.path);
    expect(await offline!.readAsBytes(), png);
    expect(downloads, 1);
    account = 'B';
    final otherAccount = AccountImageCache(
      'B',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => throw const SocketException('Ngoại tuyến'),
    );
    expect(await otherAccount.fileFor('$path?token=new'), isNull);
    expect(await restarted.fileFor('$path?token=new'), isNull);
  });
  test('Không dùng ảnh tài khoản A cho B hoặc hoàn tất yêu cầu A khi đã đổi tài khoản', () async {
    final response = Completer<Uint8List>();
    final cache = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) => response.future,
    );
    final pending = cache.fileFor('https://example.test/avatar.png');
    await pumpEventQueue();
    account = 'B';
    response.complete(png);
    expect(await pending, isNull);
    final other = AccountImageCache(
      'B',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => throw const SocketException('Ngoại tuyến'),
    );
    expect(await other.fileFor('https://example.test/avatar.png'), isNull);
  });
  test('Các lượt cùng ảnh dùng một yêu cầu; nội dung lỗi không được ghi thành ảnh cache', () async {
    var downloads = 0;
    final cache = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async {
        downloads++;
        return png;
      },
    );
    final result = await Future.wait(
      List.generate(4, (_) => cache.fileFor('https://example.test/a.png')),
    );
    expect(result.every((file) => file != null), isTrue);
    expect(result.map((file) => file!.path).toSet(), hasLength(1));
    expect(downloads, 1);
    final bad = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => Uint8List.fromList(utf8.encode('Lỗi máy chủ')),
    );
    expect(await bad.fileFor('https://example.test/bad.png'), isNull);
    final attachmentFile = await File('${folder.path}/attachment.png')
        .writeAsBytes(png);
    final localCover = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => throw const SocketException('Ngoại tuyến'),
    );
    const cover =
        'https://example.test/storage/v1/object/sign/attachments/cover.png';
    expect(
      await localCover.fileFor(cover, localFile: attachmentFile),
      isNotNull,
    );
    final reopened = AccountImageCache(
      'A',
      rootDirectory: folder,
      currentAccountId: () => account,
      download: (_) async => throw const SocketException('Ngoại tuyến'),
    );
    expect(await reopened.fileFor(cover), isNotNull);
  });
}
