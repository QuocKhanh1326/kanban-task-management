import 'package:flutter/foundation.dart';

import '../../domain/entities/board_column.dart';

// Các trạng thái phản hồi từ ColumnBloc
abstract class ColumnState {
  const ColumnState();
}

// Trạng thái khởi tạo
class ColumnInitial extends ColumnState {
  const ColumnInitial();
}

// Đang xử lý tác vụ cột
class ColumnLoading extends ColumnState {
  const ColumnLoading();
}

// Đã tải danh sách cột thành công
class ColumnLoaded extends ColumnState {
  final List<BoardColumn> columns;

  const ColumnLoaded(this.columns);

  List<BoardColumn> get activeColumns =>
      columns.where((column) => !column.isArchived).toList();

  Iterable<BoardColumn> get archivedColumns =>
      columns.where((column) => column.isArchived);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ColumnLoaded && listEquals(other.columns, columns);
  }

  @override
  int get hashCode => columns.hashCode;
}

// Lỗi xảy ra khi thao tác cột
class ColumnFailureState extends ColumnState {
  final String message;
  final bool accessDenied;

  const ColumnFailureState(this.message, {this.accessDenied = false});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ColumnFailureState &&
        other.message == message &&
        other.accessDenied == accessDenied;
  }

  @override
  int get hashCode => Object.hash(message, accessDenied);
}
