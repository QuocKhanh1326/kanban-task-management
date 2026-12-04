import 'package:flutter/foundation.dart';

import '../../domain/entities/kanban_card.dart';

abstract class CardState {
  const CardState();
}

class CardInitial extends CardState {
  const CardInitial();
}

class CardLoading extends CardState {
  const CardLoading();
}

class CardLoaded extends CardState {
  final List<KanbanCard> cards;

  const CardLoaded(this.cards);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardLoaded && listEquals(other.cards, cards);
  }

  @override
  int get hashCode => Object.hashAll(cards);
}

class CardFailureState extends CardState {
  final String message;
  final bool accessDenied;

  const CardFailureState(this.message, {this.accessDenied = false});

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is CardFailureState &&
        other.message == message &&
        other.accessDenied == accessDenied;
  }

  @override
  int get hashCode => Object.hash(message, accessDenied);
}
