import '../entities/assigned_task.dart';

abstract class MyTasksRepository {
  Future<MyTasksSnapshot> read();
  Future<MyTasksSnapshot> refresh();
}
