import 'package:flutter/foundation.dart';

import '../../domain/entities/board.dart';

// Các trạng thái phản hồi từ BoardBloc
abstract class BoardState {
  const BoardState();
}

// Trạng thái khởi tạo
class BoardInitial extends BoardState {
  const BoardInitial();
}

// Đang xử lý tác vụ mạng
class BoardLoading extends BoardState {
  const BoardLoading();
}

// Đã tải danh sách bảng thành công
class BoardLoaded extends BoardState {
  final List<Board> boards;
  final Board? newlyCreatedBoard;
  final Board? deletedBoard;
  final String? errorMessage;

  const BoardLoaded(
    this.boards, {
    this.newlyCreatedBoard,
    this.deletedBoard,
    this.errorMessage,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BoardLoaded &&
        listEquals(other.boards, boards) &&
        other.newlyCreatedBoard == newlyCreatedBoard &&
        other.deletedBoard == deletedBoard &&
        other.errorMessage == errorMessage;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAll(boards),
    newlyCreatedBoard,
    deletedBoard,
    errorMessage,
  );
}

// Lỗi xảy ra khi thao tác bảng
class BoardFailureState extends BoardState {
  final String message;

  const BoardFailureState(this.message);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is BoardFailureState && other.message == message;
  }

  @override
  int get hashCode => message.hashCode;
}
