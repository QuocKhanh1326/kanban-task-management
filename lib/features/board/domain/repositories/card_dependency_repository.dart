import '../entities/card_dependency.dart';

abstract class CardDependencyRepository {
  List<CardDependency>? getCachedDependencies(String boardId);

  Future<List<CardDependency>> getLocalDependencies(String boardId);

  Future<List<CardDependency>> fetchDependencies(String boardId);

  Future<CardDependency> addDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  });

  Future<void> removeDependency({
    required String boardId,
    required String predecessorCardId,
    required String successorCardId,
  });
}
