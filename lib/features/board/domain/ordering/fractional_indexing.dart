// Phép tính vị trí thẻ và cột Kanban bằng chỉ số phân số.
class FractionalIndexing {
  // Khoảng cách vị trí mặc định giữa hai thẻ liên tiếp (2^16 = 65536)
  static const double defaultStep = 65536.0;

  /// Chỉ lập lại thứ tự khi vị trí chèn không còn nằm trong khe số hợp lệ.
  static List<PositionAssignment> planInsertion(
    List<PositionAssignment> positions, {
    required String movedId,
    required int index,
  }) {
    final others = positions.where((p) => p.id != movedId).toList()
      ..sort(
        (a, b) => a.position != b.position
            ? a.position.compareTo(b.position)
            : a.id.compareTo(b.id),
      );
    final at = index.clamp(0, others.length);
    double? candidate;
    if (others.isEmpty) {
      candidate = calculateFirstPosition();
    } else if (at == 0) {
      candidate = calculatePrependPosition(others.first.position);
    } else if (at == others.length) {
      candidate = calculateAppendPosition(others.last.position);
    } else if (others[at - 1].position < others[at].position) {
      candidate = calculateBetweenPosition(
        others[at - 1].position,
        others[at].position,
      );
    }
    if (candidate != null &&
        candidate.isFinite &&
        candidate > 0 &&
        (at == 0 || others[at - 1].position < candidate) &&
        (at == others.length || candidate < others[at].position)) {
      return [PositionAssignment(movedId, candidate)];
    }
    others.insert(at, PositionAssignment(movedId, 0));
    return [
      for (var i = 0; i < others.length; i++)
        PositionAssignment(others[i].id, (i + 1) * defaultStep),
    ];
  }

  /// Danh sách vị trí phải có thứ tự; chỉ số chèn được tính sau khi loại phần tử đang kéo.
  static double calculateInsertionPosition(
    List<double> orderedPositions,
    int index,
  ) {
    if (orderedPositions.isEmpty) {
      return calculateFirstPosition();
    }
    if (index <= 0) {
      return calculatePrependPosition(orderedPositions.first);
    }
    if (index >= orderedPositions.length) {
      return calculateAppendPosition(orderedPositions.last);
    }
    return calculateBetweenPosition(
      orderedPositions[index - 1],
      orderedPositions[index],
    );
  }

  // Tính vị trí cho thẻ đầu tiên được thêm vào cột rỗng
  static double calculateFirstPosition() {
    return defaultStep;
  }

  // Tính vị trí khi thêm thẻ vào cuối danh sách
  static double calculateAppendPosition(double lastPosition) {
    return lastPosition + defaultStep;
  }

  // Tính vị trí khi chèn thẻ lên đầu danh sách trước thẻ đầu tiên
  static double calculatePrependPosition(double firstPosition) {
    return firstPosition / 2.0;
  }

  // Tính vị trí khi chèn thẻ vào giữa hai thẻ kề nhau
  static double calculateBetweenPosition(
    double prevPosition,
    double nextPosition,
  ) {
    if (prevPosition >= nextPosition) {
      throw ArgumentError(
        'Vị trí thẻ trước (prevPosition: $prevPosition) phải nhỏ hơn vị trí thẻ sau (nextPosition: $nextPosition).',
      );
    }
    final sum = prevPosition + nextPosition;
    // Chia trước khi cộng nếu tổng vượt miền hữu hạn của số thực.
    return sum.isFinite ? sum / 2.0 : prevPosition / 2.0 + nextPosition / 2.0;
  }
}

class PositionAssignment {
  final String id;
  final double position;
  const PositionAssignment(this.id, this.position);
}
