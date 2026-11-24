import 'dart:io';

import 'package:mocktail/mocktail.dart';
import 'package:taks_management_kanban/features/board/domain/repositories/column_repository.dart';
import 'package:taks_management_kanban/features/board/domain/entities/board_column.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_bloc.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_event.dart';
import 'package:taks_management_kanban/features/board/presentation/bloc/column_state.dart';

import 'package:flutter_test/flutter_test.dart';

class _Columns extends Mock implements ColumnRepository {}

void main() {
  test('RA-05G: ColumnBloc hoạt động với Repository chỉ có API cột', () async {
    final repository = _Columns();
    when(() => repository.watchColumns('b')).thenAnswer(
      (_) => Stream.value(const [
        BoardColumn(id: 'c', boardId: 'b', title: 'Cột thử', position: 1000),
      ]),
    );
    final bloc = ColumnBloc(repository: repository);
    final loaded = bloc.stream.firstWhere((state) => state is ColumnLoaded);
    bloc.add(const ColumnFetchRequested('b'));
    final state = await loaded as ColumnLoaded;
    expect(state.columns.single.id, 'c');
    verify(() => repository.watchColumns('b')).called(1);
    await bloc.close();
  });
  test('RA-05G: Caller cột và thành viên nhận hợp đồng chuyên trách', () {
    final column = File('lib/features/board/presentation/bloc/column_bloc.dart')
        .readAsStringSync();
    expect(column.contains('final ColumnRepository repository;'), isTrue);
    final member = File(
      'lib/features/board/presentation/screens/board_detail_screen.dart',
    ).readAsStringSync();
    expect(
      member.contains('final BoardMemberRepository memberRepository;'),
      isTrue,
    );
    expect(member.contains('final BoardRepository boardRepository;'), isFalse);
  });
}
