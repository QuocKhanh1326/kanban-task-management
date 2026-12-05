import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/board/data/sync/pending_mutation_model.dart';
import 'package:taks_management_kanban/features/board/data/sync/mutation_types.dart';

void main() {
  group('Kiểm thử Enum MutationType và các hàm chuyển đổi', () {
    test(
      'Xác nhận đủ 24 giá trị của MutationType gồm quản lý danh sách công việc và phụ thuộc thẻ',
      () {
        expect(MutationType.values.length, equals(24));
        expect(MutationType.createBoard.name, equals('createBoard'));
        expect(MutationType.createBoard.isCreate, isTrue);

        // Thao tác Thẻ
        expect(MutationType.createCard.name, equals('createCard'));
        expect(MutationType.updateCard.name, equals('updateCard'));
        expect(MutationType.moveCard.name, equals('moveCard'));
        expect(MutationType.deleteCard.name, equals('deleteCard'));

        // Thao tác Cột
        expect(MutationType.createColumn.name, equals('createColumn'));
        expect(MutationType.updateColumn.name, equals('updateColumn'));
        expect(MutationType.moveColumn.name, equals('moveColumn'));
        expect(MutationType.deleteColumn.name, equals('deleteColumn'));

        // Thao tác Nhiệm vụ con
        expect(
          MutationType.fromString('create_checklist'),
          MutationType.createChecklist,
        );
        expect(MutationType.createChecklist.isCreate, isTrue);
        expect(MutationType.fromString('update_checklist').isUpdate, isTrue);
        expect(MutationType.fromString('delete_checklist').isDelete, isTrue);
        expect(MutationType.createSubtask.name, equals('createSubtask'));
        expect(MutationType.updateSubtask.name, equals('updateSubtask'));
        expect(MutationType.deleteSubtask.name, equals('deleteSubtask'));

        // Thao tác Bình luận
        expect(MutationType.createComment.name, equals('createComment'));
        expect(MutationType.deleteComment.name, equals('deleteComment'));

        // Thao tác Nhãn và Phân công
        expect(MutationType.createLabel.name, equals('createLabel'));
        expect(MutationType.createLabel.isCreate, isTrue);
        expect(
          MutationType.fromString('create_label'),
          MutationType.createLabel,
        );
        expect(MutationType.addLabel.name, equals('addLabel'));
        expect(MutationType.removeLabel.name, equals('removeLabel'));
        expect(MutationType.assignUser.name, equals('assignUser'));
        expect(MutationType.unassignUser.name, equals('unassignUser'));

        // Thao tác Phụ thuộc thẻ
        expect(
          MutationType.addCardDependency.name,
          equals('addCardDependency'),
        );
        expect(
          MutationType.removeCardDependency.name,
          equals('removeCardDependency'),
        );
      },
    );

    test('Chuyển đổi 2 chiều chuẩn xác giữa MutationType và toDbString / fromString', () {
      for (final type in MutationType.values) {
        final dbString = type.toDbString();
        expect(dbString, equals(type.name));
        expect(MutationType.fromString(dbString), equals(type));
        expect(MutationType.tryFromString(dbString), equals(type));
      }
    });

    test('Hỗ trợ tương thích ngược với các chuỗi viết hoa hoặc snake_case', () {
      expect(MutationType.fromString('create_board'), MutationType.createBoard);
      expect(
        MutationType.fromString('CREATE'),
        equals(MutationType.createCard),
      );
      expect(
        MutationType.fromString('create_card'),
        equals(MutationType.createCard),
      );
      expect(
        MutationType.fromString('UPDATE'),
        equals(MutationType.updateCard),
      );
      expect(
        MutationType.fromString('update_card'),
        equals(MutationType.updateCard),
      );
      expect(MutationType.fromString('MOVE'), equals(MutationType.moveCard));
      expect(
        MutationType.fromString('move_card'),
        equals(MutationType.moveCard),
      );
      expect(
        MutationType.fromString('DELETE'),
        equals(MutationType.deleteCard),
      );
      expect(
        MutationType.fromString('delete_card'),
        equals(MutationType.deleteCard),
      );

      expect(
        MutationType.fromString('create_column'),
        equals(MutationType.createColumn),
      );
      expect(
        MutationType.fromString('CREATE_COLUMN'),
        equals(MutationType.createColumn),
      );
      expect(
        MutationType.fromString('update_column'),
        equals(MutationType.updateColumn),
      );
      expect(
        MutationType.fromString('move_column'),
        equals(MutationType.moveColumn),
      );
      expect(
        MutationType.fromString('delete_column'),
        equals(MutationType.deleteColumn),
      );

      expect(
        MutationType.fromString('create_subtask'),
        equals(MutationType.createSubtask),
      );
      expect(
        MutationType.fromString('update_subtask'),
        equals(MutationType.updateSubtask),
      );
      expect(
        MutationType.fromString('delete_subtask'),
        equals(MutationType.deleteSubtask),
      );

      expect(
        MutationType.fromString('create_comment'),
        equals(MutationType.createComment),
      );
      expect(
        MutationType.fromString('delete_comment'),
        equals(MutationType.deleteComment),
      );

      expect(
        MutationType.fromString('add_label'),
        equals(MutationType.addLabel),
      );
      expect(
        MutationType.fromString('remove_label'),
        equals(MutationType.removeLabel),
      );
      expect(
        MutationType.fromString('assign_user'),
        equals(MutationType.assignUser),
      );
      expect(
        MutationType.fromString('unassign_user'),
        equals(MutationType.unassignUser),
      );
      expect(
        MutationType.fromString('add_card_dependency'),
        equals(MutationType.addCardDependency),
      );
      expect(
        MutationType.fromString('remove_card_dependency'),
        equals(MutationType.removeCardDependency),
      );
    });

    test('tryFromString trả về null với chuỗi không hợp lệ hoặc null/rỗng', () {
      expect(MutationType.tryFromString(null), isNull);
      expect(MutationType.tryFromString(''), isNull);
      expect(MutationType.tryFromString('   '), isNull);
      expect(MutationType.tryFromString('unknown_type_xyz'), isNull);
    });

    test('fromString ném ArgumentError khi gặp chuỗi không xác định', () {
      expect(
        () => MutationType.fromString('invalid_mutation_type'),
        throwsA(isA<ArgumentError>()),
      );
    });

    test('Kiểm tra các thuộc tính phân loại nghiệp vụ (isCreate, isUpdate, isMove, isDelete)', () {
      // isCreate
      expect(MutationType.createCard.isCreate, isTrue);
      expect(MutationType.createColumn.isCreate, isTrue);
      expect(MutationType.createSubtask.isCreate, isTrue);
      expect(MutationType.createComment.isCreate, isTrue);
      expect(MutationType.updateCard.isCreate, isFalse);

      // isUpdate
      expect(MutationType.updateCard.isUpdate, isTrue);
      expect(MutationType.updateColumn.isUpdate, isTrue);
      expect(MutationType.updateSubtask.isUpdate, isTrue);
      expect(MutationType.createCard.isUpdate, isFalse);

      // isMove
      expect(MutationType.moveCard.isMove, isTrue);
      expect(MutationType.moveColumn.isMove, isTrue);
      expect(MutationType.createCard.isMove, isFalse);

      // isDelete
      expect(MutationType.deleteCard.isDelete, isTrue);
      expect(MutationType.deleteColumn.isDelete, isTrue);
      expect(MutationType.deleteSubtask.isDelete, isTrue);
      expect(MutationType.deleteComment.isDelete, isTrue);
      expect(MutationType.updateCard.isDelete, isFalse);
    });
  });

  group('Kiểm thử Enum MutationStatus', () {
    test('Xác nhận đủ 3 trạng thái pending, syncing, failed', () {
      expect(MutationStatus.values.length, equals(3));
      expect(MutationStatus.pending.toDbString(), equals('pending'));
      expect(MutationStatus.syncing.toDbString(), equals('syncing'));
      expect(MutationStatus.failed.toDbString(), equals('failed'));
    });

    test('Chuyển đổi từ chuỗi an toàn với fromString và tryFromString', () {
      expect(
        MutationStatus.fromString('pending'),
        equals(MutationStatus.pending),
      );
      expect(
        MutationStatus.fromString('PENDING'),
        equals(MutationStatus.pending),
      );
      expect(
        MutationStatus.fromString('syncing'),
        equals(MutationStatus.syncing),
      );
      expect(
        MutationStatus.fromString('failed'),
        equals(MutationStatus.failed),
      );
      expect(
        MutationStatus.fromString('unknown'),
        equals(MutationStatus.pending),
      );

      expect(
        MutationStatus.tryFromString('pending'),
        equals(MutationStatus.pending),
      );
      expect(
        MutationStatus.tryFromString('SYNCING'),
        equals(MutationStatus.syncing),
      );
      expect(MutationStatus.tryFromString(null), isNull);
      expect(MutationStatus.tryFromString('invalid'), isNull);
    });
  });

  group('Kiểm thử tiện ích mở rộng PendingMutationModel', () {
    test('payloadMap giải mã chính xác chuỗi JSON hợp lệ', () {
      final model = PendingMutationModel(
        id: 'mut-1',
        entityId: 'card-1',
        mutationType: 'updateCard',
        payload: '{"title":"Tiêu đề mới","position":1500.0}',
        createdAt: DateTime.now(),
      );

      final map = model.payloadMap;
      expect(map['title'], equals('Tiêu đề mới'));
      expect(map['position'], equals(1500.0));
      expect(model.type, equals(MutationType.updateCard));
      expect(model.mutationStatus, equals(MutationStatus.pending));
    });

    test(
      'payloadMap trả về Map rỗng khi payload rỗng hoặc JSON sai định dạng',
      () {
        final emptyModel = PendingMutationModel(
          id: 'mut-2',
          entityId: 'card-2',
          mutationType: 'deleteCard',
          payload: '',
          createdAt: DateTime.now(),
        );
        expect(emptyModel.payloadMap, isEmpty);

        final malformedModel = PendingMutationModel(
          id: 'mut-3',
          entityId: 'card-3',
          mutationType: 'deleteCard',
          payload: '{malformed:json}',
          createdAt: DateTime.now(),
        );
        expect(malformedModel.payloadMap, isEmpty);
      },
    );

    test('PendingMutationModel.withPayloadMap tự động mã hóa JSON', () {
      final model = PendingMutationModel.withPayloadMap(
        id: 'mut-4',
        entityId: 'card-4',
        mutationType: 'createCard',
        payloadMap: {'title': 'Thẻ mới tạo', 'column_id': 'col-1'},
      );

      expect(model.payloadMap['title'], equals('Thẻ mới tạo'));
      expect(model.payloadMap['column_id'], equals('col-1'));
      expect(model.payload.contains('"title":"Thẻ mới tạo"'), isTrue);
    });

    test('copyWithPayloadMap cập nhật payload mới chính xác', () {
      final initial = PendingMutationModel.withPayloadMap(
        id: 'mut-5',
        entityId: 'card-5',
        mutationType: 'updateCard',
        payloadMap: {'title': 'Tiêu đề ban đầu'},
      );

      final updated = initial.copyWithPayloadMap({
        'title': 'Tiêu đề sau sửa',
        'position': 2000.0,
      });
      expect(updated.id, equals(initial.id));
      expect(updated.payloadMap['title'], equals('Tiêu đề sau sửa'));
      expect(updated.payloadMap['position'], equals(2000.0));
    });
  });
}
