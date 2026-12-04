import 'package:flutter/foundation.dart';

import '../../domain/entities/board_column.dart';

abstract class ColumnState {
  const ColumnState();
}

class ColumnInitial extends ColumnState {
  const ColumnInitial();
}

class ColumnLoading extends ColumnState {
  const ColumnLoading();
}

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
