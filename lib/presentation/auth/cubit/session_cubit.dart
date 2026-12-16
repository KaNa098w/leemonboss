import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/utils/device_name_resolver.dart';
import '../../../domain/usecases/delete_account_use_case.dart';
import '../../../domain/usecases/login_director_use_case.dart';
import '../../../domain/usecases/logout_use_case.dart';
import '../../../domain/usecases/restore_session_use_case.dart';
import 'session_state.dart';

class SessionCubit extends Cubit<SessionState> {
  SessionCubit({
    required RestoreSessionUseCase restoreSessionUseCase,
    required LoginDirectorUseCase loginDirectorUseCase,
    required LogoutUseCase logoutUseCase,
    required DeleteAccountUseCase deleteAccountUseCase,
  }) : _restoreSessionUseCase = restoreSessionUseCase,
       _loginDirectorUseCase = loginDirectorUseCase,
       _logoutUseCase = logoutUseCase,
       _deleteAccountUseCase = deleteAccountUseCase,
       super(const SessionState.checking());

  final RestoreSessionUseCase _restoreSessionUseCase;
  final LoginDirectorUseCase _loginDirectorUseCase;
  final LogoutUseCase _logoutUseCase;
  final DeleteAccountUseCase _deleteAccountUseCase;

  Future<void> restoreSession() async {
    emit(const SessionState.checking());
    try {
      final user = await _restoreSessionUseCase();
      if (user == null) {
        emit(const SessionState.unauthenticated());
        return;
      }
      emit(SessionState.authenticated(user));
    } catch (_) {
      await _logoutUseCase();
      emit(
        const SessionState.unauthenticated(
          errorMessage: 'Не удалось восстановить сессию. Войдите снова.',
        ),
      );
    }
  }

  Future<void> login({required String login, required String password}) async {
    emit(const SessionState.authenticating());
    try {
      final user = await _loginDirectorUseCase(
        login: login.trim(),
        password: password,
        deviceName: resolveDeviceName(),
      );
      emit(SessionState.authenticated(user));
    } on AppException catch (exception) {
      emit(SessionState.unauthenticated(errorMessage: exception.message));
    } catch (_) {
      emit(
        const SessionState.unauthenticated(
          errorMessage: 'Не удалось выполнить вход. Попробуйте ещё раз.',
        ),
      );
    }
  }

  Future<void> logout() async {
    await _logoutUseCase();
    emit(const SessionState.unauthenticated());
  }

  Future<void> deleteAccount() async {
    await _deleteAccountUseCase();
    emit(const SessionState.unauthenticated());
  }

  void clearError() {
    if (state.errorMessage == null) {
      return;
    }
    emit(state.copyWith(clearError: true));
  }
}
