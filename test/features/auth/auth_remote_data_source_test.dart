import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:taks_management_kanban/features/auth/data/datasources/auth_remote_data_source.dart';

class MockClient extends Mock implements SupabaseClient {}

class MockAuth extends Mock implements GoTrueClient {}

class FakeResponse extends Fake implements AuthResponse {}

void main() {
  late MockClient client;
  late MockAuth auth;
  late AuthRemoteDataSourceImpl remote;
  setUp(() {
    client = MockClient();
    auth = MockAuth();
    when(() => client.auth).thenReturn(auth);
    remote = AuthRemoteDataSourceImpl(client: client);
  });

  test('RA-04: Phục hồi gửi callback được Android và iOS khai báo', () async {
    when(
      () => auth.resetPasswordForEmail(
        any(),
        redirectTo: any(named: 'redirectTo'),
      ),
    ).thenAnswer((_) async {});
    await remote.resetPasswordForEmail(' user@example.test ');
    final redirect = verify(
      () => auth.resetPasswordForEmail(
        'user@example.test',
        redirectTo: captureAny(named: 'redirectTo'),
      ),
    ).captured.single;
    expect(redirect, isNotNull);
    final uri = Uri.parse(redirect as String);
    expect(uri.scheme, 'https');
    final android = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(android, contains('android:autoVerify="true"'));
    expect(android, contains('android:scheme="${uri.scheme}"'));
    expect(android, contains('android:pathPrefix="${uri.path}"'));
    expect(gradle, contains(uri.host));
  });

  test('RA-04: Đăng ký dùng cùng callback với OAuth trên di động', () async {
    when(
      () => auth.signUp(
        email: any(named: 'email'),
        password: any(named: 'password'),
        data: any(named: 'data'),
        emailRedirectTo: any(named: 'emailRedirectTo'),
      ),
    ).thenAnswer((_) async => FakeResponse());
    await remote.signUpWithPassword(
      email: ' user@example.test ',
      password: 'matkhau',
      fullName: ' Người dùng ',
    );
    verify(
      () => auth.signUp(
        email: 'user@example.test',
        password: 'matkhau',
        data: {'full_name': 'Người dùng'},
        emailRedirectTo: 'https://kboard-links.pages.dev/login-callback',
      ),
    ).called(1);
  });
}
