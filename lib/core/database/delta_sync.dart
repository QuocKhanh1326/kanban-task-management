import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_database.dart';

int _localRevision = 0;
final _readVersions = <String, int>{};

void invalidateRemoteReads() {
  _localRevision++;
}

/// Loại phản hồi cũ sau ghi/ACK hoặc sau một lượt tải mới cùng phạm vi.
/// Lượt đối soát nền có thể theo dõi phiên bản hiện hành mà không hủy lượt tải của màn hình.
bool Function() beginRemoteRead(String scope, {bool supersede = true}) {
  final key = '${AppDatabase.instance.accountId}:$scope';
  final previous = _readVersions[key] ?? 0;
  final version = supersede ? previous + 1 : previous;
  if (supersede) _readVersions[key] = version;
  final revision = _localRevision;
  return () =>
      (_readVersions[key] ?? 0) == version && _localRevision == revision;
}

/// Tải đủ danh sách theo định danh trước khi đối soát các dòng đã bị xóa.
Future<List<Map<String, dynamic>>> fetchSnapshotRows(
  PostgrestFilterBuilder<List<Map<String, dynamic>>> Function() query,
) async {
  final account = AppDatabase.instance.accountId;
  final rows = <Map<String, dynamic>>[];
  String? cursor;
  while (true) {
    AppDatabase.checkSession();
    AppDatabase.ensureAccount(account);
    final request = cursor == null ? query() : query().gt('id', cursor);
    final page = await request
        .order('id', ascending: true)
        .limit(500)
        .timeout(const Duration(seconds: 20));
    AppDatabase.checkSession();
    AppDatabase.ensureAccount(account);
    if (page.isEmpty) return rows;
    final next = page.last['id'] as String?;
    if (next == null || (cursor != null && next.compareTo(cursor) <= 0)) {
      throw const FormatException(
        'Ảnh chụp máy chủ không tiến sang trang mới.',
      );
    }
    rows.addAll(page);
    // Tiếp tục đến trang rỗng, kể cả khi giới hạn máy chủ thấp hơn 500.
    cursor = next;
  }
}

/// Phân trang theo thời gian và định danh để không bỏ dòng trùng mốc thời gian.
Future<List<Map<String, dynamic>>> fetchDeltaRows(
  PostgrestFilterBuilder<List<Map<String, dynamic>>> Function() query, {
  DateTime? lastSyncedAt,
  int pageSize = 500,
}) async {
  final account = AppDatabase.instance.accountId;
  final rows = <Map<String, dynamic>>[];
  Map<String, dynamic>? cursor;
  while (true) {
    AppDatabase.ensureAccount(account);
    var request = query();
    if (lastSyncedAt != null) {
      request = request.gt(
        'updated_at',
        lastSyncedAt.toUtc().toIso8601String(),
      );
    }
    if (cursor != null) {
      final time = cursor['updated_at'];
      final id = cursor['id'];
      if (time == null || id == null) {
        throw const FormatException(
          'Thiếu mốc phân trang của dữ liệu máy chủ.',
        );
      }
      request = request.or(
        'updated_at.gt.$time,and(updated_at.eq.$time,id.gt.$id)',
      );
    }
    final page = await request
        .order('updated_at', ascending: true)
        .order('id', ascending: true)
        .limit(pageSize)
        .timeout(const Duration(seconds: 20));
    AppDatabase.ensureAccount(account);
    rows.addAll(page);
    if (page.isEmpty) return rows;
    final next = page.last;
    if (cursor != null &&
        next['id'] == cursor['id'] &&
        next['updated_at'] == cursor['updated_at']) {
      throw const FormatException('Máy chủ không tiến sang trang dữ liệu mới.');
    }
    cursor = next;
  }
}

/// Phát cache trước, sau đó phát kết quả làm mới khi có thay đổi.
Stream<List<T>> cacheFirst<T>(
  Future<List<T>> Function() read,
  Future<List<T>> Function() refresh,
) async* {
  final account = AppDatabase.instance.accountId;
  final cached = await read();
  AppDatabase.ensureAccount(account);
  if (cached.isNotEmpty) yield cached;
  try {
    final fresh = await refresh();
    AppDatabase.ensureAccount(account);
    if (cached.isEmpty || !listEquals(cached, fresh)) yield fresh;
  } catch (_) {
    AppDatabase.ensureAccount(account);
    if (cached.isEmpty) rethrow;
  }
}
