import 'package:dio/dio.dart';

class AppException implements Exception {
  const AppException({
    required this.message,
    this.statusCode,
  });

  final String message;
  final int? statusCode;

  factory AppException.fromDioException(DioException exception) {
    final response = exception.response;
    final statusCode = response?.statusCode;
    final data = response?.data;

    String? extractedMessage;
    if (data is Map<String, dynamic>) {
      extractedMessage = data['message'] as String?;
      final errors = data['errors'];
      if (extractedMessage == null && errors is Map<String, dynamic>) {
        final firstError = errors.values.cast<List<dynamic>?>().firstOrNull;
        extractedMessage = firstError?.first?.toString();
      }
    }

    return AppException(
      statusCode: statusCode,
      message: extractedMessage ?? _fallbackMessage(statusCode, exception),
    );
  }

  static String _fallbackMessage(int? statusCode, DioException exception) {
    if (statusCode == 401) {
      return 'Сессия истекла. Войдите снова.';
    }
    if (statusCode == 403) {
      return 'У пользователя нет доступа к Director API.';
    }
    if (statusCode == 422) {
      return 'Проверьте введённые данные или параметры фильтра.';
    }
    if (exception.type == DioExceptionType.connectionTimeout ||
        exception.type == DioExceptionType.receiveTimeout ||
        exception.type == DioExceptionType.sendTimeout) {
      return 'Сервер отвечает слишком долго. Попробуйте ещё раз.';
    }
    if (exception.type == DioExceptionType.connectionError) {
      return 'Не удалось подключиться к серверу.';
    }
    return 'Произошла ошибка при обращении к серверу.';
  }

  @override
  String toString() => message;
}

extension on Iterable<List<dynamic>?> {
  List<dynamic>? get firstOrNull {
    if (isEmpty) {
      return null;
    }
    return first;
  }
}
