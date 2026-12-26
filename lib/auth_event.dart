part of 'auth_bloc.dart';

sealed class AuthEvent {}

class AuthStarted extends AuthEvent {}

class LoginRequested extends AuthEvent {
  LoginRequested(this.email, this.password);
  final String email, password;
}

class LogoutRequested extends AuthEvent {}

/// The refresh token stopped working. Unsent changes are kept.
class SessionEnded extends AuthEvent {}
