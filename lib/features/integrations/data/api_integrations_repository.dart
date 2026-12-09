import '../../../core/network/api_client.dart';
import '../../../core/network/user_facing_error.dart';
import '../../../core/network/expiring_request_cache.dart';
import '../domain/integrations_models.dart';
import '../domain/integrations_repository.dart';
import '../../../core/error/app_failure.dart';

class ApiIntegrationsRepository implements IntegrationsRepository {
  final ApiClient _apiClient = ApiClient();
  final _statusCache = ExpiringRequestCache<List<IntegrationInfo>>();
  final _logsCache = ExpiringRequestCache<List<SyncLog>>();

  @override
  Future<List<IntegrationInfo>> getIntegrationsStatus({
    bool forceRefresh = false,
  }) => _statusCache.get(_fetchStatus, forceRefresh: forceRefresh);

  Future<List<IntegrationInfo>> _fetchStatus() async {
    try {
      final response = await _apiClient.dio.get('/integrations/status');
      final list = response.data as List<dynamic>;

      return list.map((item) {
        final map = item as Map<String, dynamic>;
        return IntegrationInfo(
          system: map['system'] ?? '',
          name: map['name'] ?? '',
          available: map['available'] ?? false,
          canSync: map['can_sync'] ?? false,
        );
      }).toList();
    } catch (e) {
      throw RepositoryFailure(
        userFacingError(e, fallback: ErrorKeys.loadFailed),
      );
    }
  }

  @override
  Future<List<SyncLog>> getSyncLogs({bool forceRefresh = false}) =>
      _logsCache.get(_fetchLogs, forceRefresh: forceRefresh);

  Future<List<SyncLog>> _fetchLogs() async {
    try {
      final response = await _apiClient.dio.get('/integrations/logs');
      final dynamic responseData = response.data;
      final List<dynamic> list = responseData is Map<String, dynamic>
          ? (responseData['items'] as List<dynamic>? ?? [])
          : (responseData as List<dynamic>? ?? []);

      return list.map((item) {
        final map = item as Map<String, dynamic>;
        return SyncLog(
          id: (map['id'] ?? '').toString(),
          system: map['system'] ?? '',
          direction: map['direction'] ?? 'inflow',
          success: map['success'] ?? false,
          records: _int(map['records']),
          message: map['message'],
          finishedAt: DateTime.tryParse(map['finished_at']?.toString() ?? ''),
          createdAt:
              DateTime.tryParse(map['created_at']?.toString() ?? '') ??
              DateTime.now(),
        );
      }).toList();
    } catch (e) {
      throw RepositoryFailure(
        userFacingError(e, fallback: ErrorKeys.loadFailed),
      );
    }
  }

  @override
  Future<SyncResult> triggerSync(String system) async {
    try {
      final response = await _apiClient.dio.post('/integrations/sync/$system');
      final map = response.data as Map<String, dynamic>;
      _statusCache.invalidate();
      _logsCache.invalidate();

      return SyncResult(
        system: map['system'] ?? system,
        success: map['success'] ?? false,
        records: _int(map['records']),
        message: map['message'] ?? '',
      );
    } catch (e) {
      throw RepositoryFailure(userFacingError(e, fallback: ErrorKeys.generic));
    }
  }

  @override
  Future<SmsTestResult> testSms(String phone) async {
    try {
      final response = await _apiClient.dio.post(
        '/integrations/sms/test',
        queryParameters: {'phone': phone},
      );
      final map = response.data as Map<String, dynamic>;
      return SmsTestResult.fromJson(map, phone);
    } catch (e) {
      throw RepositoryFailure(userFacingError(e, fallback: ErrorKeys.generic));
    }
  }

  @override
  Future<SmsLogPage> getSmsLog({
    String? q,
    bool failedOnly = false,
    int? beforeId,
    int limit = 50,
  }) async {
    try {
      final digits = (q ?? '').replaceAll(RegExp(r'\D'), '');
      final response = await _apiClient.dio.get<dynamic>(
        '/integrations/sms/log',
        queryParameters: <String, dynamic>{
          'limit': limit,
          if (digits.isNotEmpty) 'q': digits,
          if (failedOnly) 'failed': true,
          'before_id': ?beforeId,
        },
      );
      final data = response.data;
      return SmsLogPage.fromJson(
        data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{},
      );
    } catch (e) {
      throw RepositoryFailure(
        userFacingError(e, fallback: ErrorKeys.loadFailed),
      );
    }
  }

  @override
  Future<AiProbeResult> testAi() async {
    try {
      final response = await _apiClient.dio.post('/integrations/ai/test');
      final map = response.data as Map<String, dynamic>;
      return AiProbeResult.fromJson(map);
    } catch (e) {
      throw RepositoryFailure(userFacingError(e, fallback: ErrorKeys.generic));
    }
  }

  @override
  Future<TelegramLinkInfo> getTelegramLink() async {
    try {
      final response = await _apiClient.dio.get(
        '/integrations/telegram/link/me',
      );
      final map = response.data as Map<String, dynamic>;
      return TelegramLinkInfo.fromJson(map);
    } catch (e) {
      throw RepositoryFailure(
        userFacingError(e, fallback: ErrorKeys.loadFailed),
      );
    }
  }
}

int _int(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? 0;
}
