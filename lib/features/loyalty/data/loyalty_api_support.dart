import 'package:dio/dio.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/network/api_error_detail.dart';

/// Ошибка сервера вида `detail = {code, message}` (чаты, проверки, подарки).
({String? code, String? message, int? status}) apiErrorCode(Object error) {
  if (error is! DioException) return (code: null, message: null, status: null);
  final status = error.response?.statusCode;
  final data = error.response?.data;
  if (data is Map && data['detail'] is Map) {
    final detail = data['detail'] as Map;
    final code = detail['code']?.toString();
    final message = detail['message']?.toString().trim();
    return (
      code: code,
      message: message == null || message.isEmpty ? null : message,
      status: status,
    );
  }
  return (code: null, message: null, status: status);
}

/// Единая граница ошибок новых репозиториев лояльности: текст сервера —
/// как есть, остальное — ключ локализации через `userFacingError`.
Future<T> loyaltyApiCall<T>(
  Future<T> Function() action, {
  required String fallback,
}) async {
  try {
    return await action();
  } catch (error) {
    // Свои типизированные исключения (чат закрыт, фото удалено) — как есть.
    if (error is AppFailure ||
        (error is Exception &&
            error is! DioException &&
            error is! FormatException)) {
      rethrow;
    }
    final coded = apiErrorCode(error);
    if (coded.message != null) {
      throw RepositoryFailure(coded.message!, debugMessage: coded.code);
    }
    final failure = repositoryFailure(error, fallback: fallback);
    if (coded.code != null) {
      throw RepositoryFailure(failure.translationKey, debugMessage: coded.code);
    }
    throw failure;
  }
}

Map<String, dynamic> asJsonMap(dynamic data) =>
    data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

List<Map<String, dynamic>> asJsonList(dynamic data) {
  if (data is! List) return const [];
  return [
    for (final item in data)
      if (item is Map) Map<String, dynamic>.from(item),
  ];
}

String? cleanText(String? value) {
  final t = value?.trim();
  return t == null || t.isEmpty ? null : t;
}
