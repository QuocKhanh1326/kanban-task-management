import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/database/app_database.dart';
import '../../../../core/errors/failures.dart';
import '../../../../core/services/network_info_service.dart';
import '../datasources/board_remote_data_source.dart';

/// Lời mời cần mạng và phải giữ đúng phiên trong suốt thao tác.
Future<T> runInvitationRequest<T>(
  NetworkInfoService network,
  Future<T> Function() request,
) => AppDatabase.inAccount(() async {
  if (!await network.isConnected) {
    throw const ServerFailure('Cần kết nối mạng để xử lý lời mời.');
  }
  try {
    return await request();
  } on StateError {
    rethrow;
  } on PostgrestException catch (error) {
    throw ServerFailure(error.message);
  } on Failure {
    rethrow;
  } catch (_) {
    throw const ServerFailure('Không thể xử lý lời mời. Vui lòng thử lại.');
  }
});

Future<void> updateBoardMemberRoleRequest(
  NetworkInfoService network,
  BoardRemoteDataSource remote, {
  required String memberId,
  required String role,
}) => AppDatabase.inAccount(() async {
  if (!await network.isConnected) {
    throw const ServerFailure('Cần kết nối mạng để đổi vai trò thành viên.');
  }
  try {
    await remote.updateBoardMemberRole(memberId: memberId, role: role);
  } on StateError {
    rethrow;
  } on PostgrestException catch (error) {
    throw ServerFailure(error.message);
  } on Failure {
    rethrow;
  } catch (_) {
    throw const ServerFailure('Không thể đổi vai trò thành viên.');
  }
});

Future<void> removeBoardMemberRequest(
  BoardRemoteDataSource remote,
  String id,
) => AppDatabase.inAccount(() async {
  try {
    await remote.removeBoardMember(id);
  } on StateError {
    rethrow;
  } on PostgrestException catch (error) {
    throw ServerFailure(error.message);
  } on Failure {
    rethrow;
  } catch (_) {
    throw const ServerFailure('Không thể xóa thành viên khỏi bảng.');
  }
});
