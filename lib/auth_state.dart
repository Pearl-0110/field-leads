part of 'auth_bloc.dart';

enum AuthStatus { checking, loggedOut, loggedIn }

class AuthState {
  const AuthState(this.status, {this.busy = false, this.error});
  final AuthStatus status;
  final bool busy;
  final String? error;
}
