import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/error/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_detail.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/jobs_models.dart';
import '../domain/jobs_repository.dart';

Future<T> _call<T>(
  Future<T> Function() action, {
  required String fallback,
}) async {
  try {
    return await action();
  } catch (error) {
    if (error is AppFailure) rethrow;
    // Сервер раздела пишет detail = {code, message} — показываем message.
    throw repositoryFailure(error, fallback: fallback);
  }
}

List<Map<String, dynamic>> _rows(Object? data) => jList(data);

/// `/hr/vacancies`, `/hr/job-partner`, `/hr/job-chats`, `/hr/job-blocks`,
/// `/hr/job-files` — кабинет магазина.
class ApiJobsRepository implements JobsRepository {
  ApiJobsRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  @override
  Future<JobPartnerPayload> partner() => _call(() async {
    final response = await _dio.get<dynamic>('/hr/job-partner');
    return JobPartnerPayload.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<JobPartnerPayload> savePartner({
    required String name,
    required String about,
    String? city,
    String? logoPath,
  }) => _call(() async {
    final response = await _dio.put<dynamic>(
      '/hr/job-partner',
      data: {'name': name, 'about': about, 'city': city, 'logo_path': logoPath},
    );
    return JobPartnerPayload.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<Vacancy>> vacancies() => _call(() async {
    final response = await _dio.get<dynamic>('/hr/vacancies');
    return [for (final row in _rows(response.data)) Vacancy.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<Vacancy> createVacancy(Map<String, dynamic> input) => _call(() async {
    final response = await _dio.post<dynamic>('/hr/vacancies', data: input);
    return Vacancy.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<Vacancy> updateVacancy(int id, Map<String, dynamic> input) =>
      _call(() async {
        final response = await _dio.patch<dynamic>(
          '/hr/vacancies/${_id(id)}',
          data: input,
        );
        return Vacancy.fromJson(jMap(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<Vacancy> vacancyAction(int id, VacancyAction action) =>
      _call(() async {
        final response = await _dio.post<dynamic>(
          '/hr/vacancies/${_id(id)}/${action.name}',
        );
        return Vacancy.fromJson(jMap(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> requestPromo(
    int id, {
    required String kind,
    required int days,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/hr/vacancies/${_id(id)}/promo',
      data: {'kind': kind, 'days': days},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<JobThread>> chats() => _call(() async {
    final response = await _dio.get<dynamic>('/hr/job-chats');
    return [for (final row in _rows(response.data)) JobThread.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<int> chatsUnread() => _call(() async {
    final response = await _dio.get<dynamic>('/hr/job-chats/unread');
    return jInt(jMap(response.data)['unread']);
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<JobMessagesPage> messages(int threadId) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/hr/job-chats/${_id(threadId)}/messages',
    );
    return JobMessagesPage.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<JobMessage> sendMessage(int threadId, String text) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/hr/job-chats/${_id(threadId)}/messages',
      data: {'text': text},
    );
    return JobMessage.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<JobMessage> sendFile(
    int threadId, {
    required Uint8List bytes,
    required String filename,
    required String kind,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/hr/job-chats/${_id(threadId)}/files',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: filename),
        'kind': kind,
      }),
    );
    return JobMessage.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> readChat(int threadId) => _call(() async {
    await _dio.post<dynamic>('/hr/job-chats/${_id(threadId)}/read');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> complainChat(int threadId, String reason) => _call(() async {
    await _dio.post<dynamic>(
      '/hr/job-chats/${_id(threadId)}/complaint',
      data: {'reason': reason},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> blockMember(int memberId, {required bool blocked}) =>
      _call(() async {
        final path = '/hr/job-blocks/${_id(memberId)}';
        if (blocked) {
          await _dio.put<dynamic>(path);
        } else {
          await _dio.delete<dynamic>(path);
        }
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<({String? summary, String? reason})> fileSummary(int fileId) =>
      _call(() async {
        final response = await _dio.post<dynamic>(
          '/hr/job-files/${_id(fileId)}/summary',
        );
        final data = jMap(response.data);
        return (summary: jStr(data['summary']), reason: jStr(data['reason']));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<Uint8List> downloadFile(String url) => _call(() async {
    final response = await _dio.get<List<int>>(
      resolveJobFileUrl(_dio.options.baseUrl, url),
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data ?? const []);
  }, fallback: ErrorKeys.loadFailed);
}

/// «/api/jobs-files/…» подписан сервером: берём origin API, путь — как есть.
String resolveJobFileUrl(String baseUrl, String url) {
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final base = Uri.tryParse(baseUrl);
  if (base == null || !base.hasScheme) return url;
  return '${base.origin}${url.startsWith('/') ? url : '/$url'}';
}

/// `/network/jobs/*` — модерация владельца сети.
class ApiNetworkJobsRepository implements NetworkJobsRepository {
  ApiNetworkJobsRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  @override
  Future<JobsSettings> settings() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/settings');
    return JobsSettings.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<JobsSettings> saveSettings({
    required bool jobsEnabled,
    required String promoPrices,
  }) => _call(() async {
    final response = await _dio.put<dynamic>(
      '/network/jobs/settings',
      data: {'jobs_enabled': jobsEnabled, 'promo_prices': promoPrices},
    );
    return JobsSettings.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<OwnerPartner>> partners() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/partners');
    return [for (final row in _rows(response.data)) OwnerPartner.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> patchPartner(
    int storeId, {
    bool? verified,
    bool? blocked,
    String? blockedReason,
  }) => _call(() async {
    await _dio.patch<dynamic>(
      '/network/jobs/partners/${_id(storeId)}',
      data: {
        if (verified != null) 'verified': verified,
        if (blocked != null) 'blocked': blocked,
        if (blocked != null) 'blocked_reason': blockedReason,
      },
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<QueueItem>> queue() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/queue');
    return [for (final row in _rows(response.data)) QueueItem.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> approve(int vacancyId) => _call(() async {
    await _dio.post<dynamic>(
      '/network/jobs/vacancies/${_id(vacancyId)}/approve',
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> reject(int vacancyId, String reason) => _call(() async {
    await _dio.post<dynamic>(
      '/network/jobs/vacancies/${_id(vacancyId)}/reject',
      data: {'reason': reason},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<PromoRequest>> promo() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/promo');
    return [for (final row in _rows(response.data)) PromoRequest.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> decidePromo(int id, {required bool done, String? note}) =>
      _call(() async {
        await _dio.post<dynamic>(
          '/network/jobs/promo/${_id(id)}/decide',
          data: {'done': done, 'note': note},
        );
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<JobComplaint>> complaints() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/complaints');
    return [for (final row in _rows(response.data)) JobComplaint.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> decideComplaint(
    int id, {
    required bool accept,
    required bool restore,
    String? note,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/network/jobs/complaints/${_id(id)}/decide',
      data: {'accept': accept, 'restore': restore, 'note': note},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<JobBan>> bans() => _call(() async {
    final response = await _dio.get<dynamic>('/network/jobs/bans');
    return [for (final row in _rows(response.data)) JobBan.fromJson(row)];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> addBan({int? memberId, int? storeId, required String reason}) =>
      _call(() async {
        await _dio.post<dynamic>(
          '/network/jobs/bans',
          data: {
            if (memberId != null) 'member_id': memberId,
            if (storeId != null) 'store_id': storeId,
            'reason': reason,
          },
        );
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> liftBan(int id) => _call(() async {
    await _dio.delete<dynamic>('/network/jobs/bans/${_id(id)}');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<JobsMetrics> metrics({int days = 30}) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/network/jobs/metrics',
      queryParameters: {'days': days},
    );
    return JobsMetrics.fromJson(jMap(response.data));
  }, fallback: ErrorKeys.loadFailed);
}

int _id(int value) {
  if (value <= 0) {
    throw RepositoryFailure(ErrorKeys.invalidId, debugMessage: 'id=$value');
  }
  return value;
}
