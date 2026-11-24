import 'package:flutter/foundation.dart';

import '../../domain/entities/board_label.dart';

// Các trạng thái của BLoC quản lý Nhãn phân loại (LabelState)
abstract class LabelState {
  const LabelState();
}

// Trạng thái khởi tạo ban đầu
class LabelInitial extends LabelState {
  const LabelInitial();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is LabelInitial;

  @override
  int get hashCode => runtimeType.hashCode;
}

// Trạng thái đang tải dữ liệu hoặc xử lý ngầm
class LabelLoading extends LabelState {
  const LabelLoading();

  @override
  bool operator ==(Object other) =>
      identical(this, other) || other is LabelLoading;

  @override
  int get hashCode => runtimeType.hashCode;
}

// Trạng thái đã tải danh sách nhãn thành công
class LabelLoaded extends LabelState {
  final List<BoardLabel> labels;
  final String? message;

  const LabelLoaded({required this.labels, this.message});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LabelLoaded &&
        listEquals(other.labels, labels) &&
        other.message == message;
  }

  @override
  int get hashCode => labels.hashCode ^ message.hashCode;
}

// Trạng thái thao tác thất bại
class LabelFailureState extends LabelState {
  final String message;
  final List<BoardLabel> previousLabels;

  const LabelFailureState({
    required this.message,
    this.previousLabels = const [],
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LabelFailureState &&
        other.message == message &&
        listEquals(other.previousLabels, previousLabels);
  }

  @override
  int get hashCode => message.hashCode ^ previousLabels.hashCode;
}
