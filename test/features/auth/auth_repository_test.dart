import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/core/errors/failures.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:taks_management_kanban/features/auth/data/models/user_profile_model.dart';
import 'package:taks_management_kanban/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:taks_management_kanban/features/auth/domain/entities/auth_session_change.dart';

class MockAuthRemoteDataSource extends Mock implements AuthRemoteDataSource {}

class MockUser extends Mock implements User {}

class MockSession extends Mock implements Session {}

class FakeUserResponse extends Fake implements UserResponse {}

class FakeAuthResponse extends Fake implements AuthResponse {}

void main() {
  late MockAuthRemoteDataSource mockRemoteDataSource;
  late AuthRepositoryImpl repository;
  late MockUser mockUser;

  for (final error in [
    AuthRetryableFetchException(message: 'Failed host lookup'),
    const SocketException('Failed host lookup'),
    TimeoutException('Network timeout'),
  ]) {
    test('Đăng nhập báo lỗi kết nối rõ ràng (${error.runtimeType})', () async {
      when(
        () => mockRemoteDataSource.signInWithPassword(
          email: 'a@example.test',
          password: 'pass123',
        ),
      ).thenThrow(error);
      await expectLater(
        repository.login(email: 'a@example.test', password: 'pass123'),
        throwsA(
          isA<Failure>().having(
            (failure) => failure.message,
            'thông điệp',
            'Không thể kết nối mạng. Vui lòng kiểm tra kết nối và thử lại.',
          ),
        ),
      );
    });
  }

  const testProfile = UserProfileModel(
    id: 'user-uuid-123',
    email: 'alex.rivera@acmestudio.io',
    fullName: 'Alex Rivera',
  );

  setUp(() {
    mockRemoteDataSource = MockAuthRemoteDataSource();
    repository = AuthRepositoryImpl(remoteDataSource: mockRemoteDataSource);
    mockUser = MockUser();

    when(() => mockUser.id).thenReturn('user-uuid-123');
    when(() => mockUser.email).thenReturn('alex.rivera@acmestudio.io');
    when(() => mockUser.userMetadata).thenReturn({'full_name': 'Alex Rivera'});
    when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
  });

  test(
    'Liên kết Facebook yêu cầu danh tính và báo rõ khi đã thuộc tài khoản',
    () async {
      final accountId = testProfile.id;
      expect(repository.facebookConnectionFor(accountId), isNull);
      when(() => mockRemoteDataSource.linkFacebook(accountId))
          .thenAnswer((_) async => true);
      expect(await repository.startFacebookLink(accountId), isTrue);
      verify(() => mockRemoteDataSource.linkFacebook(accountId)).called(1);

      when(() => mockRemoteDataSource.authStateChanges).thenAnswer(
        (_) => Stream.error(
          const AuthException(
            'Identity is already linked',
            code: 'server_error',
            statusCode: 'identity_already_exists',
          ),
        ),
      );
      await expectLater(
        repository.watchFacebookLink(accountId),
        emitsError(
          isA<AuthFailure>().having(
            (error) => error.message,
            'thông báo',
            'Facebook này đã được liên kết với một tài khoản.',
          ),
        ),
      );
    },
  );

  group('M3-02B: đổi mật khẩu trong phiên', () {
    test('Gửi nguyên mật khẩu hiện tại và ánh xạ lỗi sai mật khẩu', () async {
      when(() => mockUser.identities).thenReturn([
        UserIdentity(
          id: 'identity',
          userId: testProfile.id,
          identityId: 'identity',
          provider: 'email',
          identityData: null,
          createdAt: null,
          lastSignInAt: null,
        ),
      ]);
      when(
        () => mockRemoteDataSource.updatePassword(
          'NewPass123!',
          currentPassword: ' OldPass123! ',
        ),
      ).thenThrow(
        const AuthException(
          'Password mismatch',
          code: 'current_password_invalid',
        ),
      );
      await expectLater(
        repository.changePassword(
          accountId: testProfile.id,
          currentPassword: ' OldPass123! ',
          newPassword: 'NewPass123!',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (error) => error.message,
            'thông báo',
            'Mật khẩu hiện tại không chính xác.',
          ),
        ),
      );
      verify(
        () => mockRemoteDataSource.updatePassword(
          'NewPass123!',
          currentPassword: ' OldPass123! ',
        ),
      ).called(1);
    });

    test('Tài khoản chỉ dùng Google không thể đặt mật khẩu từ hồ sơ', () async {
      when(() => mockUser.identities).thenReturn([
        UserIdentity(
          id: 'identity',
          userId: testProfile.id,
          identityId: 'identity',
          provider: 'google',
          identityData: null,
          createdAt: null,
          lastSignInAt: null,
        ),
      ]);
      await expectLater(
        repository.changePassword(
          accountId: testProfile.id,
          currentPassword: 'OldPass123!',
          newPassword: 'NewPass123!',
        ),
        throwsA(isA<PermissionFailure>()),
      );
      verifyNever(
        () => mockRemoteDataSource.updatePassword(
          any(),
          currentPassword: any(named: 'currentPassword'),
        ),
      );
    });
  });

  test('Đổi ảnh dùng đúng tài khoản và kiểu tệp đọc từ nội dung', () async {
    final bytes = Uint8List.fromList([255, 216, 255]);
    when(
      () => mockRemoteDataSource.updateAvatar(
        accountId: testProfile.id,
        bytes: bytes,
        contentType: 'image/jpeg',
      ),
    ).thenAnswer(
      (_) async =>
          testProfile.copyWith(avatarUrl: 'avatars/${testProfile.id}/new.jpg'),
    );
    final profile = await repository.updateAvatar(
      accountId: testProfile.id,
      bytes: bytes,
    );
    expect(profile.avatarUrl, 'avatars/${testProfile.id}/new.jpg');
    await expectLater(
      repository.updateAvatar(accountId: 'old-session', bytes: bytes),
      throwsA(isA<AuthFailure>()),
    );
    await expectLater(
      repository.updateAvatar(accountId: testProfile.id, bytes: Uint8List(0)),
      throwsA(isA<ValidationFailure>()),
    );
    verify(
      () => mockRemoteDataSource.updateAvatar(
        accountId: testProfile.id,
        bytes: bytes,
        contentType: 'image/jpeg',
      ),
    ).called(1);
  });

  group('M3-02B: lưu hồ sơ cá nhân', () {
    test('Chỉ gửi tên và tiểu sử đã chuẩn hóa cho đúng tài khoản', () async {
      when(
        () => mockRemoteDataSource.updateProfile(
          accountId: testProfile.id,
          fullName: 'Nguyễn Minh An',
          bio: null,
        ),
      ).thenAnswer(
        (_) async => testProfile.copyWith(fullName: 'Nguyễn Minh An'),
      );

      final profile = await repository.updateProfile(
        accountId: testProfile.id,
        fullName: '  Nguyễn Minh An  ',
        bio: '  ',
      );

      expect(profile.id, testProfile.id);
      expect(profile.fullName, 'Nguyễn Minh An');
      expect(profile.email, testProfile.email);
      verify(
        () => mockRemoteDataSource.updateProfile(
          accountId: testProfile.id,
          fullName: 'Nguyễn Minh An',
          bio: null,
        ),
      ).called(1);
    });

    test('Từ chối yêu cầu của phiên cũ trước khi ghi', () async {
      await expectLater(
        repository.updateProfile(accountId: 'old', fullName: 'An', bio: null),
        throwsA(isA<AuthFailure>()),
      );
      verifyNever(
        () => mockRemoteDataSource.updateProfile(
          accountId: 'old',
          fullName: 'An',
          bio: null,
        ),
      );
    });

    test('Bỏ kết quả nếu đã đổi tài khoản trong lúc chờ', () async {
      final pending = Completer<UserProfileModel?>();
      when(
        () => mockRemoteDataSource.updateProfile(
          accountId: testProfile.id,
          fullName: 'An',
          bio: null,
        ),
      ).thenAnswer((_) => pending.future);
      final result = repository.updateProfile(
        accountId: testProfile.id,
        fullName: 'An',
        bio: null,
      );
      when(() => mockUser.id).thenReturn('new-account');
      pending.complete(testProfile);
      await expectLater(result, throwsA(isA<AuthFailure>()));
    });

    test('Từ chối tên trống và tiểu sử dài hơn giới hạn bảng', () async {
      for (final (name, bio) in [('  ', null), ('An', 'a' * 256)]) {
        await expectLater(
          repository.updateProfile(
            accountId: testProfile.id,
            fullName: name,
            bio: bio,
          ),
          throwsA(isA<ValidationFailure>()),
        );
      }
    });
  });

  group('AuthRepository Unit Tests', () {
    test('RA-04: Gỡ tài nguyên tài khoản trước khi SDK xóa phiên', () async {
      final calls = <String>[];
      final subject = AuthRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        beforeLogout: (id) async => calls.add('unlink:$id'),
      );
      when(() => mockRemoteDataSource.signOut())
          .thenAnswer((_) async => calls.add('signOut'));
      await subject.logout();
      expect(calls, ['unlink:user-uuid-123', 'signOut']);
    });

    test('RA-04: Không đăng xuất tài khoản mới sau khi tháo tài nguyên tài khoản cũ', () async {
      User? current = mockUser;
      final next = MockUser();
      when(() => next.id).thenReturn('account-b');
      when(() => mockRemoteDataSource.getCurrentUser())
          .thenAnswer((_) => current);
      when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});
      final subject = AuthRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        beforeLogout: (_) async {
          current = next;
        },
      );
      await subject.logout();
      expect(subject.currentAccountId, 'account-b');
      verifyNever(() => mockRemoteDataSource.signOut());
    });

    test('RA-04: Không chờ tháo tài nguyên mới bắt đầu đăng xuất', () {
      final pending = Completer<void>();
      final subject = AuthRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        beforeLogout: (_) => pending.future,
      );
      when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});
      fakeAsync((clock) {
        var done = false;
        subject.logout().then((_) => done = true);
        clock.flushMicrotasks();
        verify(() => mockRemoteDataSource.signOut()).called(1);
        expect(done, isTrue);
        clock.elapse(const Duration(seconds: 2));
        clock.flushMicrotasks();
        expect(done, isTrue);
        verifyNever(() => mockRemoteDataSource.signOut());
        expect(clock.nonPeriodicTimerCount, 0);
      });
    });

    for (final provider in ['email', 'Google', 'Apple']) {
      test(
        'RA-04C: Hồ sơ $provider đến sau đổi phiên không được trả về',
        () async {
          final pending = Completer<UserProfileModel?>();
          final started = Completer<void>();
          User? current = mockUser;
          when(() => mockRemoteDataSource.getCurrentUser())
              .thenAnswer((_) => current);
          when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
              .thenAnswer((_) {
                started.complete();
                return pending.future;
              });
          when(
            () => mockRemoteDataSource.signInWithPassword(
              email: 'alex.rivera@acmestudio.io',
              password: 'pass123',
            ),
          ).thenAnswer((_) async => AuthResponse(user: mockUser));
          when(() => mockRemoteDataSource.signInWithGoogle())
              .thenAnswer((_) async => true);
          when(() => mockRemoteDataSource.signInWithApple())
              .thenAnswer((_) async => true);
          final operation = switch (provider) {
            'email' => repository.login(
              email: 'alex.rivera@acmestudio.io',
              password: 'pass123',
            ),
            'Google' => repository.signInWithGoogle(),
            _ => repository.signInWithApple(),
          };
          final result = expectLater(operation, throwsA(isA<AuthFailure>()));
          await started.future;
          if (provider == 'email') {
            current = null;
          } else {
            final next = MockUser();
            when(() => next.id).thenReturn('account-b');
            current = next;
          }
          pending.complete(provider == 'Apple' ? null : testProfile);
          await result;
        },
      );
    }

    test(
      'RA-04B: Định danh hiện tại phản ánh nguồn phiên thay vì giữ bản cũ',
      () {
        User? current = mockUser;
        when(() => mockRemoteDataSource.getCurrentUser())
            .thenAnswer((_) => current);
        expect(repository.currentAccountId, 'user-uuid-123');
        current = null;
        expect(repository.currentAccountId, isNull);
      },
    );

    test(
      'RA-04B: Ánh xạ sự kiện và định danh, bỏ qua refresh và cập nhật hồ sơ',
      () async {
        final source = StreamController<AuthState>.broadcast();
        when(() => mockRemoteDataSource.authStateChanges)
            .thenAnswer((_) => source.stream);
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
        final eventUser = MockUser();
        final session = MockSession();
        when(() => eventUser.id).thenReturn('event-account');
        when(() => session.user).thenReturn(eventUser);
        final result = repository.sessionChanges.toList();
        source.add(AuthState(AuthChangeEvent.initialSession, session));
        source.add(AuthState(AuthChangeEvent.tokenRefreshed, session));
        source.add(AuthState(AuthChangeEvent.userUpdated, session));
        source.add(AuthState(AuthChangeEvent.signedIn, session));
        source.add(AuthState(AuthChangeEvent.signedIn, null));
        source.add(AuthState(AuthChangeEvent.passwordRecovery, session));
        source.add(AuthState(AuthChangeEvent.signedOut, session));
        await source.close();
        final changes = await result;
        expect(changes.map((event) => event.type), [
          AuthSessionChangeType.signedIn,
          AuthSessionChangeType.signedIn,
          AuthSessionChangeType.passwordRecovery,
          AuthSessionChangeType.signedOut,
        ]);
        expect(changes.map((event) => event.accountId), [
          'event-account',
          'user-uuid-123',
          'event-account',
          null,
        ]);
      },
    );

    test(
      'RA-04B: Hủy một listener không đóng nguồn phiên dùng chung',
      () async {
        final source = StreamController<AuthState>.broadcast();
        when(() => mockRemoteDataSource.authStateChanges)
            .thenAnswer((_) => source.stream);
        final firstEvents = <AuthSessionChange>[];
        final secondEvents = <AuthSessionChange>[];
        final first = repository.sessionChanges.listen(firstEvents.add);
        final second = repository.sessionChanges.listen(secondEvents.add);
        expect(source.hasListener, isTrue);
        await first.cancel();
        source.add(AuthState(AuthChangeEvent.signedOut, null));
        await Future<void>.delayed(Duration.zero);
        expect(firstEvents, isEmpty);
        expect(secondEvents.single.type, AuthSessionChangeType.signedOut);
        await second.cancel();
        expect(source.hasListener, isFalse);
        await source.close();
      },
    );

    test(
      'RA-04B: Lỗi nguồn phiên được chuyển thành Failure và giữ lỗi nghiệp vụ',
      () async {
        final source = StreamController<AuthState>.broadcast();
        when(() => mockRemoteDataSource.authStateChanges)
            .thenAnswer((_) => source.stream);
        final errors = <Object>[];
        final changes = <AuthSessionChange>[];
        final subscription = repository.sessionChanges.listen(
          changes.add,
          onError: errors.add,
        );
        const original = ValidationFailure('Phiên kiểm thử không hợp lệ.');
        source.addError(const AuthException('Invalid login credentials'));
        source.addError(const SocketException('Mất mạng'));
        source.addError(original);
        source.add(AuthState(AuthChangeEvent.signedOut, null));
        await source.close();
        expect(errors[0], isA<AuthFailure>());
        expect(errors[1], isA<ServerFailure>());
        expect(errors[2], same(original));
        expect(changes.single.type, AuthSessionChangeType.signedOut);
        await subscription.cancel();
      },
    );

    test(
      'RA-04A: Các đường đọc hồ sơ trả dữ liệu nghiệp vụ thay vì DTO',
      () async {
        final profile = testProfile.copyWith(
          avatarUrl: 'https://example.test/avatar.png',
          bio: 'Hồ sơ kiểm thử',
          createdAt: DateTime.utc(2025, 1, 2),
          updatedAt: DateTime.utc(2026, 10, 27),
        );
        when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
            .thenAnswer((_) async => profile);
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenAnswer((_) async => true);
        when(() => mockRemoteDataSource.signInWithApple())
            .thenAnswer((_) async => true);
        when(
          () => mockRemoteDataSource.signInWithPassword(
            email: 'alex.rivera@acmestudio.io',
            password: 'pass123',
          ),
        ).thenAnswer((_) async => AuthResponse(user: mockUser));

        final results = [
          await repository.login(
            email: 'alex.rivera@acmestudio.io',
            password: 'pass123',
          ),
          await repository.signInWithGoogle(),
          await repository.signInWithApple(),
          await repository.checkCurrentSession(),
        ];
        for (final result in results) {
          expect(result, isNot(isA<UserProfileModel>()));
          expect(
            [
              result?.id,
              result?.email,
              result?.fullName,
              result?.avatarUrl,
              result?.bio,
              result?.createdAt,
              result?.updatedAt,
            ],
            [
              profile.id,
              profile.email,
              profile.fullName,
              profile.avatarUrl,
              profile.bio,
              profile.createdAt,
              profile.updatedAt,
            ],
          );
        }
      },
    );

    test('OFF-05: Khôi phục phiên cục bộ khi tải hồ sơ mất mạng', () async {
      when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
      when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
          .thenThrow(const SocketException('Mất mạng'));

      final profile = await repository.checkCurrentSession();

      expect(profile?.id, 'user-uuid-123');
      expect(profile?.email, 'alex.rivera@acmestudio.io');
    });

    test(
      'OFF-05: Không khôi phục tài khoản đã đăng xuất trong lúc tải hồ sơ',
      () async {
        final pending = Completer<UserProfileModel?>();
        User? current = mockUser;
        when(() => mockRemoteDataSource.getCurrentUser())
            .thenAnswer((_) => current);
        when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
            .thenAnswer((_) => pending.future);
        final result = repository.checkCurrentSession();
        current = null;
        pending.complete(testProfile);
        expect(await result, isNull);
      },
    );

    test(
      'OFF-05: Hồ sơ không phản hồi không chặn khôi phục phiên vô hạn',
      () async {
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
        when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
            .thenAnswer((_) => Completer<UserProfileModel?>().future);
        expect(
          (await repository.checkCurrentSession().timeout(
            const Duration(seconds: 5),
          ))?.id,
          'user-uuid-123',
        );
      },
    );

    test(
      'OFF-05: Không có người dùng cục bộ thì không khôi phục phiên',
      () async {
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(null);
        expect(await repository.checkCurrentSession(), isNull);
        verifyNever(() => mockRemoteDataSource.getUserProfile(any()));
      },
    );

    group(
      'TC_AUTH_REPO_001 & TC_AUTH_REPO_002 & TC_AUTH_REPO_003: updatePassword',
      () {
        test('TC_AUTH_REPO_001: Cập nhật mật khẩu mới thành công khi gọi updatePassword', () async {
          // Arrange
          when(() => mockRemoteDataSource.updatePassword('newSecurePass123'))
              .thenAnswer((_) async => FakeUserResponse());

          // Act & Assert
          await expectLater(
            repository.updatePassword('newSecurePass123'),
            completes,
          );
          verify(() => mockRemoteDataSource.updatePassword('newSecurePass123'))
              .called(1);
        });

        test('TC_AUTH_REPO_002: Bắt AuthException và ném AuthFailure khi lỗi từ GoTrue', () async {
          // Arrange
          when(() => mockRemoteDataSource.updatePassword('123')).thenThrow(
            const AuthException('Password should be at least 6 characters'),
          );

          // Act & Assert
          expect(
            () => repository.updatePassword('123'),
            throwsA(
              isA<AuthFailure>().having(
                (e) => e.message,
                'message',
                'Mật khẩu phải có ít nhất 6 ký tự.',
              ),
            ),
          );
        });

        test('TC_AUTH_REPO_002b: Bắt AuthException trùng mật khẩu cũ và ném thông báo tiếng Việt', () async {
          // Arrange
          when(() => mockRemoteDataSource.updatePassword('samePassword'))
              .thenThrow(
                const AuthException(
                  'New password should be different from the old password',
                ),
              );

          // Act & Assert
          expect(
            () => repository.updatePassword('samePassword'),
            throwsA(
              isA<AuthFailure>().having(
                (e) => e.message,
                'message',
                'Mật khẩu mới không được trùng với mật khẩu cũ.',
              ),
            ),
          );
        });

        test('TC_AUTH_REPO_002c: Bắt AuthException trùng mật khẩu cũ có statusCode 422 và ném đúng thông báo tiếng Việt', () async {
          // Arrange
          when(() => mockRemoteDataSource.updatePassword('samePassword'))
              .thenThrow(
                const AuthException(
                  'New password should be different from the old password',
                  statusCode: '422',
                ),
              );

          // Act & Assert
          expect(
            () => repository.updatePassword('samePassword'),
            throwsA(
              isA<AuthFailure>().having(
                (e) => e.message,
                'message',
                'Mật khẩu mới không được trùng với mật khẩu cũ.',
              ),
            ),
          );
        });

        test(
          'TC_AUTH_REPO_003: Bắt ngoại lệ hệ thống và ném ServerFailure',
          () async {
            // Arrange
            when(() => mockRemoteDataSource.updatePassword(any()))
                .thenThrow(Exception('SocketException: Connection failed'));

            // Act & Assert
            expect(
              () => repository.updatePassword('anyPassword'),
              throwsA(
                isA<ServerFailure>().having(
                  (e) => e.message,
                  'message',
                  'Lỗi kết nối tới hệ thống Supabase. Vui lòng thử lại.',
                ),
              ),
            );
          },
        );
      },
    );

    group('TC_AUTH_REPO_004 & TC_AUTH_REPO_006: signInWithGoogle', () {
      test('TC_AUTH_REPO_004: Khởi chạy Google OAuth và trả về profile người dùng thành công', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenAnswer((_) async => true);
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
        when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
            .thenAnswer((_) async => testProfile);

        // Act
        final result = await repository.signInWithGoogle();

        // Assert
        expect(result, equals(testProfile.toEntity()));
        verify(() => mockRemoteDataSource.signInWithGoogle()).called(1);
      });

      test('TC_AUTH_REPO_004b: Trả về null khi chưa hoàn tất luồng callback trên mobile', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenAnswer((_) async => true);
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(null);

        // Act
        final result = await repository.signInWithGoogle();

        // Assert
        expect(result, isNull);
      });

      test('TC_AUTH_REPO_004c: Ném AuthFailure khi khởi chạy Google OAuth trả về false', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenAnswer((_) async => false);

        // Act & Assert
        expect(
          () => repository.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Không thể mở trình duyệt đăng nhập. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_AUTH_REPO_006: Bắt AuthException khi khởi chạy Google OAuth thất bại', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithGoogle())
            .thenThrow(const AuthException('OAuth provider not enabled'));

        // Act & Assert
        expect(
          () => repository.signInWithGoogle(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Không thể đăng nhập bằng tài khoản liên kết. Vui lòng thử lại.',
            ),
          ),
        );
      });
    });

    group('TC_AUTH_REPO_005: signInWithApple', () {
      test('TC_AUTH_REPO_005: Khởi chạy Apple OAuth và trả về profile người dùng thành công', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithApple())
            .thenAnswer((_) async => true);
        when(() => mockRemoteDataSource.getCurrentUser()).thenReturn(mockUser);
        when(() => mockRemoteDataSource.getUserProfile('user-uuid-123'))
            .thenAnswer((_) async => testProfile);

        // Act
        final result = await repository.signInWithApple();

        // Assert
        expect(result, equals(testProfile.toEntity()));
        verify(() => mockRemoteDataSource.signInWithApple()).called(1);
      });

      test('TC_AUTH_REPO_005b: Bắt AuthException khi Apple OAuth thất bại', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithApple())
            .thenThrow(const AuthException('Apple Sign In cancelled by user'));

        // Act & Assert
        expect(
          () => repository.signInWithApple(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Không thể đăng nhập bằng tài khoản liên kết. Vui lòng thử lại.',
            ),
          ),
        );
      });

      test('TC_AUTH_REPO_005c: Ném AuthFailure khi khởi chạy Apple OAuth trả về false', () async {
        // Arrange
        when(() => mockRemoteDataSource.signInWithApple())
            .thenAnswer((_) async => false);

        // Act & Assert
        expect(
          () => repository.signInWithApple(),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Không thể mở trình duyệt đăng nhập. Vui lòng thử lại.',
            ),
          ),
        );
      });
    });

    group('TC_AUTH_REPO_007: forgotPassword', () {
      test('Gửi yêu cầu đặt lại mật khẩu email thành công', () async {
        // Arrange
        when(() => mockRemoteDataSource.resetPasswordForEmail('user@test.com'))
            .thenAnswer((_) async {});

        // Act & Assert
        await expectLater(
          repository.forgotPassword('user@test.com'),
          completes,
        );
        verify(
          () => mockRemoteDataSource.resetPasswordForEmail('user@test.com'),
        ).called(1);
      });

      test('Bắt AuthException và ném AuthFailure khi gửi yêu cầu quên mật khẩu thất bại', () async {
        // Arrange
        when(() => mockRemoteDataSource.resetPasswordForEmail('user@test.com'))
            .thenThrow(const AuthException('User not found'));

        // Act & Assert
        expect(
          () => repository.forgotPassword('user@test.com'),
          throwsA(
            isA<AuthFailure>().having(
              (e) => e.message,
              'message',
              'Không thể gửi yêu cầu lúc này. Vui lòng thử lại sau.',
            ),
          ),
        );
      });
    });

    group('TC_AUTH_REPO_008: logout', () {
      test('Đăng xuất người dùng thành công', () async {
        // Arrange
        when(() => mockRemoteDataSource.signOut()).thenAnswer((_) async {});

        // Act & Assert
        await expectLater(repository.logout(), completes);
        verify(() => mockRemoteDataSource.signOut()).called(1);
      });

      test('Bắt lỗi khi đăng xuất thất bại và ném ServerFailure', () async {
        // Arrange
        when(() => mockRemoteDataSource.signOut())
            .thenThrow(Exception('Logout error'));

        // Act & Assert
        expect(
          () => repository.logout(),
          throwsA(
            isA<ServerFailure>().having(
              (e) => e.message,
              'message',
              'Không thể đăng xuất. Vui lòng thử lại.',
            ),
          ),
        );
      });
    });
  });
}
