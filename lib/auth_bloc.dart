import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'api.dart';
import 'db.dart';
import 'sync_service.dart';

part 'auth_event.dart';
part 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._api, this._db, this._sync) : super(const AuthState(AuthStatus.checking)) {
    on<AuthEvent>(_onEvent, transformer: sequential());
    _sync.onSessionExpired = () => add(SessionEnded());
  }
  final Api _api;
  final LeadsDb _db;
  final SyncService _sync;

  Future<void> _onEvent(AuthEvent event, Emitter<AuthState> emit) async {
    switch (event) {
      case AuthStarted():
        // A saved token is enough, so the app also opens offline.
        emit(AuthState(await _api.hasSession() ? AuthStatus.loggedIn : AuthStatus.loggedOut));
      case LoginRequested():
        emit(const AuthState(AuthStatus.loggedOut, busy: true));
        try {
          final previous = await _api.owner();
          if (!await _api.login(event.email, event.password)) {
            emit(const AuthState(AuthStatus.loggedOut, error: 'Wrong email or password'));
            return;
          }
          // Another rep must never see or upload the last rep's data.
          if (previous != null && previous != event.email) await _db.wipe();
          emit(const AuthState(AuthStatus.loggedIn));
        } on RetryLater {
          emit(const AuthState(AuthStatus.loggedOut,
              error: 'Cannot reach the server. Check your internet.'));
        }
      case LogoutRequested():
        await _sync.stop();
        await _db.wipe();
        await _api.logout();
        emit(const AuthState(AuthStatus.loggedOut));
      case SessionEnded():
        await _sync.stop();
        emit(const AuthState(AuthStatus.loggedOut, error: 'Session expired. Log in again.'));
    }
  }
}
