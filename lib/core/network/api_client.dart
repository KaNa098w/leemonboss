import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'dart:convert';
import '../config/app_config.dart';

class ApiClient {
  ApiClient() : dio = Dio(_baseOptions()) {
    if (AppConfig.enableNetworkLogs) {
      dio.interceptors.add(_ConsoleLoggingInterceptor());
    }
  }

  final Dio dio;

  static BaseOptions _baseOptions() {
    return BaseOptions(
      baseUrl: AppConfig.baseUrl,
      connectTimeout: const Duration(seconds: 40),
      receiveTimeout: const Duration(seconds: 40),
      sendTimeout: const Duration(seconds: 40),
      headers: const {
        'Accept': 'application/json',
      },
    );
  }
}

class _ConsoleLoggingInterceptor extends Interceptor {
  static const JsonEncoder _prettyEncoder = JsonEncoder.withIndent('  ');

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) {
    _printBlock(
      [
        'REQUEST',
        '${options.method} ${options.baseUrl}${options.path}',
        if (options.queryParameters.isNotEmpty)
          'query: ${_formatData(options.queryParameters)}',
        if (options.headers.isNotEmpty)
          'headers: ${_formatData(_maskHeaders(options.headers))}',
        if (options.data != null) 'body: ${_formatData(options.data)}',
      ],
    );
    super.onRequest(options, handler);
  }

  @override
  void onResponse(Response<dynamic> response, ResponseInterceptorHandler handler) {
    _printBlock(
      [
        'RESPONSE',
        '${response.requestOptions.method} ${response.requestOptions.baseUrl}${response.requestOptions.path}',
        'statusCode: ${response.statusCode ?? 'N/A'}',
        'responseBody: ${_formatData(response.data)}',
      ],
    );
    super.onResponse(response, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _printBlock(
      [
        'ERROR',
        '${err.requestOptions.method} ${err.requestOptions.baseUrl}${err.requestOptions.path}',
        'statusCode: ${err.response?.statusCode ?? 'N/A'}',
        'message: ${err.message}',
        'responseBody: ${_formatData(err.response?.data)}',
      ],
    );
    super.onError(err, handler);
  }

  static Map<String, dynamic> _maskHeaders(Map<String, dynamic> headers) {
    return headers.map((key, value) {
      if (key.toLowerCase() == 'authorization') {
        final rawValue = value?.toString() ?? '';
        if (rawValue.length <= 16) {
          return MapEntry(key, '***');
        }
        return MapEntry(
          key,
          '${rawValue.substring(0, 12)}...${rawValue.substring(rawValue.length - 4)}',
        );
      }
      return MapEntry(key, value);
    });
  }

  static String _formatData(dynamic data) {
    if (data == null) {
      return 'null';
    }
    if (data is String) {
      return data;
    }
    try {
      return _prettyEncoder.convert(data);
    } catch (_) {
      return data.toString();
    }
  }

  static void _printBlock(List<String> lines) {
    final message = StringBuffer()
      ..writeln('========== API LOG ==========');
    for (final line in lines) {
      message.writeln(line);
    }
    message.write('=============================');

    final chunks = message.toString().split('\n');
    for (final chunk in chunks) {
      debugPrint(chunk);
    }
  }
}
