import 'loyalty_models.dart';

/// Разделы лояльности, перенесённые из веба поверх [LoyaltyRepository]:
/// подарки на кассе, личные подарки, проверка документов, календарь
/// именинников, проверка победителей и сотрудники розыгрышей, карточка
/// клиента, прогноз рассылки и сравнение версий настроек.
abstract class LoyaltyCareRepository {
  // ---------------------------------------------------------------- подарки на кассе

  /// «Применить подарок» / «Убрать»: расчёт пересчитывается.
  Future<LoyaltyPosState> applyGift(int previewId, {required bool apply});

  /// «Выдать торт» по заказу iiko: подарок выдан, чек ПАЙК не создаётся.
  Future<GiftItemResult> giveGiftItem(
    int previewId, {
    required double orderSum,
    required String checkNo,
  });

  /// Отмена выдачи торта (кассир — 30 минут).
  Future<String> undoGiftItem(int couponId);

  // ---------------------------------------------------------------- личные подарки

  Future<PersonalGiftView> sendPersonalGift(PersonalGiftInput input);

  Future<List<LoyaltyProductHit>> searchPersonalGiftProducts(String q);

  /// Фото подарка: путь «files/…» из `/files/upload` (только картинки).
  Future<String> uploadGiftPhoto({
    required List<int> bytes,
    required String fileName,
  });

  Future<PersonalGiftsReport> personalGifts({
    String? from,
    String? to,
    String? status,
  });

  Future<PersonalGiftView> cancelPersonalGift(int id);

  /// «Выдать» на кассе; уже выдан/отменён/просрочен — 409 с кодом.
  Future<PersonalGiftPickResult> pickPersonalGift(int previewId);

  // ---------------------------------------------------------------- проверка документов

  Future<DocCheckAccess> docCheckAccess();

  Future<DocCheckList> docChecks(String status);

  Future<DocCheckView> docCheck(int id);

  /// Фото документа (байты). Ошибки — [DocPhotoException].
  Future<List<int>> docCheckPhoto(int id);

  Future<DocCheckView> decideDocCheck(
    int id, {
    required String action,
    String? birthDate,
    String? reason,
  });

  Future<List<DocChecker>> docCheckers();

  Future<List<DocChecker>> saveDocCheckers(List<int> userIds);

  // ---------------------------------------------------------------- календарь именинников

  Future<BirthdayCalendar> birthdayCalendar({
    required String month,
    int? status,
    String? fmt,
  });

  Future<BirthdayDay> birthdayDay({
    required String date,
    int? status,
    String? fmt,
  });

  // ---------------------------------------------------------------- розыгрыши

  Future<RaffleDetail> confirmRaffleWinner(int raffleId, int winnerId);

  Future<RaffleDetail> rejectRaffleWinner(
    int raffleId,
    int winnerId, {
    required String reason,
  });

  Future<RaffleBackfill> backfillRaffle(int raffleId, {required bool apply});

  Future<RaffleIssuesPage> raffleIssues(
    int raffleId, {
    String? q,
    String? state,
    int? beforeId,
  });

  Future<RaffleStaffView> raffleStaff();

  Future<List<RaffleStaffRow>> searchRaffleStaff(String q);

  Future<RaffleStaffMarkResult> markRaffleStaff(
    int memberId, {
    bool? isStaff,
    bool? staffRelative,
  });

  // ---------------------------------------------------------------- клиент, рассылка, настройки

  Future<MemberCardSummary> memberCard(int memberId);

  /// Полный номер по кнопке «Показать»/«Позвонить» (пишется в журнал).
  Future<String> revealPhone(int memberId, {required String purpose});

  Future<LoyaltyForecast> messagesForecast();

  Future<List<LoyaltyConfigChange>> configDiff(int versionId, {int? against});
}
