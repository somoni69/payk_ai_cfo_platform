import 'integrations_models.dart';

abstract class IntegrationsRepository {
  Future<List<IntegrationInfo>> getIntegrationsStatus({
    bool forceRefresh = false,
  });
  Future<List<SyncLog>> getSyncLogs({bool forceRefresh = false});
  Future<SyncResult> triggerSync(String system);
  Future<SmsTestResult> testSms(String phone);
  Future<SmsLogPage> getSmsLog({
    String? q,
    bool failedOnly = false,
    int? beforeId,
    int limit = 50,
  });
  Future<AiProbeResult> testAi();
  Future<TelegramLinkInfo> getTelegramLink();
}
