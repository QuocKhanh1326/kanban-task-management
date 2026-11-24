import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/models/user_profile_model.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';

class _Remote extends Mock implements AuthRemoteDataSource {}

class _Network extends Mock implements NetworkInfoService {}

void main() {
  late Database db;
  late _Remote remote;
  late _Network network;
  late AuthLocalDataSource local;
  String? account;
  final profile = UserProfileModel(
    id: 'me',
    email: 'me@example.test',
    fullName: 'Tên đã cập nhật',
    avatarUrl: 'avatars/me/photo',
    bio: 'Tiểu sử đã lưu',
    createdAt: DateTime(2026, 9, 1),
    updatedAt: DateTime(2026, 11, 6),
  );
  User user(String id) => User.fromJson({
    'id': id,
    'email': '$id@example.test',
    'app_metadata': <String, dynamic>{},
    'user_metadata': {
      'full_name': 'Tên Google cũ',
      'avatar_url': 'https://example.test/old',
    },
    'aud': 'authenticated',
    'created_at': '2026-09-01T00:00:00Z',
  })!;
  AuthRepositoryImpl repository() => AuthRepositoryImpl(
    remoteDataSource: remote,
    localDataSource: local,
    networkInfo: network,
  );
  setUp(() async {
    sqfliteFfiInit();
    db = await AppDatabase.instance.openAppDatabase(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfi,
    );
    account = 'me';
    AppDatabase.instance.accountIdProvider = () => account;
    remote = _Remote();
    network = _Network();
    when(remote.getCurrentUser)
        .thenAnswer((_) => account == null ? null : user(account!));
    when(() => network.isConnected).thenAnswer((_) async => true);
    local = AuthLocalDataSource(database: db, currentAccountId: () => account);
  });
  tearDown(() async {
    AppDatabase.instance.accountIdProvider = null;
    await AppDatabase.instance.close();
  });
  test('Khởi tạo lại Repository ngoại tuyến khôi phục đủ hồ sơ, không dùng ảnh Google cũ', () async {
    when(() => remote.getUserProfile('me')).thenAnswer((_) async => profile);
    expect(
      (await repository().checkCurrentSession())?.avatarUrl,
      profile.avatarUrl,
    );
    when(() => network.isConnected).thenAnswer((_) async => false);
    clearInteractions(remote);
    final restored = await repository().checkCurrentSession();
    expect(restored?.fullName, profile.fullName);
    expect(restored?.avatarUrl, profile.avatarUrl);
    expect(restored?.bio, profile.bio);
    expect(restored?.createdAt, profile.createdAt);
    verifyNever(() => remote.getUserProfile(any()));
  });
  test(
    'Lưu hồ sơ phản ánh trường đã xóa, không dùng hồ sơ tài khoản khác',
    () async {
      await local.save(profile);
      await local.save(
        UserProfileModel(
          id: 'me',
          email: profile.email,
          fullName: profile.fullName,
        ),
      );
      final saved = await local.read('me');
      expect(saved?.bio, isNull);
      expect(saved?.avatarUrl, isNull);
      when(() => network.isConnected).thenAnswer((_) async => false);
      account = 'other';
      final other = await repository().checkCurrentSession();
      expect(other?.id, 'other');
      expect(other?.bio, isNull);
      expect(other?.avatarUrl, isNot(profile.avatarUrl));
      account = null;
      expect(await repository().checkCurrentSession(), isNull);
    },
  );
  test('Phản hồi hồ sơ cũ không ghi vào tài khoản mới', () async {
    final pending = Completer<UserProfileModel?>();
    when(() => remote.getUserProfile('me')).thenAnswer((_) => pending.future);
    final result = repository().checkCurrentSession();
    await pumpEventQueue();
    account = 'other';
    pending.complete(profile);
    expect(await result, isNull);
    expect(await local.read('other'), isNull);
  });
  test('Mất mạng khi truy vấn vẫn dùng hồ sơ đã lưu', () async {
    await local.save(profile);
    when(() => remote.getUserProfile('me'))
        .thenThrow(const SocketException('Ngoại tuyến'));
    expect((await repository().checkCurrentSession())?.bio, profile.bio);
  });
  test(
    'Hồ sơ vừa lưu trên máy chủ được khôi phục ở phiên ngoại tuyến tiếp theo',
    () async {
      when(
        () => remote.updateProfile(
          accountId: 'me',
          fullName: profile.fullName!,
          bio: profile.bio,
        ),
      ).thenAnswer((_) async => profile);
      await repository().updateProfile(
        accountId: 'me',
        fullName: profile.fullName!,
        bio: profile.bio,
      );
      when(() => network.isConnected).thenAnswer((_) async => false);
      expect(
        (await repository().checkCurrentSession())?.avatarUrl,
        profile.avatarUrl,
      );
      expect((await repository().checkCurrentSession())?.bio, profile.bio);
    },
  );
}
