import 'loyalty_models.dart';

abstract class LoyaltyRepository {
  Future<LoyaltyProgramState> program();

  Future<LoyaltyProgram> createProgram({
    required String title,
    required String slug,
  });

  Future<LoyaltyProgram> updateProgram({String? title, bool? enabled});

  Future<void> saveConfig({
    required Map<String, dynamic> payload,
    String? effectiveFrom,
    String? note,
  });

  Future<List<LoyaltyConfigVersion>> configVersions();

  Future<void> rollbackConfig(int versionId, {String? note});

  Future<LoyaltyTerminal> createTerminal({
    required String name,
    required String formatCode,
    String? onecRegister,
    int? posRegisterId,
    String? posSystem,
  });

  Future<LoyaltyTerminal> updateTerminal(
    int id, {
    String? name,
    String? formatCode,
    bool? isActive,
    bool? coinEnabled,
    String? onecRegister,
    int? posRegisterId,
    String? posSystem,
  });

  Future<List<String>> onecRegisters();

  Future<List<PosRegisterLite>> posRegisters();

  Future<LoyaltyPosState> identify({
    required int terminalId,
    required String code,
  });

  Future<LoyaltyPosState> price(
    int previewId, {
    required String amount,
    required String billExtId,
    String? excludedAmount,
    String? cardAmount,
    bool wholesale = false,
  });

  Future<LoyaltyPosState> preview(int id);

  Future<LoyaltyPosState> suggestCoin(int id);

  Future<LoyaltyPosState> suggestRound(int id);

  Future<void> cancelPreview(int id);

  Future<Map<String, dynamic>> commit(
    int id, {
    required String key,
    required double expectedCash,
    required double expectedCoupon,
  });

  Future<Map<String, dynamic>> returnBill({
    required int terminalId,
    required String billExtId,
    String? amount,
    String? note,
  });

  Future<Map<String, dynamic>> startSms({
    required int terminalId,
    required String phone,
  });

  Future<LoyaltyPosState> confirmSms({
    required int terminalId,
    required String phone,
    required String code,
  });

  Future<void> lateAccrual({
    required int terminalId,
    required String phone,
    required String billExtId,
    required String amount,
    required String day,
  });

  Future<List<LoyaltyBillRow>> bills({int? terminalId});

  Future<LoyaltyMembersPage> members(MemberQuery query);

  Future<LoyaltyMemberCard> member(int id);

  Future<LoyaltyMember?> memberByClient(int clientId);

  Future<LoyaltyMember> updateMember(
    int id, {
    String? birthDate,
    String? reason,
    String? country,
    bool? isStaff,
  });

  Future<LoyaltyMember> saveMemberSizes(
    int id, {
    String? shoeSize,
    String? pantsSize,
    String? topSize,
  });

  Future<double> adjustMember(
    int id, {
    required String amount,
    required String reason,
  });

  Future<void> setWholesale(
    int id, {
    required String action,
    required String reason,
  });

  Future<LoyaltySegmentCard> memberSegment(int id);

  Future<MemberPurchasesPage> memberPurchases(
    int id, {
    String? q,
    String? fmt,
    int? beforeId,
  });

  Future<MemberAbc> memberAbc(
    int id, {
    int window = 90,
    String by = 'product',
    String metric = 'amount',
    bool includeExcluded = false,
  });

  Future<void> sendTestMessage(int memberId);

  Future<List<LoyaltyProductHit>> searchProducts(String q);

  Future<List<LoyaltyProductGroup>> productGroups();

  Future<List<LoyaltyBirthday>> birthdays({
    int days = 30,
    int? status,
    String? fmt,
  });

  Future<List<LoyaltyMessageRow>> messages({int page = 1});

  Future<LoyaltyMessageSummary> messageSummary();

  Future<List<LoyaltyTemplate>> messageTemplates();

  Future<String> previewMessageTemplate({
    required String kind,
    required String locale,
    required String body,
  });

  Future<LoyaltyTemplate> saveMessageTemplate({
    required String kind,
    required String locale,
    required String body,
    String? note,
  });

  Future<List<LoyaltyTemplateVersion>> messageTemplateVersions({
    required String kind,
    required String locale,
  });

  Future<List<LoyaltyBroadcastRow>> broadcasts();

  Future<BroadcastPreview> previewBroadcast({
    required Map<String, dynamic> filters,
    required String textTj,
    required String textRu,
  });

  Future<void> sendBroadcast({
    required Map<String, dynamic> filters,
    required String textTj,
    required String textRu,
    required String clientKey,
  });

  // ---------------------------------------------------------------- акции по размерам

  Future<SizeOffersPage> sizeOffers({required String status, int? beforeId});

  Future<SizeOfferDetail> sizeOffer(int id);

  Future<int> previewSizeOffer({
    required String category,
    required List<String> targetSizes,
  });

  Future<SizeOfferCreateResult> createSizeOffer({
    required List<int> fileBytes,
    required String fileName,
    required String type,
    required String category,
    required List<String> targetSizes,
    required String title,
    required String description,
    required String originalPrice,
    required String discountPrice,
    required int validHours,
    required String requestId,
  });

  Future<void> soldOutSizeOffer(int id);

  Future<OfferCodeView> fetchOfferCode(String code);

  Future<OfferCodeView> issueOfferCode(String code);

  // ---------------------------------------------------------------- розыгрыши

  Future<List<RaffleRow>> raffles();

  Future<RaffleDetail> raffle(int id);

  Future<RaffleDetail> createRaffle(RaffleInput input);

  Future<RaffleDetail> updateRaffle(int id, Map<String, dynamic> input);

  Future<void> deleteRaffle(int id);

  Future<RaffleDetail> drawRaffle(int id);

  Future<RaffleCodesPage> raffleCodes(
    int id, {
    String? q,
    String? state,
    int? beforeId,
  });

  // ---------------------------------------------------------------- обращения

  Future<LoyaltyClaimsPage> claims({String status = 'open', int page = 1});

  Future<LoyaltyClaimDetail> claim(int id);

  Future<LoyaltyClaimRow> answerClaim(
    int id, {
    required String decision,
    required String text,
    required bool reverse,
  });

  // ---------------------------------------------------------------- 1С подключения, API и журнал

  Future<Map<String, OnecConnection>> onecConnections();

  Future<OnecConnection> saveOnecConnection(
    String fmt, {
    required String url,
    required String login,
    String? password,
  });

  Future<void> resetOnecConnection(String fmt);

  Future<OnecCheckResult> checkOnecConnection(String fmt);

  Future<OnecApiState> onecApi();

  Future<OnecApiKey> createOnecApiKey(String name);

  Future<OnecApiKey> revokeOnecApiKey(int id);

  Future<OnecApiState> addOnecApiPoint({
    required String organization,
    required String shop,
    int? terminalId,
  });

  Future<OnecApiState> bindOnecApiPoint(int id, int? terminalId);

  Future<OnecApiState> deleteOnecApiPoint(int id);

  Future<OnecLogPage> onecLog({
    String? q,
    String? method,
    bool errors = false,
    int? beforeId,
  });

  Future<OnecLogEntryFull> onecLogEntry(int id);

  // ---------------------------------------------------------------- отчёты и финансы

  Future<LoyaltyDashboard> dashboard({String? from, String? to});

  Future<List<IdentifiedSlice>> identified({String? from, String? to});

  Future<LoyaltyFinanceSummary> financeSummary();

  Future<LoyaltyGiftsReport> giftsReport({String? from, String? to});

  Future<ProductsReport> productsReport({
    required String dFrom,
    required String dTo,
    String by = 'product',
    String metric = 'amount',
    int? status,
    String? fmt,
    int limit = 100,
  });

  Future<List<PairRow>> pairsReport({
    required String dFrom,
    required String dTo,
    String? fmt,
  });

  Future<ItemsQuality> itemsQualityReport({String? from, String? to});

  Future<LoyaltyCostReport> costReport({String? day});

  Future<LoyaltyDebtsReport> debtsReport();

  Future<LoyaltySuspiciousReport> suspiciousReport({String? from, String? to});

  Future<LoyaltyOnecChecksReport> onecChecksReport(String day);

  Future<LoyaltyOnecChecksReport> syncOnecChecks(String day);
}
