import 'package:taks_management_kanban/features/board/data/datasources/offline_mutation_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/domain/entities/kanban_card.dart';
import 'package:taks_management_kanban/features/board/domain/entities/card_subtask.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:taks_management_kanban/features/board/data/repositories/label_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/datasources/label_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/label_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/offline_cache_reconciler.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
// Dùng bộ vận chuyển giả lập để kiểm tra SDK và hàng đợi, không gọi mạng.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' as sb;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';
import 'package:taks_management_kanban/core/database/delta_sync.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_queue_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';
import 'package:taks_management_kanban/core/database/sync_metadata_local_data_source.dart';
import 'package:taks_management_kanban/core/services/network_info_service.dart';
import 'package:taks_management_kanban/features/board/data/sync/offline_sync_worker.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/board_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_local_data_source.dart';
import 'package:taks_management_kanban/features/board/data/datasources/card_remote_data_source.dart';
import 'package:taks_management_kanban/features/board/data/models/board_model.dart';
import 'package:taks_management_kanban/features/board/data/models/board_member_model.dart';
import 'package:taks_management_kanban/features/board/data/models/card_model.dart';
import 'package:taks_management_kanban/features/board/data/models/column_model.dart';
import 'package:taks_management_kanban/features/board/data/models/subtask_model.dart';
import 'package:taks_management_kanban/features/comment/data/models/comment_model.dart';
import 'package:taks_management_kanban/features/board/data/repositories/board_repository_impl.dart';
import 'package:taks_management_kanban/features/board/data/repositories/card_repository_impl.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/card_state.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_local_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/datasources/comment_remote_data_source.dart';
import 'package:taks_management_kanban/features/comment/data/repositories/comment_repository.dart';

// Các nhóm dùng chung một thư viện và một fixture, không nhân bản ca kiểm tra.
part 'offline_first_repository/fixture.dart';
part 'offline_first_repository/worker_cases.dart';
part 'offline_first_repository/board_delete_cases.dart';
part 'offline_first_repository/label_catalog_cases.dart';
part 'offline_first_repository/board_creation_cases.dart';
part 'offline_first_repository/merge_cases.dart';
part 'offline_first_repository/reconciliation_cases.dart';
part 'offline_first_repository/local_integrity_cases.dart';
part 'offline_first_repository/pending_write_cases.dart';
part 'offline_first_repository/delta_session_cases.dart';
part 'offline_first_repository/mutation_identity_cases.dart';
part 'offline_first_repository/repository_flow_cases.dart';

void main() {
  // Khởi tạo SQLite FFI cho môi trường kiểm thử không có thiết bị.
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final fixture = _OfflineRepositoryFixture();
  setUp(fixture.setUp);
  tearDown(fixture.tearDown);

  _registerWorkerCases(fixture);
  _registerBoardDeleteCases(fixture);
  _registerLabelCatalogCases(fixture);
  _registerBoardCreationCases(fixture);
  _registerMergeCases(fixture);
  _registerReconciliationCases(fixture);
  _registerLocalIntegrityCases(fixture);
  _registerPendingWriteCases(fixture);
  _registerDeltaSessionCases(fixture);
  _registerMutationIdentityCases(fixture);
  _registerRepositoryFlowCases(fixture);
}
