import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';

class MockConnectivity extends Mock implements Connectivity {}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Thực nghiệm Hiệu Năng & Ứng Suất: SyncMetadataLocalDataSource', () {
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

    test('STRESS_SYNC_001: Ghi 100 entity keys liên tiếp và đo lường độ trễ truy vấn (< 5ms SLA)', () async {
      // 1. Arrange: Chuẩn bị 100 entity keys độc lập
      const count = 100;
      final timestamps = List.generate(
        count,
        (i) => DateTime.utc(2026, 10, 25, 8, 0, 0).add(Duration(seconds: i)),
      );

      // 2. Act: Ghi 100 entity keys liên tiếp và đo thời gian ghi
      final writeStopwatch = Stopwatch()..start();
      for (var i = 0; i < count; i++) {
        await dataSource.setLastSyncedAt('entity_stress_key_$i', timestamps[i]);
      }
      writeStopwatch.stop();

      final totalWriteMs = writeStopwatch.elapsedMilliseconds;
      final avgWriteMs = totalWriteMs / count;

      // Thực hiện 1 lượt đọc khởi động (warmup) để loại trừ độ trễ khởi tạo JIT của isolate
      await dataSource.getLastSyncedAt('entity_stress_key_0');

      // 3. Act & Assert: Truy vấn 100 entity keys và đo độ trễ từng truy vấn
      final queryLatenciesMicroseconds = <int>[];

      for (var i = 0; i < count; i++) {
        final queryStopwatch = Stopwatch()..start();
        final result = await dataSource.getLastSyncedAt('entity_stress_key_$i');
        queryStopwatch.stop();

        queryLatenciesMicroseconds.add(queryStopwatch.elapsedMicroseconds);

        expect(result, isNotNull);
        expect(result!.isAtSameMomentAs(timestamps[i]), isTrue);
      }

      // Sắp xếp để tính toán percentile
      queryLatenciesMicroseconds.sort();
      final maxLatencyMs = queryLatenciesMicroseconds.last / 1000.0;
      final avgLatencyMs =
          (queryLatenciesMicroseconds.reduce((a, b) => a + b) / count) / 1000.0;
      final p95LatencyMs =
          queryLatenciesMicroseconds[(count * 0.95).floor()] / 1000.0;
      final p99LatencyMs =
          queryLatenciesMicroseconds[(count * 0.99).floor()] / 1000.0;

      // In số liệu kiểm nghiệm thực tế phục vụ báo cáo handoff
      // ignore: avoid_print
      print(
        'STRESS_SYNC_001 Metrics: Total writes: $count | '
        'Total write time: ${totalWriteMs}ms (avg: ${avgWriteMs.toStringAsFixed(3)}ms/write) | '
        'Query Latency: avg=${avgLatencyMs.toStringAsFixed(3)}ms, '
        'p95=${p95LatencyMs.toStringAsFixed(3)}ms, '
        'p99=${p99LatencyMs.toStringAsFixed(3)}ms, '
        'max=${maxLatencyMs.toStringAsFixed(3)}ms',
      );

      // Kiểm chứng SLA nghiêm ngặt: Độ trễ truy vấn in-memory db phải dưới 5.0ms
      expect(
        p95LatencyMs,
        lessThan(5.0),
        reason: 'Độ trễ truy vấn P95 phải nhỏ hơn 5ms trên in-memory SQLite',
      );
      expect(
        avgLatencyMs,
        lessThan(2.0),
        reason: 'Độ trễ trung bình phải nhỏ hơn 2ms trên in-memory SQLite (thực tế < 0.5ms)',
      );
    });

    test('STRESS_SYNC_002: Ghi đè 100 lần liên tiếp trên cùng 1 entity_key (Compaction/Replace Stress)', () async {
      // 1. Arrange: 1 key duy nhất
      const key = 'hot_spot_entity_key';
      const iterations = 100;

      // 2. Act: Ghi đè liên tục
      final sw = Stopwatch()..start();
      for (var i = 0; i < iterations; i++) {
        await dataSource.setLastSyncedAt(
          key,
          DateTime.utc(2026, 10, 25, 0, 0, i),
        );
      }
      sw.stop();

      // 3. Assert: Bảng chỉ có đúng 1 bản ghi cho key này
      final rows = await db.query(
        AppDatabase.tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: [key],
      );
      expect(rows.length, equals(1));

      // Lần đọc cuối cùng phải khớp với giá trị cuối cùng
      final latest = await dataSource.getLastSyncedAt(key);
      expect(
        latest!.isAtSameMomentAs(
          DateTime.utc(2026, 10, 25, 0, 0, iterations - 1),
        ),
        isTrue,
      );
    });

    test('STRESS_SYNC_003: Phục hồi khi dữ liệu trong SQLite bị lỗi format (corrupt date)', () async {
      // 1. Arrange: Can thiệp trực tiếp chèn chuỗi không phải ngày ISO vào cột last_synced_at
      await db.insert(AppDatabase.tableSyncMetadata, {
        'entity_key': 'corrupted_timestamp_key',
        'last_synced_at': 'NOT_A_VALID_DATE_STRING',
      });

      // 2. Act: Đọc qua dataSource
      final result = await dataSource.getLastSyncedAt(
        'corrupted_timestamp_key',
      );

      // 3. Assert: Không được crash, trả về null an toàn (graceful fallback)
      expect(result, isNull);
    });

    test('STRESS_SYNC_004: Xử lý chuỗi entity_key đặc biệt (SQL injection, unicode, ký tự điều khiển)', () async {
      final trickyKeys = [
        "entity'; DROP TABLE local_sync_metadata; --",
        'boards/col-123#sub\$456@xyz',
        'Bảng Công Việc Tuần 10 - Tiếng Việt Có Dấu',
        'key with spaces and tabs \t \n',
        '', // key rỗng
      ];

      for (final key in trickyKeys) {
        final time = DateTime.utc(2026, 10, 25, 12, 0, 0);
        await dataSource.setLastSyncedAt(key, time);

        final retrieved = await dataSource.getLastSyncedAt(key);
        expect(retrieved, isNotNull, reason: 'Key "$key" phải lưu và đọc được');
        expect(retrieved!.isAtSameMomentAs(time), isTrue);

        await dataSource.clearMetadata(key);
        expect(await dataSource.getLastSyncedAt(key), isNull);
      }

      // Xác nhận bảng vẫn còn nguyên sau kịch bản SQL injection
      final checkTable = await db.query(AppDatabase.tableSyncMetadata);
      expect(checkTable, isEmpty);
    });

    test(
      'STRESS_SYNC_005: Khởi tạo với database: null và fallback AppDatabase',
      () async {
        // 1. Arrange: Đảm bảo AppDatabase.instance đã mở
        final fallbackSource = SyncMetadataLocalDataSource(
          database: null,
          appDatabase: AppDatabase.instance,
        );

        // 2. Act: Ghi và đọc
        const key = 'fallback_db_key';
        final now = DateTime.utc(2026, 10, 25, 14, 0, 0);
        await fallbackSource.setLastSyncedAt(key, now);

        final retrieved = await fallbackSource.getLastSyncedAt(key);

        // 3. Assert
        expect(retrieved, isNotNull);
        expect(retrieved!.isAtSameMomentAs(now), isTrue);
      },
    );

    test('STRESS_SYNC_006: Tự động kết nối lại khi cơ sở dữ liệu bị đóng trước đó (Reconnection Lifecycle)', () async {
      // 1. Arrange: Khởi tạo với AppDatabase
      final autoReconnectSource = SyncMetadataLocalDataSource(
        database: null,
        appDatabase: AppDatabase.instance,
      );

      // 2. Act: Đóng AppDatabase.instance
      await AppDatabase.instance.close();

      // 3. Act: Tiếp tục gọi hàm trên dataSource -> AppDatabase.instance.database tự động mở lại
      const key = 'reconnect_key';
      final syncTime = DateTime.utc(2026, 10, 25, 15, 0, 0);
      await autoReconnectSource.setLastSyncedAt(key, syncTime);

      final retrieved = await autoReconnectSource.getLastSyncedAt(key);

      // 4. Assert: Thao tác thành công, không gặp lỗi database closed
      expect(retrieved, isNotNull);
      expect(retrieved!.isAtSameMomentAs(syncTime), isTrue);
    });

    test('STRESS_SYNC_007: 500 concurrent writes qua Future.wait (Không bị lock hay crash)', () async {
      // 1. Arrange: Chuẩn bị 500 thao tác ghi đồng thời
      const count = 500;
      final futures = List.generate(count, (i) {
        return dataSource.setLastSyncedAt(
          'concurrent_key_$i',
          DateTime.utc(2026, 10, 25, 0, 0, i % 60),
        );
      });

      // 2. Act: Thực thi đồng thời 500 tác vụ ghi
      final sw = Stopwatch()..start();
      await Future.wait(futures);
      sw.stop();

      // 3. Assert: Toàn bộ 500 bản ghi phải tồn tại trong CSDL
      final totalRows = await db.query(AppDatabase.tableSyncMetadata);
      expect(totalRows.length, equals(count));
      // ignore: avoid_print
      print(
        'STRESS_SYNC_007 Metrics: 500 concurrent writes completed in ${sw.elapsedMilliseconds}ms '
        '(avg: ${(sw.elapsedMilliseconds / count).toStringAsFixed(3)}ms/op)',
      );
    });

    test('STRESS_SYNC_008: 200 thao tác hỗn hợp đọc/ghi xen kẽ đồng thời (Interleaved Read/Write)', () async {
      const count = 100;
      // Khởi tạo trước 100 key
      for (var i = 0; i < count; i++) {
        await dataSource.setLastSyncedAt(
          'interleaved_key_$i',
          DateTime.utc(2026, 10, 25, 1, 0, 0),
        );
      }

      // Vừa đọc vừa ghi đè xen kẽ đồng thời
      final operations = <Future<dynamic>>[];
      for (var i = 0; i < count; i++) {
        operations.add(
          dataSource.setLastSyncedAt(
            'interleaved_key_$i',
            DateTime.utc(2026, 10, 25, 2, 0, 0),
          ),
        );
        operations.add(dataSource.getLastSyncedAt('interleaved_key_$i'));
      }

      await Future.wait(operations);

      // Xác minh sau khi hoàn tất, tất cả đều đã cập nhật mốc mới
      for (var i = 0; i < count; i++) {
        final val = await dataSource.getLastSyncedAt('interleaved_key_$i');
        expect(val, isNotNull);
        expect(
          val!.isAtSameMomentAs(DateTime.utc(2026, 10, 25, 2, 0, 0)),
          isTrue,
        );
      }
    });
  });

  group('Thực nghiệm Vòng Đời & Quản Trị Tài Nguyên: NetworkInfoService', () {
    late MockConnectivity mockConnectivity;
    late NetworkInfoService networkInfoService;

    setUp(() {
      mockConnectivity = MockConnectivity();
      networkInfoService = NetworkInfoService(connectivity: mockConnectivity);
    });

    test('STRESS_NET_001: Lặp 1000 lần subscribe và cancel liên tục (Churn stress test chống rò rỉ)', () async {
      // 1. Arrange: StreamController giả lập stream mạng
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      when(() => mockConnectivity.onConnectivityChanged)
          .thenAnswer((_) => controller.stream);

      // 2. Act: Thực hiện subscribe và cancel 1000 lần liên tục
      final sw = Stopwatch()..start();
      for (var i = 0; i < 1000; i++) {
        final subscription = networkInfoService.onConnectivityChanged.listen(
          (_) {},
        );
        await subscription.cancel();
      }
      sw.stop();

      // 3. Assert: Không có unhandled exception hoặc crash
      expect(sw.elapsedMilliseconds, lessThan(3000));
      await controller.close();
    });

    test('STRESS_NET_002: Đa đăng ký (Multi-subscriber isolation): Hủy 1 subscriber không ảnh hưởng các subscriber khác', () async {
      // 1. Arrange: Tạo broadcast stream
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      when(() => mockConnectivity.onConnectivityChanged)
          .thenAnswer((_) => controller.stream);

      final events1 = <bool>[];
      final events2 = <bool>[];
      final events3 = <bool>[];

      final sub1 = networkInfoService.onConnectivityChanged.listen(events1.add);
      final sub2 = networkInfoService.onConnectivityChanged.listen(events2.add);
      final sub3 = networkInfoService.onConnectivityChanged.listen(events3.add);

      // 2. Act: Phát đợt 1
      controller.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(Duration.zero);

      expect(events1, equals([true]));
      expect(events2, equals([true]));
      expect(events3, equals([true]));

      // Hủy subscriber 2
      await sub2.cancel();

      // Phát đợt 2: Mất mạng
      controller.add([ConnectivityResult.none]);
      await Future<void>.delayed(Duration.zero);

      // 3. Assert: sub1 và sub3 tiếp tục nhận, sub2 dừng ở [true]
      expect(events1, equals([true, false]));
      expect(events2, equals([true])); // Đã hủy nên không nhận thêm
      expect(events3, equals([true, false]));

      // Dọn dẹp
      await sub1.cancel();
      await sub3.cancel();
      await controller.close();
    });

    test(
      'STRESS_NET_003: Cơ chế Pause và Resume luồng phát biến động mạng',
      () async {
        // 1. Arrange: Tạo stream controller
        final controller =
            StreamController<List<ConnectivityResult>>.broadcast();
        when(() => mockConnectivity.onConnectivityChanged)
            .thenAnswer((_) => controller.stream);

        final receivedEvents = <bool>[];
        final sub = networkInfoService.onConnectivityChanged.listen(
          receivedEvents.add,
        );

        // 2. Act: Pause subscription
        sub.pause();
        controller.add([ConnectivityResult.wifi]);
        controller.add([ConnectivityResult.mobile]);
        await Future<void>.delayed(Duration.zero);

        // Chưa nhận khi đang pause
        expect(receivedEvents, isEmpty);

        // Resume
        sub.resume();
        await Future<void>.delayed(Duration.zero);

        // Đã nhận đầy đủ các sự kiện đệm
        expect(receivedEvents, equals([true, true]));

        await sub.cancel();
        await controller.close();
      },
    );

    test('STRESS_NET_004: Xử lý ngoại lệ từ Stream nguồn (Error propagation) an toàn không crash ứng dụng', () async {
      // 1. Arrange: Tạo stream phát sinh lỗi ngoại lệ
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      when(() => mockConnectivity.onConnectivityChanged)
          .thenAnswer((_) => controller.stream);

      Object? capturedError;
      final sub = networkInfoService.onConnectivityChanged.listen(
        (_) {},
        onError: (error) {
          capturedError = error;
        },
      );

      // 2. Act: Bắn lỗi ngoại lệ từ tầng connectivity
      controller.addError(Exception('Lỗi socket mạng ngầm'));
      await Future<void>.delayed(Duration.zero);

      // 3. Assert: Ngoại lệ được chuyển tiếp an toàn tới onError của listener
      expect(capturedError, isNotNull);
      expect(capturedError.toString(), contains('Lỗi socket mạng ngầm'));

      await sub.cancel();
      await controller.close();
    });

    test('STRESS_NET_005: Kiểm tra toàn diện tất cả các loại ConnectivityResult đơn lẻ và tổ hợp', () async {
      final testCases = <List<ConnectivityResult>, bool>{
        // Các loại có mạng
        [ConnectivityResult.wifi]: true,
        [ConnectivityResult.mobile]: true,
        [ConnectivityResult.ethernet]: true,
        [ConnectivityResult.vpn]: true,
        [ConnectivityResult.other]: true,

        // Các loại không có mạng hoặc không hỗ trợ kết nối Internet
        [ConnectivityResult.none]: false,
        [ConnectivityResult.bluetooth]: false,
        []: false,

        // Các tổ hợp giao thoa
        [ConnectivityResult.bluetooth, ConnectivityResult.none]: false,
        [ConnectivityResult.bluetooth, ConnectivityResult.wifi]: true,
        [ConnectivityResult.none, ConnectivityResult.vpn]: true,
        [ConnectivityResult.mobile, ConnectivityResult.other]: true,
      };

      for (final entry in testCases.entries) {
        when(() => mockConnectivity.checkConnectivity())
            .thenAnswer((_) async => entry.key);

        final result = await networkInfoService.isConnected;
        expect(
          result,
          equals(entry.value),
          reason: 'Tổ hợp ${entry.key} phải trả về ${entry.value}',
        );
      }
    });

    test('STRESS_NET_006: Bơm 2,000 sự kiện biến động mạng liên tục vào luồng broadcast (High-throughput stress)', () async {
      // 1. Arrange: Tạo stream controller broadcast
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      when(() => mockConnectivity.onConnectivityChanged)
          .thenAnswer((_) => controller.stream);

      var receivedCount1 = 0;
      var receivedCount2 = 0;

      final sub1 = networkInfoService.onConnectivityChanged.listen(
        (_) => receivedCount1++,
      );
      final sub2 = networkInfoService.onConnectivityChanged.listen(
        (_) => receivedCount2++,
      );

      // 2. Act: Bơm 2000 sự kiện xen kẽ wifi / none
      const totalEvents = 2000;
      final sw = Stopwatch()..start();
      for (var i = 0; i < totalEvents; i++) {
        controller.add(
          i.isEven ? [ConnectivityResult.wifi] : [ConnectivityResult.none],
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
      sw.stop();

      // 3. Assert: Cả 2 subscribers đều nhận trọn vẹn 2000 sự kiện, không bị nghẽn
      expect(receivedCount1, equals(totalEvents));
      expect(receivedCount2, equals(totalEvents));
      // ignore: avoid_print
      print(
        'STRESS_NET_006 Metrics: Pumped $totalEvents events across 2 subscribers in ${sw.elapsedMilliseconds}ms '
        '(avg: ${(sw.elapsedMilliseconds / totalEvents).toStringAsFixed(3)}ms/event)',
      );

      await sub1.cancel();
      await sub2.cancel();
      await controller.close();
    });
  });
}
