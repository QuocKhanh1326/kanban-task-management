import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';

class MockConnectivity extends Mock implements Connectivity {}

void main() {
  // Khởi tạo SQLite FFI phục vụ kiểm thử in-memory độc lập
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Thử Thách Đối Kháng & Kiểm Thử Biên (Adversarial Challenge) - Milestone 1', () {
    // =========================================================================
    // PHẦN 1: SyncMetadataLocalDataSource Edge Cases & Stress Testing
    // =========================================================================
    group('SyncMetadataLocalDataSource Adversarial Suite', () {
      late Database db;
      late SyncMetadataLocalDataSource dataSource;

      setUp(() async {
        db = await AppDatabase.instance.openAppDatabase(
          path: inMemoryDatabasePath,
        );
        dataSource = SyncMetadataLocalDataSource(database: db);
      });

      tearDown(() async {
        await AppDatabase.instance.close();
      });

      test(
        'TC_ADV_SYNC_001: Mốc thời gian năm nhuận (29/2) và các năm thế kỷ',
        () async {
          // 1. Arrange: Chuẩn bị các mốc thời gian năm nhuận và thế kỷ
          final leap2024 = DateTime.utc(2024, 2, 29, 23, 59, 59, 999);
          final leap2028 = DateTime.utc(2028, 2, 29, 12, 0, 0);
          final centuryLeap2000 = DateTime.utc(2000, 2, 29, 0, 0, 0);

          // 2. Act: Lưu các mốc thời gian năm nhuận
          await dataSource.setLastSyncedAt('leap_2024', leap2024);
          await dataSource.setLastSyncedAt('leap_2028', leap2028);
          await dataSource.setLastSyncedAt('century_2000', centuryLeap2000);

          // 3. Assert: Đọc lại chính xác từng mốc
          final res2024 = await dataSource.getLastSyncedAt('leap_2024');
          final res2028 = await dataSource.getLastSyncedAt('leap_2028');
          final res2000 = await dataSource.getLastSyncedAt('century_2000');

          expect(res2024, isNotNull);
          expect(res2024!.isAtSameMomentAs(leap2024), isTrue);
          expect(res2028, isNotNull);
          expect(res2028!.isAtSameMomentAs(leap2028), isTrue);
          expect(res2000, isNotNull);
          expect(res2000!.isAtSameMomentAs(centuryLeap2000), isTrue);
        },
      );

      test(
        'TC_ADV_SYNC_002: Bảo toàn độ chính xác mili-giây và micro-giây',
        () async {
          // 1. Arrange: Mốc thời gian chứa cả mili-giây và micro-giây
          final preciseTime = DateTime.utc(2026, 10, 25, 14, 20, 30, 123, 456);

          // 2. Act: Lưu và truy vấn lại
          await dataSource.setLastSyncedAt('precise_entity', preciseTime);
          final retrieved = await dataSource.getLastSyncedAt('precise_entity');

          // 3. Assert: Kiểm tra không bị làm tròn hoặc mất micro-giây
          expect(retrieved, isNotNull);
          expect(retrieved!.millisecond, equals(123));
          expect(retrieved.microsecond, equals(456));
          expect(retrieved.isAtSameMomentAs(preciseTime), isTrue);
        },
      );

      test(
        'TC_ADV_SYNC_003: Giới hạn thời gian cực xa trong quá khứ và tương lai',
        () async {
          // 1. Arrange: Mốc thời gian bắt đầu kỷ nguyên và năm 9999
          final epochTime = DateTime.utc(1970, 1, 1, 0, 0, 0);
          final distantFuture = DateTime.utc(9999, 12, 31, 23, 59, 59);

          // 2. Act: Lưu vào SQLite
          await dataSource.setLastSyncedAt('epoch_key', epochTime);
          await dataSource.setLastSyncedAt('future_key', distantFuture);

          // 3. Assert: Đọc lại không bị tràn số
          final resEpoch = await dataSource.getLastSyncedAt('epoch_key');
          final resFuture = await dataSource.getLastSyncedAt('future_key');

          expect(resEpoch, isNotNull);
          expect(resEpoch!.isAtSameMomentAs(epochTime), isTrue);
          expect(resFuture, isNotNull);
          expect(resFuture!.isAtSameMomentAs(distantFuture), isTrue);
        },
      );

      test('TC_ADV_SYNC_004: Chuẩn hóa múi giờ dị biệt (+09:00 Tokyo, -05:00 New York, +14:00 Line Islands)', () async {
        // 1. Arrange: Ba chuỗi thời gian cùng thời điểm tuyệt đối (08:00 UTC) nhưng múi giờ khác nhau
        final tokyoTime = DateTime.parse('2026-10-25T17:00:00+09:00');
        final nyTime = DateTime.parse('2026-10-25T03:00:00-05:00');
        final pacificTime = DateTime.parse('2026-10-25T22:00:00+14:00');
        final expectedUtc = DateTime.utc(2026, 10, 25, 8, 0, 0);

        // 2. Act: Lưu vào các key khác nhau
        await dataSource.setLastSyncedAt('tokyo_key', tokyoTime);
        await dataSource.setLastSyncedAt('ny_key', nyTime);
        await dataSource.setLastSyncedAt('pacific_key', pacificTime);

        // 3. Assert: Khi đọc ra đều là UTC và bằng đúng 08:00:00 UTC
        final resTokyo = await dataSource.getLastSyncedAt('tokyo_key');
        final resNy = await dataSource.getLastSyncedAt('ny_key');
        final resPacific = await dataSource.getLastSyncedAt('pacific_key');

        expect(resTokyo!.isUtc, isTrue);
        expect(resTokyo.isAtSameMomentAs(expectedUtc), isTrue);

        expect(resNy!.isUtc, isTrue);
        expect(resNy.isAtSameMomentAs(expectedUtc), isTrue);

        expect(resPacific!.isUtc, isTrue);
        expect(resPacific.isAtSameMomentAs(expectedUtc), isTrue);
      });

      test('TC_ADV_SYNC_005: Đua lệnh ghi đồng thời 50 lần trên cùng 1 key (Race condition)', () async {
        // 1. Arrange: 50 lệnh ghi đồng thời vào cùng một entityKey với timestamp tăng dần
        const key = 'race_condition_key';
        final futures = List.generate(50, (i) {
          final timestamp = DateTime.utc(2026, 10, 25, 10, 0, i);
          return dataSource.setLastSyncedAt(key, timestamp);
        });

        // 2. Act: Thực thi đồng thời với Future.wait
        await Future.wait(futures);

        // 3. Assert: Không bị crash hoặc database locked; duy trì đúng 1 dòng duy nhất
        final rows = await db.query(
          AppDatabase.tableSyncMetadata,
          where: 'entity_key = ?',
          whereArgs: [key],
        );
        expect(rows.length, equals(1));

        final current = await dataSource.getLastSyncedAt(key);
        expect(current, isNotNull);
        expect(current!.isUtc, isTrue);
      });

      test('TC_ADV_SYNC_006: Ghi đồng thời tải cao trên 100 key phân biệt (High concurrency)', () async {
        // 1. Arrange: 100 entity key khác nhau
        final futures = List.generate(100, (i) {
          final key = 'concurrent_entity_$i';
          final timestamp = DateTime.utc(2026, 10, 25, 11, i ~/ 60, i % 60);
          return dataSource.setLastSyncedAt(key, timestamp);
        });

        // 2. Act: Ghi đồng loạt
        await Future.wait(futures);

        // 3. Assert: Tổng số bản ghi trong bảng phải chính xác bằng 100
        final count = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM ${AppDatabase.tableSyncMetadata}',
          ),
        );
        expect(count, equals(100));

        // Kiểm tra ngẫu nhiên 5 keys
        for (final index in [0, 25, 50, 75, 99]) {
          final key = 'concurrent_entity_$index';
          final res = await dataSource.getLastSyncedAt(key);
          final expected = DateTime.utc(
            2026,
            10,
            25,
            11,
            index ~/ 60,
            index % 60,
          );
          expect(res, isNotNull);
          expect(res!.isAtSameMomentAs(expected), isTrue);
        }
      });

      test('TC_ADV_SYNC_007: Gọi clearMetadata với key không tồn tại, key rỗng và SQL injection', () async {
        // 1. Arrange: Thêm 1 bản ghi hợp lệ
        await dataSource.setLastSyncedAt(
          'valid_key',
          DateTime.utc(2026, 10, 25, 8, 0, 0),
        );

        // 2. Act: Thử xóa với các key bất thường
        await dataSource.clearMetadata('key_does_not_exist_9999');
        await dataSource.clearMetadata('');
        await dataSource.clearMetadata("valid_key' OR '1'='1");
        await dataSource.clearMetadata(
          "valid_key; DROP TABLE local_sync_metadata; --",
        );

        // 3. Assert: Không có lỗi nào xảy ra và 'valid_key' ban đầu vẫn còn nguyên vẹn
        final validRecord = await dataSource.getLastSyncedAt('valid_key');
        expect(validRecord, isNotNull);
      });

      test('TC_ADV_SYNC_008: Gọi clearAll khi bảng trống hoặc gọi liên tiếp nhiều lần', () async {
        // 1. Act & Assert: Bảng đang trống, gọi clearAll không được ném lỗi
        await expectLater(dataSource.clearAll(), completes);

        // Gọi thêm 3 lần liên tiếp
        await expectLater(dataSource.clearAll(), completes);
        await expectLater(dataSource.clearAll(), completes);

        final rows = await db.query(AppDatabase.tableSyncMetadata);
        expect(rows, isEmpty);
      });

      test('TC_ADV_SYNC_009: Khả năng chống chịu khi CSDL chứa chuỗi thời gian bị hỏng (corrupted string)', () async {
        // 1. Arrange: Chèn trực tiếp chuỗi rác vào CSDL SQLite không qua API
        await db.rawInsert(
          'INSERT INTO ${AppDatabase.tableSyncMetadata} (entity_key, last_synced_at) VALUES (?, ?)',
          ['corrupted_text', 'this_is_not_a_valid_date_format'],
        );
        await db.rawInsert(
          'INSERT INTO ${AppDatabase.tableSyncMetadata} (entity_key, last_synced_at) VALUES (?, ?)',
          ['empty_string', ''],
        );
        await db.rawInsert(
          'INSERT INTO ${AppDatabase.tableSyncMetadata} (entity_key, last_synced_at) VALUES (?, ?)',
          ['broken_iso', '2026-XX-YYTZZ:ZZ:ZZZ'],
        );

        // 2. Act: Truy vấn qua dataSource.getLastSyncedAt
        final resCorrupted = await dataSource.getLastSyncedAt('corrupted_text');
        final resEmpty = await dataSource.getLastSyncedAt('empty_string');
        final resBrokenIso = await dataSource.getLastSyncedAt('broken_iso');

        // 3. Assert: API an toàn trả về null thay vì để crash ứng dụng
        expect(resCorrupted, isNull);
        expect(resEmpty, isNull);
        expect(resBrokenIso, isNull);
      });

      test('TC_ADV_SYNC_010: Khóa thực thể chứa ký tự đặc biệt, Unicode tiếng Việt và khoảng trắng', () async {
        // 1. Arrange: Chuẩn bị các entity_key phức tạp
        final specialKeys = [
          'bảng_kanban_dự_án_quốc_tế_#123',
          'spaces in key name',
          'board/cards:task-uuid-v4.1',
          '!@#\$%^&*()_+{}|:"<>?',
        ];
        final testTime = DateTime.utc(2026, 10, 25, 9, 30, 0);

        // 2. Act: Lưu và đọc lại từng key
        for (final k in specialKeys) {
          await dataSource.setLastSyncedAt(k, testTime);
          final res = await dataSource.getLastSyncedAt(k);
          expect(res, isNotNull);
          expect(res!.isAtSameMomentAs(testTime), isTrue);
        }

        // Xóa thử 1 key đặc biệt
        await dataSource.clearMetadata('bảng_kanban_dự_án_quốc_tế_#123');
        expect(
          await dataSource.getLastSyncedAt('bảng_kanban_dự_án_quốc_tế_#123'),
          isNull,
        );
        expect(
          await dataSource.getLastSyncedAt('spaces in key name'),
          isNotNull,
        );
      });
    });

    // =========================================================================
    // PHẦN 2: NetworkInfoService Edge Cases & Memory Leak Stress Testing
    // =========================================================================
    group('NetworkInfoService Adversarial Suite', () {
      late MockConnectivity mockConnectivity;
      late NetworkInfoService networkInfoService;

      setUp(() {
        mockConnectivity = MockConnectivity();
        networkInfoService = NetworkInfoService(connectivity: mockConnectivity);
      });

      test('TC_ADV_NET_001: Tổ hợp kết nối đa phần tử (none + wifi, vpn, bluetooth, other)', () async {
        // Trường hợp 1: Chỉ có bluetooth -> false (bluetooth không cấp internet cho app)
        when(() => mockConnectivity.checkConnectivity())
            .thenAnswer((_) async => [ConnectivityResult.bluetooth]);
        expect(await networkInfoService.isConnected, isFalse);

        // Trường hợp 2: Có bluetooth kết hợp wifi -> true
        when(() => mockConnectivity.checkConnectivity()).thenAnswer(
          (_) async => [ConnectivityResult.bluetooth, ConnectivityResult.wifi],
        );
        expect(await networkInfoService.isConnected, isTrue);

        // Trường hợp 3: Có bluetooth kết hợp mobile -> true
        when(() => mockConnectivity.checkConnectivity()).thenAnswer(
          (_) async => [
            ConnectivityResult.bluetooth,
            ConnectivityResult.mobile,
          ],
        );
        expect(await networkInfoService.isConnected, isTrue);

        // Trường hợp 4: Có bluetooth kết hợp none -> false
        when(() => mockConnectivity.checkConnectivity()).thenAnswer(
          (_) async => [ConnectivityResult.none, ConnectivityResult.bluetooth],
        );
        expect(await networkInfoService.isConnected, isFalse);

        // Trường hợp 5: Tổ hợp nhiều mạng có vpn và ethernet -> true
        when(() => mockConnectivity.checkConnectivity()).thenAnswer(
          (_) async => [ConnectivityResult.vpn, ConnectivityResult.ethernet],
        );
        expect(await networkInfoService.isConnected, isTrue);
      });

      test('TC_ADV_NET_002: Bắn luồng 1,000 sự kiện liên tục không gây rò rỉ bộ nhớ hoặc mất sự kiện', () async {
        // 1. Arrange: Chuẩn bị StreamController và phát 1,000 sự kiện luân phiên
        final controller = StreamController<List<ConnectivityResult>>();
        when(() => mockConnectivity.onConnectivityChanged)
            .thenAnswer((_) => controller.stream);

        final receivedEvents = <bool>[];
        final completer = Completer<void>();

        // 2. Act: Lắng nghe stream
        final subscription = networkInfoService.onConnectivityChanged.listen((
          state,
        ) {
          receivedEvents.add(state);
          if (receivedEvents.length == 1000) {
            completer.complete();
          }
        });

        // Phát 1,000 sự kiện
        for (var i = 0; i < 1000; i++) {
          final isOnline = i.isEven;
          controller.add(
            isOnline ? [ConnectivityResult.wifi] : [ConnectivityResult.none],
          );
        }

        // Đợi nhận đủ 1,000 sự kiện
        await completer.future.timeout(const Duration(seconds: 5));

        // 3. Assert: Nhận đủ 1,000 sự kiện chính xác luân phiên
        expect(receivedEvents.length, equals(1000));
        expect(receivedEvents.first, isTrue); // 0 is even -> wifi -> true
        expect(receivedEvents[1], isFalse); // 1 is odd -> none -> false
        expect(receivedEvents.last, isFalse); // 999 is odd -> none -> false

        await subscription.cancel();
        await controller.close();
      });

      test('TC_ADV_NET_003: Đăng ký đa luồng đồng thời (10 subscribers) và hủy an toàn', () async {
        // 1. Arrange: Tạo stream controller
        final controller =
            StreamController<List<ConnectivityResult>>.broadcast();
        when(() => mockConnectivity.onConnectivityChanged)
            .thenAnswer((_) => controller.stream);

        // 2. Act: Tạo 10 subscriptions cùng lúc
        final subCount = 10;
        final counts = List.filled(subCount, 0);
        final subscriptions = <StreamSubscription<bool>>[];

        for (var i = 0; i < subCount; i++) {
          final index = i;
          final sub = networkInfoService.onConnectivityChanged.listen((state) {
            counts[index]++;
          });
          subscriptions.add(sub);
        }

        // Phát 5 sự kiện
        controller.add([ConnectivityResult.wifi]);
        controller.add([ConnectivityResult.none]);
        controller.add([ConnectivityResult.mobile]);
        controller.add([ConnectivityResult.ethernet]);
        controller.add([ConnectivityResult.none]);

        await Future<void>.delayed(Duration.zero);

        // Tất cả 10 listeners đều phải nhận đủ 5 sự kiện
        for (var i = 0; i < subCount; i++) {
          expect(counts[i], equals(5));
        }

        // Hủy 5 subscription đầu tiên
        for (var i = 0; i < 5; i++) {
          await subscriptions[i].cancel();
        }

        // Phát thêm 2 sự kiện nữa
        controller.add([ConnectivityResult.wifi]);
        controller.add([ConnectivityResult.vpn]);

        await Future<void>.delayed(Duration.zero);

        // 5 listeners đã hủy không nhận thêm (vẫn 5)
        for (var i = 0; i < 5; i++) {
          expect(counts[i], equals(5));
        }
        // 5 listeners còn lại nhận tiếp thành 7
        for (var i = 5; i < 10; i++) {
          expect(counts[i], equals(7));
        }

        // Hủy toàn bộ phần còn lại
        for (var i = 5; i < 10; i++) {
          await subscriptions[i].cancel();
        }
        await controller.close();
      });

      test('TC_ADV_NET_004: Mô phỏng mạng chập chờn liên tục (Network Flapping) 100 lần', () async {
        // 1. Arrange: Giả lập mạng chập chờn
        final controller = StreamController<List<ConnectivityResult>>();
        when(() => mockConnectivity.onConnectivityChanged)
            .thenAnswer((_) => controller.stream);

        var transitions = 0;
        bool? lastKnownState;

        final sub = networkInfoService.onConnectivityChanged.listen((state) {
          transitions++;
          lastKnownState = state;
        });

        // 2. Act: Bắn 100 lần luân phiên wifi -> none
        for (var i = 0; i < 100; i++) {
          if (i % 2 == 0) {
            controller.add([ConnectivityResult.wifi]);
          } else {
            controller.add([ConnectivityResult.none]);
          }
        }

        await Future<void>.delayed(Duration.zero);

        // 3. Assert: Ghi nhận đủ 100 lần chuyển đổi và trạng thái cuối cùng là false (99 là odd -> none)
        expect(transitions, equals(100));
        expect(lastKnownState, isFalse);

        await sub.cancel();
        await controller.close();
      });
    });
  });
}
