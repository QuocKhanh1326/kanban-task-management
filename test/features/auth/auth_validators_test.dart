import 'package:flutter_test/flutter_test.dart';
import 'package:taks_management_kanban/features/auth/presentation/validation/auth_validators.dart';

void main() {
  group('AuthValidators Unit Tests', () {
    group(
      'TC_AUTH_VAL_001 & TC_AUTH_VAL_002 & TC_AUTH_VAL_003: validatePassword',
      () {
        test('TC_AUTH_VAL_001: Chặn mật khẩu rỗng hoặc null', () {
          expect(
            AuthValidators.validatePassword(null),
            'Vui lòng nhập mật khẩu.',
          );
          expect(
            AuthValidators.validatePassword(''),
            'Vui lòng nhập mật khẩu.',
          );
        });

        test('TC_AUTH_VAL_002: Chặn mật khẩu ngắn hơn 6 ký tự', () {
          expect(
            AuthValidators.validatePassword('12345'),
            'Mật khẩu phải có ít nhất 6 ký tự.',
          );
        });

        test(
          'TC_AUTH_VAL_003: Chấp nhận mật khẩu hợp lệ từ 6 ký tự trở lên',
          () {
            expect(AuthValidators.validatePassword('123456'), isNull);
            expect(AuthValidators.validatePassword('Pass@123456'), isNull);
          },
        );
      },
    );

    group('TC_AUTH_VAL_004 & TC_AUTH_VAL_005: validateConfirmPassword', () {
      test('TC_AUTH_VAL_004: Chặn mật khẩu xác nhận khi không trùng khớp hoặc không hợp lệ', () {
        expect(
          AuthValidators.validateConfirmPassword(null, 'pass123'),
          'Vui lòng xác nhận mật khẩu.',
        );
        expect(
          AuthValidators.validateConfirmPassword('', 'pass123'),
          'Vui lòng xác nhận mật khẩu.',
        );
        expect(
          AuthValidators.validateConfirmPassword('123', 'pass123'),
          'Mật khẩu phải có ít nhất 6 ký tự.',
        );
        expect(
          AuthValidators.validateConfirmPassword('pass124', 'pass123'),
          'Mật khẩu xác nhận không khớp.',
        );
      });

      test(
        'TC_AUTH_VAL_005: Chấp nhận mật khẩu xác nhận khi trùng khớp hoàn toàn',
        () {
          expect(
            AuthValidators.validateConfirmPassword('pass123', 'pass123'),
            isNull,
          );
          expect(
            AuthValidators.validateConfirmPassword(
              'StrongPassword!99',
              'StrongPassword!99',
            ),
            isNull,
          );
        },
      );
    });

    group('TC_AUTH_VAL_006: validateEmail', () {
      test('Chặn email rỗng, null hoặc sai định dạng', () {
        expect(AuthValidators.validateEmail(null), 'Vui lòng nhập email.');
        expect(AuthValidators.validateEmail(''), 'Vui lòng nhập email.');
        expect(AuthValidators.validateEmail('  '), 'Vui lòng nhập email.');
        expect(
          AuthValidators.validateEmail('invalid-email'),
          'Email không đúng định dạng.',
        );
        expect(
          AuthValidators.validateEmail('user@'),
          'Email không đúng định dạng.',
        );
        expect(
          AuthValidators.validateEmail('user@domain'),
          'Email không đúng định dạng.',
        );
      });

      test('Chấp nhận email đúng định dạng RFC', () {
        expect(
          AuthValidators.validateEmail('alex.rivera@acmestudio.io'),
          isNull,
        );
        expect(AuthValidators.validateEmail('user@test.com'), isNull);
      });
    });

    group('validateFullName', () {
      test('Chặn họ tên rỗng hoặc null', () {
        expect(
          AuthValidators.validateFullName(null),
          'Vui lòng nhập họ và tên.',
        );
        expect(AuthValidators.validateFullName(''), 'Vui lòng nhập họ và tên.');
        expect(
          AuthValidators.validateFullName('   '),
          'Vui lòng nhập họ và tên.',
        );
      });

      test('Chấp nhận họ tên hợp lệ', () {
        expect(AuthValidators.validateFullName('Alex Rivera'), isNull);
      });
    });
  });
}
