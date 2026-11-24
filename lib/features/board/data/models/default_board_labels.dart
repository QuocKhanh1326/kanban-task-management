import 'package:uuid/uuid.dart';

import 'label_model.dart';

const defaultBoardLabelColors = [
  '#10B981',
  '#F59E0B',
  '#F97316',
  '#EF4444',
  '#8B5CF6',
  '#3B82F6',
];

// Cùng bảng và màu luôn có cùng ID để hai thiết bị không khởi tạo hai bộ mặc định.
List<LabelModel> defaultBoardLabels(String boardId, {DateTime? createdAt}) => [
  for (final hex in defaultBoardLabelColors)
    LabelModel(
      id: const Uuid().v5(
        Namespace.url.value,
        'kanban:default-label:$boardId:$hex',
      ),
      boardId: boardId,
      name: '',
      colorHex: hex,
      createdAt: createdAt ?? DateTime.now().toUtc(),
    ),
];
