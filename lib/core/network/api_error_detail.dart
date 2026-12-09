import 'package:dio/dio.dart';

import '../error/app_failure.dart';
import 'user_facing_error.dart';

/// Текст ошибки API, который сервер уже написал для человека.
///
/// Понимает `detail` строкой, списком pydantic-ошибок и объектом
/// `{code, message}` (разделы «Вакансии», «Поздравления», «Проверки»).
String? apiErrorDetail(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is! Map) return null;
  final detail = data['detail'];
  if (detail is String && detail.trim().isNotEmpty) return detail.trim();
  if (detail is Map) {
    final message = detail['message']?.toString().trim();
    if (message != null && message.isNotEmpty) return message;
  }
  if (detail is List) {
    for (final item in detail) {
      if (item is Map && item['msg'] != null) {
        final msg = item['msg'].toString().trim();
        if (msg.isNotEmpty) return msg;
      }
    }
  }
  return null;
}

/// Машинный код ошибки из `detail: {code, message}`, если сервер его дал.
String? apiErrorCode(Object error) {
  if (error is! DioException) return null;
  final data = error.response?.data;
  if (data is! Map) return null;
  final detail = data['detail'];
  if (detail is! Map) return null;
  final code = detail['code']?.toString().trim();
  return code == null || code.isEmpty ? null : code;
}

/// [codeKeys]: известные коды сервера → ключи каталога (свой текст вместо
/// серверного, например `bad_phone` → «неверный номер»).
RepositoryFailure repositoryFailure(
  Object error, {
  String fallback = ErrorKeys.loadFailed,
  Map<String, String> codeKeys = const {},
}) {
  final code = apiErrorCode(error);
  final mapped = code == null ? null : codeKeys[code];
  if (mapped != null) return RepositoryFailure(mapped);
  final detail = apiErrorDetail(error);
  if (detail != null) return RepositoryFailure(detail);
  return RepositoryFailure(userFacingError(error, fallback: fallback));
}
