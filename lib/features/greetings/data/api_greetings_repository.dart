import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_detail.dart';
import '../../../core/network/user_facing_error.dart';
import '../../jobs/domain/jobs_models.dart' show jMap;
import '../domain/greetings_models.dart';
import '../domain/greetings_repository.dart';

/// Коды сервера → свой текст (как на вебе).
const _greetingsCodeKeys = <String, String>{
  'bad_phone': 'greetings_phones_bad_short',
  'too_many': 'greetings_phones_full',
};

/// `/network/birthday` и `/network/doc-checks*`.
class ApiGreetingsRepository implements GreetingsRepository {
  ApiGreetingsRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  Future<T> _call<T>(
    Future<T> Function() action, {
    required String fallback,
  }) async {
    try {
      return await action();
    } catch (error) {
      if (error is AppFailure || error is DocPhotoException) rethrow;
      throw repositoryFailure(
        error,
        fallback: fallback,
        codeKeys: _greetingsCodeKeys,
      );
    }
  }

  @override
  Future<BdaySwitch> birthday() => _call(() async {
    final response = await _dio.get<dynamic>('/network/birthday');
    return BdaySwitch.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<BdaySwitch> saveBirthday({
    required bool chatLive,
    required bool bdayLive,
    required List<String> testPhones,
  }) => _call(() async {
    final response = await _dio.put<dynamic>(
      '/network/birthday',
      data: {
        'chat_live': chatLive,
        'bday_live': bdayLive,
        'test_phones': testPhones,
      },
    );
    return BdaySwitch.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<DocCheckList> docChecks(String status) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/network/doc-checks',
      queryParameters: {'status': status == 'all' ? 'all' : 'disputed'},
    );
    return DocCheckList.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<DocCheckView> docCheck(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/network/doc-checks/${_id(id)}');
    return DocCheckView.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<Uint8List> docCheckPhoto(int id) async {
    try {
      final response = await _dio.get<List<int>>(
        '/network/doc-checks/${_id(id)}/photo',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(response.data ?? const []);
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      throw DocPhotoException(
        status == 410
            ? DocPhotoProblem.purged
            : status == 503
            ? DocPhotoProblem.noKey
            : DocPhotoProblem.failed,
      );
    } on AppFailure {
      throw const DocPhotoException(DocPhotoProblem.failed);
    }
  }

  @override
  Future<DocCheckView> decideDocCheck(
    int id, {
    required String action,
    String? birthDate,
    String? reason,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/network/doc-checks/${_id(id)}/decide',
      data: {
        'action': action,
        if (birthDate != null) 'birth_date': birthDate,
        if (reason != null) 'reason': reason,
      },
    );
    return DocCheckView.fromJson(jMap(response.data));
  }, fallback: 'doccheck_error');
}

int _id(int value) {
  if (value <= 0) {
    throw RepositoryFailure(ErrorKeys.invalidId, debugMessage: 'id=$value');
  }
  return value;
}
