import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get_it/get_it.dart';
import '../../data/datasources/local/auth_local_data_source.dart';
import '../../data/datasources/remote/director_auth_remote_data_source.dart';
import '../../data/datasources/remote/director_dashboard_remote_data_source.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/director_repository_impl.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/director_repository.dart';
import '../../domain/usecases/delete_account_use_case.dart';
import '../../domain/usecases/get_director_dashboard_use_case.dart';
import '../../domain/usecases/get_director_filters_use_case.dart';
import '../../domain/usecases/login_director_use_case.dart';
import '../../domain/usecases/logout_use_case.dart';
import '../../domain/usecases/restore_session_use_case.dart';
import '../network/api_client.dart';
import '../network/api_environment_service.dart';

final getIt = GetIt.instance;

Future<void> configureDependencies() async {
  if (getIt.isRegistered<ApiClient>()) {
    return;
  }

  getIt
    ..registerLazySingleton(ApiClient.new)
    ..registerLazySingleton(FlutterSecureStorage.new)
    ..registerLazySingleton(() => ApiEnvironmentService(getIt(), getIt()))
    ..registerLazySingleton(() => AuthLocalDataSource(getIt()))
    ..registerLazySingleton(() => DirectorAuthRemoteDataSource(getIt()))
    ..registerLazySingleton(() => DirectorDashboardRemoteDataSource(getIt()))
    ..registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(
        localDataSource: getIt(),
        remoteDataSource: getIt(),
      ),
    )
    ..registerLazySingleton<DirectorRepository>(
      () => DirectorRepositoryImpl(
        localDataSource: getIt(),
        remoteDataSource: getIt(),
      ),
    )
    ..registerLazySingleton(() => LoginDirectorUseCase(getIt()))
    ..registerLazySingleton(() => RestoreSessionUseCase(getIt()))
    ..registerLazySingleton(() => LogoutUseCase(getIt()))
    ..registerLazySingleton(() => DeleteAccountUseCase(getIt()))
    ..registerLazySingleton(() => GetDirectorFiltersUseCase(getIt()))
    ..registerLazySingleton(() => GetDirectorDashboardUseCase(getIt()));

  await getIt<ApiEnvironmentService>().load();
}
