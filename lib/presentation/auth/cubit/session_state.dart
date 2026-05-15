import 'package:equatable/equatable.dart';
import '../../../domain/entities/director_user.dart';

enum SessionStatus {
  checking,
  unauthenticated,
  authenticating,
  authenticated,
}

class SessionState extends Equatable {
  const SessionState({
    required this.status,
    this.user,
    this.errorMessage,
  });

  const SessionState.checking()
      : this(
          status: SessionStatus.checking,
        );

  const SessionState.unauthenticated({
    String? errorMessage,
  }) : this(
          status: SessionStatus.unauthenticated,
          errorMessage: errorMessage,
        );

  const SessionState.authenticating()
      : this(
          status: SessionStatus.authenticating,
        );

  const SessionState.authenticated(DirectorUser user)
      : this(
          status: SessionStatus.authenticated,
          user: user,
        );

  final SessionStatus status;
  final DirectorUser? user;
  final String? errorMessage;

  SessionState copyWith({
    SessionStatus? status,
    DirectorUser? user,
    bool clearUser = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return SessionState(
      status: status ?? this.status,
      user: clearUser ? null : (user ?? this.user),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }

  @override
  List<Object?> get props => [status, user, errorMessage];
}
