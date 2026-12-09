import 'dart:typed_data';

import 'jobs_models.dart';

/// «Кадры → Вакансии» магазина: профиль компании, вакансии, чаты с соискателями.
abstract class JobsRepository {
  Future<JobPartnerPayload> partner();

  Future<JobPartnerPayload> savePartner({
    required String name,
    required String about,
    String? city,
    String? logoPath,
  });

  Future<List<Vacancy>> vacancies();

  Future<Vacancy> createVacancy(Map<String, dynamic> input);

  Future<Vacancy> updateVacancy(int id, Map<String, dynamic> input);

  Future<Vacancy> vacancyAction(int id, VacancyAction action);

  /// Заявка на продвижение: kind = raise | pin.
  Future<void> requestPromo(int id, {required String kind, required int days});

  Future<List<JobThread>> chats();

  Future<int> chatsUnread();

  Future<JobMessagesPage> messages(int threadId);

  Future<JobMessage> sendMessage(int threadId, String text);

  /// kind = photo | file | voice.
  Future<JobMessage> sendFile(
    int threadId, {
    required Uint8List bytes,
    required String filename,
    required String kind,
  });

  Future<void> readChat(int threadId);

  Future<void> complainChat(int threadId, String reason);

  Future<void> blockMember(int memberId, {required bool blocked});

  /// ИИ-выжимка резюме/файла. null — выжимки нет (причина в [reason]).
  Future<({String? summary, String? reason})> fileSummary(int fileId);

  /// Скачать файл чата по подписанной ссылке.
  Future<Uint8List> downloadFile(String url);
}

/// «Вакансии» владельца сети: переключатель, модерация, компании, жалобы,
/// продвижение, баны, метрики (`/network/jobs/*`).
abstract class NetworkJobsRepository {
  Future<JobsSettings> settings();

  Future<JobsSettings> saveSettings({
    required bool jobsEnabled,
    required String promoPrices,
  });

  Future<List<OwnerPartner>> partners();

  Future<void> patchPartner(
    int storeId, {
    bool? verified,
    bool? blocked,
    String? blockedReason,
  });

  Future<List<QueueItem>> queue();

  Future<void> approve(int vacancyId);

  Future<void> reject(int vacancyId, String reason);

  Future<List<PromoRequest>> promo();

  Future<void> decidePromo(int id, {required bool done, String? note});

  Future<List<JobComplaint>> complaints();

  Future<void> decideComplaint(
    int id, {
    required bool accept,
    required bool restore,
    String? note,
  });

  Future<List<JobBan>> bans();

  Future<void> addBan({int? memberId, int? storeId, required String reason});

  Future<void> liftBan(int id);

  Future<JobsMetrics> metrics({int days = 30});
}
