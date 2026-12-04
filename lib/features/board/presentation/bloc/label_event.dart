import '../../domain/entities/board_label.dart';

abstract class LabelEvent {
  const LabelEvent();
}

class LabelsRequested extends LabelEvent {
  final String boardId;

  final bool silent;
  const LabelsRequested({required this.boardId, this.silent = false});
}

class LabelCreateSubmitted extends LabelEvent {
  final String boardId;
  final String name;
  final String colorHex;

  const LabelCreateSubmitted({
    required this.boardId,
    required this.name,
    required this.colorHex,
  });
}

class LabelUpdateSubmitted extends LabelEvent {
  final String labelId;
  final String boardId;
  final String name;
  final String colorHex;

  const LabelUpdateSubmitted({
    required this.labelId,
    required this.boardId,
    required this.name,
    required this.colorHex,
  });
}

class LabelDeleteSubmitted extends LabelEvent {
  final String labelId;
  final String boardId;

  const LabelDeleteSubmitted({required this.labelId, required this.boardId});
}

class LabelAssignSubmitted extends LabelEvent {
  final String cardId;
  final String labelId;
  final BoardLabel label;

  const LabelAssignSubmitted({
    required this.cardId,
    required this.labelId,
    required this.label,
  });
}

class LabelRemoveSubmitted extends LabelEvent {
  final String cardId;
  final String labelId;

  const LabelRemoveSubmitted({required this.cardId, required this.labelId});
}
