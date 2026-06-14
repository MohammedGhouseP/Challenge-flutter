import 'package:challenge_app/features/auth/data/auth_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

class MockGoTrueClient extends Mock implements GoTrueClient {}

void main() {
  late MockGoTrueClient auth;
  late AuthRepository repository;

  setUp(() {
    auth = MockGoTrueClient();
    repository = AuthRepository(auth: auth);
  });

  User user({String email = 'user@example.com'}) {
    return User(
      id: 'user-1',
      appMetadata: const {},
      userMetadata: const {'username': 'tester'},
      aud: 'authenticated',
      email: email,
      createdAt: DateTime.utc(2026).toIso8601String(),
    );
  }

  AuthResponse authResponse({String email = 'user@example.com'}) {
    final currentUser = user(email: email);
    return AuthResponse(
      session: Session(
        accessToken: 'token',
        tokenType: 'bearer',
        user: currentUser,
      ),
    );
  }

  test('signUp with valid email/password returns user', () async {
    final response = authResponse();
    when(
      () => auth.signUp(
        email: any(named: 'email'),
        password: any(named: 'password'),
        data: any(named: 'data'),
      ),
    ).thenAnswer((_) async => response);

    final result = await repository.signUp(
      email: 'USER@EXAMPLE.COM',
      password: 'Password123!',
      username: 'tester',
    );

    expect(result.user?.id, 'user-1');
    verify(
      () => auth.signUp(
        email: 'user@example.com',
        password: 'Password123!',
        data: any(named: 'data'),
      ),
    ).called(1);
  });

  test('signUp with duplicate email throws error', () async {
    when(
      () => auth.signUp(
        email: any(named: 'email'),
        password: any(named: 'password'),
        data: any(named: 'data'),
      ),
    ).thenThrow(AuthApiException('User already registered'));

    expect(
      () => repository.signUp(
        email: 'user@example.com',
        password: 'Password123!',
        username: 'tester',
      ),
      throwsA(isA<AuthException>()),
    );
  });

  test('login with correct credentials returns session', () async {
    final response = authResponse();
    when(
      () => auth.signInWithPassword(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenAnswer((_) async => response);

    final result = await repository.signIn(
      email: 'USER@EXAMPLE.COM',
      password: 'Password123!',
    );

    expect(result.session?.accessToken, 'token');
    verify(
      () => auth.signInWithPassword(
        email: 'user@example.com',
        password: 'Password123!',
      ),
    ).called(1);
  });

  test('login with wrong password throws error', () async {
    when(
      () => auth.signInWithPassword(
        email: any(named: 'email'),
        password: any(named: 'password'),
      ),
    ).thenThrow(AuthApiException('Invalid login credentials'));

    expect(
      () => repository.signIn(
        email: 'user@example.com',
        password: 'wrong-password',
      ),
      throwsA(isA<AuthException>()),
    );
  });

  test('logout clears session', () async {
    when(() => auth.signOut()).thenAnswer((_) async {});

    await repository.signOut();

    verify(() => auth.signOut()).called(1);
  });

  test('password reset sends email without throwing', () async {
    when(
      () => auth.resetPasswordForEmail(
        any(),
        redirectTo: any(named: 'redirectTo'),
      ),
    ).thenAnswer((_) async {});

    await repository.sendPasswordReset('USER@EXAMPLE.COM');

    verify(
      () => auth.resetPasswordForEmail(
        'user@example.com',
        redirectTo: any(named: 'redirectTo'),
      ),
    ).called(1);
  });
}
