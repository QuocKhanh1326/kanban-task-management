import '../../domain/entities/card_dependency.dart';

class CardDependencyModel extends CardDependency {
  const CardDependencyModel({
    required super.id,
    required super.boardId,
    required super.predecessorCardId,
    required super.successorCardId,
    super.createdBy,
    super.createdAt,
  });

  factory CardDependencyModel.fromMap(Map<String, dynamic> map) {
    return CardDependencyModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String,
      predecessorCardId: map['predecessor_card_id'] as String,
      successorCardId: map['successor_card_id'] as String,
      createdBy: map['created_by'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
    );
  }

  factory CardDependencyModel.fromLocalMap(Map<String, dynamic> map) {
    return CardDependencyModel(
      id: map['id'] as String,
      boardId: map['board_id'] as String,
      predecessorCardId: map['predecessor_card_id'] as String,
      successorCardId: map['successor_card_id'] as String,
      createdBy: map['created_by'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toLocalMap() => {
    'id': id,
    'board_id': boardId,
    'predecessor_card_id': predecessorCardId,
    'successor_card_id': successorCardId,
    'created_by': createdBy,
    'created_at': createdAt?.toUtc().toIso8601String(),
  };

  CardDependency toEntity() => CardDependency(
    id: id,
    boardId: boardId,
    predecessorCardId: predecessorCardId,
    successorCardId: successorCardId,
    createdBy: createdBy,
    createdAt: createdAt,
  );
}
