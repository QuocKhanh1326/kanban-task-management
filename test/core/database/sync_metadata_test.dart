import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';

void main() {
  // Khởi tạo công cụ SQLite FFI cho môi trường kiểm thử tự động không cần thiết bị thật
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;
  late SyncMetadataLocalDataSource dataSource;

  setUp(() async {
    // Mở cơ sở dữ liệu in-memory độc lập cho từng kịch bản kiểm thử nhằm chống ô nhiễm dữ liệu chéo
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
    dataSource = SyncMetadataLocalDataSource(database: db);
  });

  tearDown(() async {
    // Đóng và giải phóng tài nguyên cơ sở dữ liệu sau mỗi ca kiểm thử
    await AppDatabase.instance.close();
  });

  group('Kiểm thử Nguồn Dữ Liệu Metadata Đồng Bộ (TC_SYNC_META_001 -> TC_SYNC_META_008)', () {
    test('TC_SYNC_META_001: Đọc metadata của thực thể chưa từng đồng bộ trả về null', () async {
      // 1. Arrange: Chuẩn bị entity_key chưa từng tồn tại
      const entityKey = 'boards_not_exist';

      // 2. Act: Truy vấn mốc thời gian đồng bộ
      final result = await dataSource.getLastSyncedAt(entityKey);

      // 3. Assert: Kết quả phải là null
      expect(result, isNull);
    });

    test('TC_SYNC_META_002: Lưu mốc thời gian UTC và đọc lại khớp chính xác giá trị thời gian', () async {
      // 1. Arrange: Chuẩn bị mốc thời gian UTC
      const entityKey = 'boards';
      final syncTime = DateTime.utc(2026, 10, 25, 8, 30, 0);

      // 2. Act: Ghi mốc thời gian và đọc lại từ CSDL
      await dataSource.setLastSyncedAt(entityKey, syncTime);
      final retrieved = await dataSource.getLastSyncedAt(entityKey);

      // 3. Assert: Mốc thời gian đọc về không rỗng và khớp thời điểm UTC
      expect(retrieved, isNotNull);
      expect(retrieved!.isAtSameMomentAs(syncTime), isTrue);
      expect(retrieved.isUtc, isTrue);
    });

    test('TC_SYNC_META_003: Cập nhật đè (replace) khi cùng một entity_key đồng bộ lần tiếp theo, không sinh bản ghi trùng', () async {
      // 1. Arrange: Ghi mốc thời gian lần đầu
      const entityKey = 'board_cards_board_001';
      final time1 = DateTime.utc(2026, 10, 25, 8, 0, 0);
      final time2 = DateTime.utc(2026, 10, 25, 9, 15, 30);

      await dataSource.setLastSyncedAt(entityKey, time1);

      // 2. Act: Ghi đè mốc thời gian mới cho cùng một entity_key
      await dataSource.setLastSyncedAt(entityKey, time2);
      final retrieved = await dataSource.getLastSyncedAt(entityKey);

      // 3. Assert: Kiểm tra mốc mới và xác nhận bảng chỉ chứa duy nhất 1 bản ghi cho entity này
      expect(retrieved, isNotNull);
      expect(retrieved!.isAtSameMomentAs(time2), isTrue);

      final countRows = await db.query(
        AppDatabase.tableSyncMetadata,
        where: 'entity_key = ?',
        whereArgs: [entityKey],
      );
      expect(countRows.length, equals(1));
    });

    test('TC_SYNC_META_004: Xóa mốc thời gian của một entity cụ thể qua clearMetadata, các entity khác còn nguyên', () async {
      // 1. Arrange: Thêm 3 mốc thời gian cho 3 entity khác nhau
      await dataSource.setLastSyncedAt(
        'boards',
        DateTime.utc(2026, 10, 25, 8, 0, 0),
      );
      await dataSource.setLastSyncedAt(
        'columns_b1',
        DateTime.utc(2026, 10, 25, 8, 5, 0),
      );
      await dataSource.setLastSyncedAt(
        'cards_b1',
        DateTime.utc(2026, 10, 25, 8, 10, 0),
      );

      // 2. Act: Chỉ xóa metadata của 'columns_b1'
      await dataSource.clearMetadata('columns_b1');

      // 3. Assert: 'columns_b1' bị xóa (null), hai entity còn lại vẫn nguyên vẹn
      expect(await dataSource.getLastSyncedAt('columns_b1'), isNull);
      expect(await dataSource.getLastSyncedAt('boards'), isNotNull);
      expect(await dataSource.getLastSyncedAt('cards_b1'), isNotNull);
    });

    test('TC_SYNC_META_005: Dọn sạch toàn bộ metadata qua clearAll, kiểm chứng bảng trống hoàn toàn', () async {
      // 1. Arrange: Thêm nhiều bản ghi metadata
      await dataSource.setLastSyncedAt(
        'entity_1',
        DateTime.utc(2026, 10, 25, 7, 0, 0),
      );
      await dataSource.setLastSyncedAt(
        'entity_2',
        DateTime.utc(2026, 10, 25, 7, 30, 0),
      );
      await dataSource.setLastSyncedAt(
        'entity_3',
        DateTime.utc(2026, 10, 25, 8, 0, 0),
      );

      // 2. Act: Thực hiện dọn dẹp sạch toàn bộ bảng
      await dataSource.clearAll();

      // 3. Assert: Toàn bộ entity trả về null và tổng số bản ghi trong bảng là 0
      expect(await dataSource.getLastSyncedAt('entity_1'), isNull);
      expect(await dataSource.getLastSyncedAt('entity_2'), isNull);
      expect(await dataSource.getLastSyncedAt('entity_3'), isNull);

      final allRows = await db.query(AppDatabase.tableSyncMetadata);
      expect(allRows, isEmpty);
    });

    test('TC_SYNC_META_006: Đảm bảo tính độc lập dữ liệu giữa các thực thể khác nhau', () async {
      // 1. Arrange: Khởi tạo 2 mốc thời gian cho 2 bảng Kanban khác nhau
      const keyBoard1 = 'board_cards_uuid_001';
      const keyBoard2 = 'board_cards_uuid_002';

      final timeBoard1 = DateTime.utc(2026, 10, 25, 10, 0, 0);
      final timeBoard2 = DateTime.utc(2026, 10, 25, 11, 0, 0);

      // 2. Act: Lưu riêng biệt từng mốc thời gian
      await dataSource.setLastSyncedAt(keyBoard1, timeBoard1);
      await dataSource.setLastSyncedAt(keyBoard2, timeBoard2);

      // 3. Assert: Dữ liệu của 2 thực thể không bị lẫn lộn
      final read1 = await dataSource.getLastSyncedAt(keyBoard1);
      final read2 = await dataSource.getLastSyncedAt(keyBoard2);

      expect(read1!.isAtSameMomentAs(timeBoard1), isTrue);
      expect(read2!.isAtSameMomentAs(timeBoard2), isTrue);
      expect(read1.isAtSameMomentAs(read2), isFalse);
    });

    test('TC_SYNC_META_007: Tự động chuẩn hóa thời gian địa phương (local timezone) sang UTC khi lưu trữ', () async {
      // 1. Arrange: Chuẩn bị thời gian không phải UTC (local DateTime)
      const entityKey = 'local_timezone_entity';
      final localTime = DateTime(2026, 10, 25, 15, 30, 0);

      // 2. Act: Lưu vào cơ sở dữ liệu
      await dataSource.setLastSyncedAt(entityKey, localTime);
      final retrieved = await dataSource.getLastSyncedAt(entityKey);

      // 3. Assert: Giá trị lấy ra được chuẩn hóa UTC và trùng khớp thời điểm tuyệt đối
      expect(retrieved, isNotNull);
      expect(retrieved!.isUtc, isTrue);
      expect(retrieved.isAtSameMomentAs(localTime.toUtc()), isTrue);
    });

    test('TC_SYNC_META_008: Khởi tạo với AppDatabase mặc định khi không truyền tham số database', () async {
      // 1. Arrange: Khởi tạo instance không truyền tham số (dùng AppDatabase.instance)
      final defaultDataSource = SyncMetadataLocalDataSource();

      // 2. Act: Thực thi thao tác đọc ghi trên AppDatabase đang mở
      await defaultDataSource.setLastSyncedAt(
        'default_app_db_key',
        DateTime.utc(2026, 10, 25, 12, 0, 0),
      );
      final retrieved = await defaultDataSource.getLastSyncedAt(
        'default_app_db_key',
      );

      // 3. Assert: Thao tác đọc ghi thành công trên CSDL hiện tại
      expect(retrieved, isNotNull);
      expect(
        retrieved!.isAtSameMomentAs(DateTime.utc(2026, 10, 25, 12, 0, 0)),
        isTrue,
      );
    });
  });
}
