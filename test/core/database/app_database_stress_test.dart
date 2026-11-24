import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:taks_management_kanban/core/database/app_database.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Database db;

  setUp(() async {
    db = await AppDatabase.instance.openAppDatabase(path: inMemoryDatabasePath);
  });

  tearDown(() async {
    await AppDatabase.instance.close();
  });

  // ===========================================================================
  // GROUP 1: MULTI-TIER CASCADE DELETION ACROSS ALL 11 RELATIONAL TABLES
  // ===========================================================================
  group('Adversarial Stress 1: Multi-Tier Cascade Deletion across 11 Relational Tables', () {
    test(
      'Board deletion cascades to all 10 child tables; profiles remain intact',
      () async {
        // 1. Arrange: Tạo 2 profiles độc lập
        await db.insert(AppDatabase.tableProfiles, {
          'id': 'prof_1',
          'email': 'alice@example.com',
          'full_name': 'Alice Wonder',
        });
        await db.insert(AppDatabase.tableProfiles, {
          'id': 'prof_2',
          'email': 'bob@example.com',
          'full_name': 'Bob Builder',
        });

        // Tạo Board
        await db.insert(AppDatabase.tableBoards, {
          'id': 'b_main',
          'title': 'Main Production Board',
          'owner_id': 'prof_1',
        });

        // Tạo 2 BoardMembers
        await db.insert(AppDatabase.tableBoardMembers, {
          'id': 'bm_1',
          'board_id': 'b_main',
          'user_id': 'prof_1',
          'role': 'owner',
        });
        await db.insert(AppDatabase.tableBoardMembers, {
          'id': 'bm_2',
          'board_id': 'b_main',
          'user_id': 'prof_2',
          'role': 'member',
        });

        // Tạo 2 Labels
        await db.insert(AppDatabase.tableLabels, {
          'id': 'lbl_1',
          'board_id': 'b_main',
          'name': 'Bug',
          'color_hex': '#EF4444',
        });
        await db.insert(AppDatabase.tableLabels, {
          'id': 'lbl_2',
          'board_id': 'b_main',
          'name': 'Feature',
          'color_hex': '#10B981',
        });

        // Tạo 2 Columns
        await db.insert(AppDatabase.tableColumns, {
          'id': 'col_1',
          'board_id': 'b_main',
          'title': 'Cần làm',
          'position': 1000.0,
        });
        await db.insert(AppDatabase.tableColumns, {
          'id': 'col_2',
          'board_id': 'b_main',
          'title': 'Đang làm',
          'position': 2000.0,
        });

        // Tạo 3 Cards
        await db.insert(AppDatabase.tableCards, {
          'id': 'c_1',
          'column_id': 'col_1',
          'board_id': 'b_main',
          'title': 'Thẻ 1',
          'position': 1000.0,
        });
        await db.insert(AppDatabase.tableCards, {
          'id': 'c_2',
          'column_id': 'col_1',
          'board_id': 'b_main',
          'title': 'Thẻ 2',
          'position': 2000.0,
        });
        await db.insert(AppDatabase.tableCards, {
          'id': 'c_3',
          'column_id': 'col_2',
          'board_id': 'b_main',
          'title': 'Thẻ 3',
          'position': 1000.0,
        });

        // Tạo 4 CardLabels
        await db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_1',
          'card_id': 'c_1',
          'label_id': 'lbl_1',
        });
        await db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_2',
          'card_id': 'c_1',
          'label_id': 'lbl_2',
        });
        await db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_3',
          'card_id': 'c_2',
          'label_id': 'lbl_1',
        });
        await db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_4',
          'card_id': 'c_3',
          'label_id': 'lbl_2',
        });

        // Tạo 3 CardAssignees
        await db.insert(AppDatabase.tableCardAssignees, {
          'id': 'ca_1',
          'card_id': 'c_1',
          'user_id': 'prof_1',
        });
        await db.insert(AppDatabase.tableCardAssignees, {
          'id': 'ca_2',
          'card_id': 'c_1',
          'user_id': 'prof_2',
        });
        await db.insert(AppDatabase.tableCardAssignees, {
          'id': 'ca_3',
          'card_id': 'c_2',
          'user_id': 'prof_2',
        });

        // Tạo 4 Subtasks
        await db.insert(AppDatabase.tableSubtasks, {
          'id': 'st_1',
          'card_id': 'c_1',
          'title': 'Subtask 1',
          'position': 1000.0,
        });
        await db.insert(AppDatabase.tableSubtasks, {
          'id': 'st_2',
          'card_id': 'c_1',
          'title': 'Subtask 2',
          'position': 2000.0,
        });
        await db.insert(AppDatabase.tableSubtasks, {
          'id': 'st_3',
          'card_id': 'c_2',
          'title': 'Subtask 3',
          'position': 1000.0,
        });
        await db.insert(AppDatabase.tableSubtasks, {
          'id': 'st_4',
          'card_id': 'c_3',
          'title': 'Subtask 4',
          'position': 1000.0,
        });

        // Tạo 3 Comments
        await db.insert(AppDatabase.tableComments, {
          'id': 'cm_1',
          'card_id': 'c_1',
          'user_id': 'prof_1',
          'content': 'Thảo luận c1',
        });
        await db.insert(AppDatabase.tableComments, {
          'id': 'cm_2',
          'card_id': 'c_2',
          'user_id': 'prof_2',
          'content': 'Thảo luận c2',
        });
        await db.insert(AppDatabase.tableComments, {
          'id': 'cm_3',
          'card_id': 'c_3',
          'user_id': 'prof_1',
          'content': 'Thảo luận c3',
        });

        // Tạo 3 Attachments
        await db.insert(AppDatabase.tableAttachments, {
          'id': 'att_1',
          'card_id': 'c_1',
          'file_name': 'doc1.pdf',
          'file_size': 1024,
          'file_type': 'application/pdf',
          'file_url': 'http://files/doc1.pdf',
        });
        await db.insert(AppDatabase.tableAttachments, {
          'id': 'att_2',
          'card_id': 'c_2',
          'file_name': 'doc2.pdf',
          'file_size': 2048,
          'file_type': 'application/pdf',
          'file_url': 'http://files/doc2.pdf',
        });
        await db.insert(AppDatabase.tableAttachments, {
          'id': 'att_3',
          'card_id': 'c_3',
          'file_name': 'doc3.pdf',
          'file_size': 3072,
          'file_type': 'application/pdf',
          'file_url': 'http://files/doc3.pdf',
        });

        // Xác nhận trước khi xóa, tất cả các bảng đều có dữ liệu
        expect((await db.query(AppDatabase.tableBoards)).length, equals(1));
        expect(
          (await db.query(AppDatabase.tableBoardMembers)).length,
          equals(2),
        );
        expect((await db.query(AppDatabase.tableLabels)).length, equals(2));
        expect((await db.query(AppDatabase.tableColumns)).length, equals(2));
        expect((await db.query(AppDatabase.tableCards)).length, equals(3));
        expect((await db.query(AppDatabase.tableCardLabels)).length, equals(4));
        expect(
          (await db.query(AppDatabase.tableCardAssignees)).length,
          equals(3),
        );
        expect((await db.query(AppDatabase.tableSubtasks)).length, equals(4));
        expect((await db.query(AppDatabase.tableComments)).length, equals(3));
        expect(
          (await db.query(AppDatabase.tableAttachments)).length,
          equals(3),
        );
        expect((await db.query(AppDatabase.tableProfiles)).length, equals(2));

        // Act: Xóa Board
        final deletedCount = await db.delete(
          AppDatabase.tableBoards,
          where: 'id = ?',
          whereArgs: ['b_main'],
        );
        expect(deletedCount, equals(1));

        // Assert: Toàn bộ 10 bảng phụ thuộc trực tiếp hoặc gián tiếp đều được dọn dẹp sạch sẽ
        expect(await db.query(AppDatabase.tableBoards), isEmpty);
        expect(await db.query(AppDatabase.tableBoardMembers), isEmpty);
        expect(await db.query(AppDatabase.tableLabels), isEmpty);
        expect(await db.query(AppDatabase.tableColumns), isEmpty);
        expect(await db.query(AppDatabase.tableCards), isEmpty);
        expect(await db.query(AppDatabase.tableCardLabels), isEmpty);
        expect(await db.query(AppDatabase.tableCardAssignees), isEmpty);
        expect(await db.query(AppDatabase.tableSubtasks), isEmpty);
        expect(await db.query(AppDatabase.tableComments), isEmpty);
        expect(await db.query(AppDatabase.tableAttachments), isEmpty);

        // Profiles độc lập không bị xóa
        final remainingProfiles = await db.query(AppDatabase.tableProfiles);
        expect(remainingProfiles.length, equals(2));
        expect(
          remainingProfiles.map((p) => p['id']).toSet(),
          equals({'prof_1', 'prof_2'}),
        );
      },
    );

    test('Card deletion cascades to Subtasks, Comments, Attachments, CardLabels, CardAssignees', () async {
      // Chuẩn bị dữ liệu cho 1 board, 1 column, 2 cards
      await db.insert(AppDatabase.tableProfiles, {
        'id': 'p1',
        'email': 'p1@test.com',
      });
      await db.insert(AppDatabase.tableBoards, {'id': 'b1', 'title': 'B1'});
      await db.insert(AppDatabase.tableLabels, {
        'id': 'lbl1',
        'board_id': 'b1',
        'name': 'L1',
        'color_hex': '#000',
      });
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col1',
        'board_id': 'b1',
        'title': 'Col1',
        'position': 1000.0,
      });
      await db.insert(AppDatabase.tableCards, {
        'id': 'c1',
        'column_id': 'col1',
        'board_id': 'b1',
        'title': 'C1',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableCards, {
        'id': 'c2',
        'column_id': 'col1',
        'board_id': 'b1',
        'title': 'C2',
        'position': 2.0,
      });

      // Gắn dữ liệu con cho c1 và c2
      await db.insert(AppDatabase.tableCardLabels, {
        'id': 'cl1',
        'card_id': 'c1',
        'label_id': 'lbl1',
      });
      await db.insert(AppDatabase.tableCardLabels, {
        'id': 'cl2',
        'card_id': 'c2',
        'label_id': 'lbl1',
      });
      await db.insert(AppDatabase.tableCardAssignees, {
        'id': 'ca1',
        'card_id': 'c1',
        'user_id': 'p1',
      });
      await db.insert(AppDatabase.tableCardAssignees, {
        'id': 'ca2',
        'card_id': 'c2',
        'user_id': 'p1',
      });
      await db.insert(AppDatabase.tableSubtasks, {
        'id': 'st1',
        'card_id': 'c1',
        'title': 'ST1',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableSubtasks, {
        'id': 'st2',
        'card_id': 'c2',
        'title': 'ST2',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableComments, {
        'id': 'cm1',
        'card_id': 'c1',
        'user_id': 'p1',
        'content': 'CM1',
      });
      await db.insert(AppDatabase.tableComments, {
        'id': 'cm2',
        'card_id': 'c2',
        'user_id': 'p1',
        'content': 'CM2',
      });
      await db.insert(AppDatabase.tableAttachments, {
        'id': 'att1',
        'card_id': 'c1',
        'file_name': 'f1.txt',
        'file_size': 10,
        'file_type': 'text/plain',
        'file_url': 'u1',
      });
      await db.insert(AppDatabase.tableAttachments, {
        'id': 'att2',
        'card_id': 'c2',
        'file_name': 'f2.txt',
        'file_size': 10,
        'file_type': 'text/plain',
        'file_url': 'u2',
      });

      // Xóa thẻ c1
      await db.delete(
        AppDatabase.tableCards,
        where: 'id = ?',
        whereArgs: ['c1'],
      );

      // Assert: Chỉ dữ liệu con của c1 bị xóa, c2 và các quan hệ của c2 còn nguyên
      expect(
        await db.query(
          AppDatabase.tableCards,
          where: 'id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableCardLabels,
          where: 'card_id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableSubtasks,
          where: 'card_id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableComments,
          where: 'card_id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableAttachments,
          where: 'card_id = ?',
          whereArgs: ['c1'],
        ),
        isEmpty,
      );

      // Label và Profile không bị xóa
      expect(
        await db.query(
          AppDatabase.tableLabels,
          where: 'id = ?',
          whereArgs: ['lbl1'],
        ),
        isNotEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableProfiles,
          where: 'id = ?',
          whereArgs: ['p1'],
        ),
        isNotEmpty,
      );

      // C2 và các thực thể con của c2 còn đầy đủ
      expect(
        await db.query(
          AppDatabase.tableCards,
          where: 'id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableCardLabels,
          where: 'card_id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableCardAssignees,
          where: 'card_id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableSubtasks,
          where: 'card_id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableComments,
          where: 'card_id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableAttachments,
          where: 'card_id = ?',
          whereArgs: ['c2'],
        ),
        hasLength(1),
      );
    });

    test(
      'Label deletion cascades to CardLabels but leaves Cards intact',
      () async {
        await db.insert(AppDatabase.tableBoards, {'id': 'b1', 'title': 'B1'});
        await db.insert(AppDatabase.tableLabels, {
          'id': 'lbl1',
          'board_id': 'b1',
          'name': 'L1',
          'color_hex': '#000',
        });
        await db.insert(AppDatabase.tableColumns, {
          'id': 'col1',
          'board_id': 'b1',
          'title': 'Col1',
          'position': 1000.0,
        });
        await db.insert(AppDatabase.tableCards, {
          'id': 'c1',
          'column_id': 'col1',
          'board_id': 'b1',
          'title': 'C1',
          'position': 1.0,
        });
        await db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl1',
          'card_id': 'c1',
          'label_id': 'lbl1',
        });

        // Xóa Label
        await db.delete(
          AppDatabase.tableLabels,
          where: 'id = ?',
          whereArgs: ['lbl1'],
        );

        // CardLabels bị cascade xóa
        expect(
          await db.query(
            AppDatabase.tableCardLabels,
            where: 'id = ?',
            whereArgs: ['cl1'],
          ),
          isEmpty,
        );
        // Card vẫn còn
        expect(
          await db.query(
            AppDatabase.tableCards,
            where: 'id = ?',
            whereArgs: ['c1'],
          ),
          hasLength(1),
        );
      },
    );

    test('Profile deletion cascades to BoardMembers and CardAssignees; Board and Card remain', () async {
      await db.insert(AppDatabase.tableProfiles, {
        'id': 'p1',
        'email': 'p1@test.com',
      });
      await db.insert(AppDatabase.tableBoards, {'id': 'b1', 'title': 'B1'});
      await db.insert(AppDatabase.tableBoardMembers, {
        'id': 'bm1',
        'board_id': 'b1',
        'user_id': 'p1',
        'role': 'editor',
      });
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col1',
        'board_id': 'b1',
        'title': 'Col1',
        'position': 1000.0,
      });
      await db.insert(AppDatabase.tableCards, {
        'id': 'c1',
        'column_id': 'col1',
        'board_id': 'b1',
        'title': 'C1',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableCardAssignees, {
        'id': 'ca1',
        'card_id': 'c1',
        'user_id': 'p1',
      });

      // Xóa profile p1
      await db.delete(
        AppDatabase.tableProfiles,
        where: 'id = ?',
        whereArgs: ['p1'],
      );

      // BoardMembers và CardAssignees bị xóa
      expect(
        await db.query(
          AppDatabase.tableBoardMembers,
          where: 'user_id = ?',
          whereArgs: ['p1'],
        ),
        isEmpty,
      );
      expect(
        await db.query(
          AppDatabase.tableCardAssignees,
          where: 'user_id = ?',
          whereArgs: ['p1'],
        ),
        isEmpty,
      );

      // Board và Card vẫn còn
      expect(
        await db.query(
          AppDatabase.tableBoards,
          where: 'id = ?',
          whereArgs: ['b1'],
        ),
        hasLength(1),
      );
      expect(
        await db.query(
          AppDatabase.tableCards,
          where: 'id = ?',
          whereArgs: ['c1'],
        ),
        hasLength(1),
      );
    });
  });

  // ===========================================================================
  // GROUP 2: FOREIGN KEY INTEGRITY ENFORCEMENT (INSERT & UPDATE REJECTION)
  // ===========================================================================
  group('Adversarial Stress 2: Foreign Key Integrity Enforcement', () {
    test('INSERT with non-existent parent foreign keys is strictly rejected across all relational tables', () async {
      // 1. Columns -> non-existent Board
      expect(
        () => db.insert(AppDatabase.tableColumns, {
          'id': 'col_bad',
          'board_id': 'ghost_b',
          'title': 'T',
          'position': 1.0,
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 2. Cards -> non-existent Column
      await db.insert(AppDatabase.tableBoards, {'id': 'b_valid', 'title': 'V'});
      expect(
        () => db.insert(AppDatabase.tableCards, {
          'id': 'c_bad',
          'column_id': 'ghost_col',
          'board_id': 'b_valid',
          'title': 'T',
          'position': 1.0,
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 3. Cards -> non-existent Board
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col_valid',
        'board_id': 'b_valid',
        'title': 'V',
        'position': 1.0,
      });
      expect(
        () => db.insert(AppDatabase.tableCards, {
          'id': 'c_bad2',
          'column_id': 'col_valid',
          'board_id': 'ghost_b',
          'title': 'T',
          'position': 1.0,
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 4. BoardMembers -> non-existent Board
      await db.insert(AppDatabase.tableProfiles, {
        'id': 'p_valid',
        'email': 'p@t.com',
      });
      expect(
        () => db.insert(AppDatabase.tableBoardMembers, {
          'id': 'bm_bad',
          'board_id': 'ghost_b',
          'user_id': 'p_valid',
          'role': 'member',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 5. BoardMembers -> non-existent Profile
      expect(
        () => db.insert(AppDatabase.tableBoardMembers, {
          'id': 'bm_bad2',
          'board_id': 'b_valid',
          'user_id': 'ghost_p',
          'role': 'member',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 6. Labels -> non-existent Board
      expect(
        () => db.insert(AppDatabase.tableLabels, {
          'id': 'lbl_bad',
          'board_id': 'ghost_b',
          'name': 'L',
          'color_hex': '#000',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 7. CardLabels -> non-existent Card
      await db.insert(AppDatabase.tableLabels, {
        'id': 'lbl_valid',
        'board_id': 'b_valid',
        'name': 'LV',
        'color_hex': '#000',
      });
      expect(
        () => db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_bad',
          'card_id': 'ghost_c',
          'label_id': 'lbl_valid',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 8. CardLabels -> non-existent Label
      await db.insert(AppDatabase.tableCards, {
        'id': 'c_valid',
        'column_id': 'col_valid',
        'board_id': 'b_valid',
        'title': 'CV',
        'position': 1.0,
      });
      expect(
        () => db.insert(AppDatabase.tableCardLabels, {
          'id': 'cl_bad2',
          'card_id': 'c_valid',
          'label_id': 'ghost_lbl',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 9. CardAssignees -> non-existent Card
      expect(
        () => db.insert(AppDatabase.tableCardAssignees, {
          'id': 'ca_bad',
          'card_id': 'ghost_c',
          'user_id': 'p_valid',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 10. CardAssignees -> non-existent Profile
      expect(
        () => db.insert(AppDatabase.tableCardAssignees, {
          'id': 'ca_bad2',
          'card_id': 'c_valid',
          'user_id': 'ghost_p',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 11. Subtasks -> non-existent Card
      expect(
        () => db.insert(AppDatabase.tableSubtasks, {
          'id': 'st_bad',
          'card_id': 'ghost_c',
          'title': 'ST',
          'position': 1.0,
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 12. Comments -> non-existent Card
      expect(
        () => db.insert(AppDatabase.tableComments, {
          'id': 'cm_bad',
          'card_id': 'ghost_c',
          'user_id': 'p_valid',
          'content': 'C',
        }),
        throwsA(isA<DatabaseException>()),
      );

      // 13. Attachments -> non-existent Card
      expect(
        () => db.insert(AppDatabase.tableAttachments, {
          'id': 'att_bad',
          'card_id': 'ghost_c',
          'file_name': 'f.pdf',
          'file_size': 1,
          'file_type': 't',
          'file_url': 'u',
        }),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('UPDATE foreign key to non-existent parent is strictly rejected with DatabaseException', () async {
      // Thiết lập dữ liệu hợp lệ
      await db.insert(AppDatabase.tableProfiles, {
        'id': 'p1',
        'email': 'p1@t.com',
      });
      await db.insert(AppDatabase.tableBoards, {'id': 'b1', 'title': 'B1'});
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col1',
        'board_id': 'b1',
        'title': 'Col1',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableCards, {
        'id': 'c1',
        'column_id': 'col1',
        'board_id': 'b1',
        'title': 'C1',
        'position': 1.0,
      });
      await db.insert(AppDatabase.tableSubtasks, {
        'id': 'st1',
        'card_id': 'c1',
        'title': 'ST1',
        'position': 1.0,
      });

      // Thử cập nhật card c1 trỏ sang column không tồn tại
      expect(
        () => db.update(
          AppDatabase.tableCards,
          {'column_id': 'ghost_column'},
          where: 'id = ?',
          whereArgs: ['c1'],
        ),
        throwsA(isA<DatabaseException>()),
      );

      // Thử cập nhật card c1 trỏ sang board không tồn tại
      expect(
        () => db.update(
          AppDatabase.tableCards,
          {'board_id': 'ghost_board'},
          where: 'id = ?',
          whereArgs: ['c1'],
        ),
        throwsA(isA<DatabaseException>()),
      );

      // Thử cập nhật column col1 trỏ sang board không tồn tại
      expect(
        () => db.update(
          AppDatabase.tableColumns,
          {'board_id': 'ghost_board'},
          where: 'id = ?',
          whereArgs: ['col1'],
        ),
        throwsA(isA<DatabaseException>()),
      );

      // Thử cập nhật subtask st1 trỏ sang card không tồn tại
      expect(
        () => db.update(
          AppDatabase.tableSubtasks,
          {'card_id': 'ghost_card'},
          where: 'id = ?',
          whereArgs: ['st1'],
        ),
        throwsA(isA<DatabaseException>()),
      );
    });

    test(
      'Primary Key uniqueness violation is rejected with DatabaseException',
      () async {
        await db.insert(AppDatabase.tableBoards, {
          'id': 'b_unique',
          'title': 'Title 1',
        });

        expect(
          () => db.insert(AppDatabase.tableBoards, {
            'id': 'b_unique',
            'title': 'Title 2',
          }),
          throwsA(isA<DatabaseException>()),
        );
      },
    );
  });

  // ===========================================================================
  // GROUP 3: DATABASE LIFECYCLE & CONCURRENCY
  // ===========================================================================
  group('Adversarial Stress 3: Database Lifecycle & Concurrency', () {
    test('Concurrent simultaneous access to database getter returns the identical open instance', () async {
      // Đóng db hiện tại để test race condition khi khởi tạo từ đầu
      await AppDatabase.instance.close();

      // Kích hoạt 20 lời gọi đồng thời tới AppDatabase.instance.database
      final futures = List.generate(20, (_) => AppDatabase.instance.database);

      final databases = await Future.wait(futures);

      expect(databases.length, equals(20));
      final firstDb = databases.first;
      expect(firstDb.isOpen, isTrue);

      // Tất cả đều phải cùng trỏ về 1 instance Database duy nhất
      for (final instance in databases) {
        expect(identical(instance, firstDb), isTrue);
      }
    });

    test(
      'Calling close() multiple times consecutively is safe and idempotent',
      () async {
        await AppDatabase.instance.close();
        await AppDatabase.instance.close();
        await AppDatabase.instance.close();
        // Không ném exception, trạng thái đóng an toàn
      },
    );

    test('Re-opening database after close() smoothly produces a valid, queryable instance', () async {
      final db1 = await AppDatabase.instance.database;
      await db1.insert(AppDatabase.tableProfiles, {
        'id': 'p_cycle',
        'email': 'cycle@t.com',
      });

      await AppDatabase.instance.close();
      expect(db1.isOpen, isFalse);

      final db2 = await AppDatabase.instance.openAppDatabase(
        path: inMemoryDatabasePath,
      );
      expect(db2.isOpen, isTrue);

      // Schema vẫn được khởi tạo đầy đủ
      final tables = await db2.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table';",
      );
      expect(tables.isNotEmpty, isTrue);
    });

    test('Concurrent read and write operations inside a transaction ensure ACID atomicity', () async {
      await db.insert(AppDatabase.tableBoards, {
        'id': 'b_tx',
        'title': 'Tx Board',
      });

      // Kiểm thử rollback khi gặp lỗi giữa chừng
      try {
        await db.transaction((txn) async {
          await txn.insert(AppDatabase.tableColumns, {
            'id': 'col_tx1',
            'board_id': 'b_tx',
            'title': 'Cột hợp lệ',
            'position': 1000.0,
          });

          // Lệnh sau vi phạm FK dẫn tới ném exception
          await txn.insert(AppDatabase.tableColumns, {
            'id': 'col_tx2',
            'board_id': 'ghost_board_fail',
            'title': 'Cột lỗi',
            'position': 2000.0,
          });
        });
      } catch (e) {
        expect(e, isA<DatabaseException>());
      }

      // col_tx1 phải bị rollback sạch sẽ, không còn trong DB
      final rolledBackCols = await db.query(
        AppDatabase.tableColumns,
        where: 'id = ?',
        whereArgs: ['col_tx1'],
      );
      expect(rolledBackCols, isEmpty);
    });
  });

  // ===========================================================================
  // GROUP 4: INDEX USAGE & QUERY EXECUTION VERIFICATION
  // ===========================================================================
  group('Adversarial Stress 4: Index Usage & Query Execution Plan', () {
    test('EXPLAIN QUERY PLAN confirms SQLite query planner utilizes all 6 dedicated indexes', () async {
      // 1. idx_local_columns_board_pos on local_columns(board_id, position)
      final plan1 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_columns WHERE board_id = ? ORDER BY position;',
        ['some_board'],
      );
      final detail1 = plan1.map((r) => r['detail'].toString()).join('; ');
      expect(detail1, contains('idx_local_columns_board_pos'));

      // 2. idx_local_cards_column_pos on local_cards(column_id, position)
      final plan2 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_cards WHERE column_id = ? ORDER BY position;',
        ['some_col'],
      );
      final detail2 = plan2.map((r) => r['detail'].toString()).join('; ');
      expect(detail2, contains('idx_local_cards_column_pos'));

      // 3. idx_local_subtasks_card_pos on local_subtasks(card_id, position)
      final plan3 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_subtasks WHERE card_id = ? ORDER BY position;',
        ['some_card'],
      );
      final detail3 = plan3.map((r) => r['detail'].toString()).join('; ');
      expect(detail3, contains('idx_local_subtasks_card_pos'));

      // 4. idx_local_comments_card on local_comments(card_id)
      final plan4 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_comments WHERE card_id = ?;',
        ['some_card'],
      );
      final detail4 = plan4.map((r) => r['detail'].toString()).join('; ');
      expect(detail4, contains('idx_local_comments_card'));

      // 5. idx_local_pending_mutations_entity on local_pending_mutations(entity_id)
      final plan5 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_pending_mutations WHERE entity_id = ?;',
        ['some_entity'],
      );
      final detail5 = plan5.map((r) => r['detail'].toString()).join('; ');
      expect(detail5, contains('idx_local_pending_mutations_entity'));

      // 6. idx_local_pending_mutations_status on local_pending_mutations(status, created_at)
      final plan6 = await db.rawQuery(
        'EXPLAIN QUERY PLAN SELECT * FROM local_pending_mutations WHERE status = ? ORDER BY created_at;',
        ['pending'],
      );
      final detail6 = plan6.map((r) => r['detail'].toString()).join('; ');
      expect(detail6, contains('idx_local_pending_mutations_status'));
    });

    test('Stress query execution with 100 rows ordered by position preserves exact fractional indexing order', () async {
      await db.insert(AppDatabase.tableBoards, {
        'id': 'b_perf',
        'title': 'Perf Board',
      });
      await db.insert(AppDatabase.tableColumns, {
        'id': 'col_perf',
        'board_id': 'b_perf',
        'title': 'Col Perf',
        'position': 1.0,
      });

      // Chèn 100 thẻ với position ngẫu nhiên xáo trộn
      final batch = db.batch();
      final positions = [for (int i = 0; i < 100; i++) (i * 137.5) % 1000.0];

      for (int i = 0; i < 100; i++) {
        batch.insert(AppDatabase.tableCards, {
          'id': 'card_batch_$i',
          'column_id': 'col_perf',
          'board_id': 'b_perf',
          'title': 'Card $i',
          'position': positions[i],
        });
      }
      await batch.commit(noResult: true);

      // Truy vấn thẻ theo column_id sắp xếp position ASC
      final queryCards = await db.query(
        AppDatabase.tableCards,
        where: 'column_id = ?',
        whereArgs: ['col_perf'],
        orderBy: 'position ASC',
      );

      expect(queryCards.length, equals(100));

      // Kiểm tra tính đơn điệu tăng dần của position
      for (int i = 0; i < queryCards.length - 1; i++) {
        final currentPos = queryCards[i]['position'] as double;
        final nextPos = queryCards[i + 1]['position'] as double;
        expect(
          currentPos <= nextPos,
          isTrue,
          reason: 'Thứ tự chỉ mục position phải tăng dần',
        );
      }
    });
  });
}
