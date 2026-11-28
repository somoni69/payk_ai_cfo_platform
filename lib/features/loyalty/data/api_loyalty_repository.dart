import 'package:dio/dio.dart';

// ignore_for_file: use_null_aware_elements

import '../../../core/error/app_failure.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_error_detail.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/loyalty_models.dart';
import '../domain/loyalty_repository.dart';

class ApiLoyaltyRepository implements LoyaltyRepository {
  ApiLoyaltyRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  Future<T> _call<T>(
    Future<T> Function() action, {
    required String fallback,
  }) async {
    try {
      return await action();
    } catch (error) {
      if (error is RepositoryFailure) rethrow;
      throw repositoryFailure(error, fallback: fallback);
    }
  }

  Map<String, dynamic> _map(dynamic data) =>
      data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{};

  @override
  Future<LoyaltyProgramState> program() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/program');
    return LoyaltyProgramState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyProgram> createProgram({
    required String title,
    required String slug,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/program',
      data: {'title': title.trim(), 'slug': slug.trim()},
    );
    return LoyaltyProgram.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyProgram> updateProgram({String? title, bool? enabled}) =>
      _call(() async {
        final response = await _dio.patch<dynamic>(
          '/loyalty/program',
          data: {
            if (title != null) 'title': title.trim(),
            if (enabled != null) 'enabled': enabled,
          },
        );
        return LoyaltyProgram.fromJson(_map(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> saveConfig({
    required Map<String, dynamic> payload,
    String? effectiveFrom,
    String? note,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/loyalty/config',
      data: {
        'payload': payload,
        if (effectiveFrom != null && effectiveFrom.isNotEmpty)
          'effective_from': effectiveFrom,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<LoyaltyConfigVersion>> configVersions() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/config/versions');
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          LoyaltyConfigVersion.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> rollbackConfig(int versionId, {String? note}) => _call(() async {
    await _dio.post<dynamic>(
      '/loyalty/config/versions/$versionId/rollback',
      data: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyTerminal> createTerminal({
    required String name,
    required String formatCode,
    String? onecRegister,
    int? posRegisterId,
    String? posSystem,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/terminals',
      data: {
        'name': name.trim(),
        'format_code': formatCode,
        if (onecRegister != null && onecRegister.isNotEmpty)
          'onec_register': onecRegister,
        if (posRegisterId != null && posRegisterId > 0)
          'pos_register_id': posRegisterId,
        if (posSystem != null && posSystem.isNotEmpty) 'pos_system': posSystem,
      },
    );
    return LoyaltyTerminal.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyTerminal> updateTerminal(
    int id, {
    String? name,
    String? formatCode,
    bool? isActive,
    bool? coinEnabled,
    String? onecRegister,
    int? posRegisterId,
    String? posSystem,
  }) => _call(() async {
    final response = await _dio.patch<dynamic>(
      '/loyalty/terminals/$id',
      data: {
        if (name != null) 'name': name.trim(),
        if (formatCode != null) 'format_code': formatCode,
        if (isActive != null) 'is_active': isActive,
        if (coinEnabled != null) 'coin_enabled': coinEnabled,
        if (onecRegister != null) 'onec_register': onecRegister,
        if (posRegisterId != null) 'pos_register_id': posRegisterId,
        if (posSystem != null && posSystem.isNotEmpty) 'pos_system': posSystem,
      },
    );
    return LoyaltyTerminal.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<String>> onecRegisters() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/onec/registers');
    final data = response.data;
    if (data is! List) return const [];
    return [for (final item in data) '$item'];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<PosRegisterLite>> posRegisters() => _call(() async {
    final response = await _dio.get<dynamic>('/cash/registers');
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          PosRegisterLite.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyPosState> identify({
    required int terminalId,
    required String code,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/identify',
      data: {'terminal_id': terminalId, 'code': code.trim()},
    );
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyPosState> price(
    int previewId, {
    required String amount,
    required String billExtId,
    String? excludedAmount,
    String? cardAmount,
    bool wholesale = false,
  }) => _call(() async {
    final response = await _dio.put<dynamic>(
      '/loyalty/pos/previews/$previewId',
      data: {
        'amount': amount,
        'bill_ext_id': billExtId.trim(),
        if (excludedAmount != null && excludedAmount.isNotEmpty)
          'excluded_amount': excludedAmount,
        if (cardAmount != null && cardAmount.isNotEmpty)
          'card_amount': cardAmount,
        'wholesale': wholesale,
      },
    );
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyPosState> preview(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/pos/previews/$id');
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyPosState> suggestCoin(int id) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/previews/$id/suggest-coin10',
    );
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyPosState> suggestRound(int id) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/previews/$id/suggest-round',
    );
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> cancelPreview(int id) => _call(() async {
    await _dio.post<dynamic>('/loyalty/pos/previews/$id/cancel');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<Map<String, dynamic>> commit(
    int id, {
    required String key,
    required double expectedCash,
    required double expectedCoupon,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/previews/$id/commit',
      data: {
        'expected_cash_to_pay': expectedCash.toStringAsFixed(2),
        'expected_coupon': expectedCoupon.toStringAsFixed(2),
      },
      options: Options(headers: {'Idempotency-Key': key}),
    );
    return _map(response.data);
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<Map<String, dynamic>> returnBill({
    required int terminalId,
    required String billExtId,
    String? amount,
    String? note,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/returns',
      data: {
        'terminal_id': terminalId,
        'bill_ext_id': billExtId.trim(),
        if (amount != null && amount.isNotEmpty) 'amount': amount,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return _map(response.data);
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<Map<String, dynamic>> startSms({
    required int terminalId,
    required String phone,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/sms/start',
      data: {'terminal_id': terminalId, 'phone': phone.trim()},
    );
    return _map(response.data);
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyPosState> confirmSms({
    required int terminalId,
    required String phone,
    required String code,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/sms/confirm',
      data: {
        'terminal_id': terminalId,
        'phone': phone.trim(),
        'code': code.trim(),
      },
    );
    return LoyaltyPosState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> lateAccrual({
    required int terminalId,
    required String phone,
    required String billExtId,
    required String amount,
    required String day,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/loyalty/pos/late',
      data: {
        'terminal_id': terminalId,
        'phone': phone.trim(),
        'bill_ext_id': billExtId.trim(),
        'amount': amount,
        'day': day,
      },
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<LoyaltyBillRow>> bills({int? terminalId}) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/pos/bills',
      queryParameters: {
        'limit': 20,
        if (terminalId != null) 'terminal_id': terminalId,
      },
    );
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          LoyaltyBillRow.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyMembersPage> members(MemberQuery query) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/members',
      queryParameters: {...query.filters(), 'page': query.page, 'size': 30},
    );
    return LoyaltyMembersPage.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyMemberCard> member(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/members/$id');
    return LoyaltyMemberCard.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyMember?> memberByClient(int clientId) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/by-client/$clientId');
    final raw = _map(response.data)['member'];
    if (raw is! Map) return null;
    return LoyaltyMember.fromJson(Map<String, dynamic>.from(raw));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyMember> updateMember(
    int id, {
    String? birthDate,
    String? reason,
    String? country,
    bool? isStaff,
  }) => _call(() async {
    final response = await _dio.patch<dynamic>(
      '/loyalty/members/$id',
      data: {
        if (birthDate != null && birthDate.isNotEmpty) 'birth_date': birthDate,
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
        if (country != null && country.trim().isNotEmpty)
          'country': country.trim(),
        if (isStaff != null) 'is_staff': isStaff,
      },
    );
    return LoyaltyMember.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyMember> saveMemberSizes(
    int id, {
    String? shoeSize,
    String? pantsSize,
    String? topSize,
  }) => _call(() async {
    final response = await _dio.patch<dynamic>(
      '/loyalty/members/$id/sizes',
      data: {
        'shoe_size': shoeSize ?? '',
        'pants_size': pantsSize ?? '',
        'top_size': topSize ?? '',
      },
    );
    return LoyaltyMember.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<double> adjustMember(
    int id, {
    required String amount,
    required String reason,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/members/$id/adjust',
      data: {'amount': amount, 'reason': reason.trim()},
    );
    return jsonNum(_map(response.data)['balance_after']);
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> setWholesale(
    int id, {
    required String action,
    required String reason,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/loyalty/members/$id/wholesale',
      data: {'action': action, 'reason': reason.trim()},
    );
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltySegmentCard> memberSegment(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/members/$id/segment');
    return LoyaltySegmentCard.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<MemberPurchasesPage> memberPurchases(
    int id, {
    String? q,
    String? fmt,
    int? beforeId,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/members/$id/purchases',
      queryParameters: {
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (fmt != null && fmt.isNotEmpty) 'fmt': fmt,
        if (beforeId != null) 'before_id': beforeId,
      },
    );
    return MemberPurchasesPage.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<MemberAbc> memberAbc(
    int id, {
    int window = 90,
    String by = 'product',
    String metric = 'amount',
    bool includeExcluded = false,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/members/$id/abc',
      queryParameters: {
        'window': window,
        'by': by,
        'metric': metric,
        'include_excluded': includeExcluded ? 'true' : 'false',
      },
    );
    return MemberAbc.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<void> sendTestMessage(int memberId) => _call(() async {
    await _dio.post<dynamic>('/loyalty/members/$memberId/test-message');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<LoyaltyProductHit>> searchProducts(String q) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/products/search',
      queryParameters: {'q': q.trim()},
    );
    final raw = response.data is Map ? response.data['items'] : response.data;
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LoyaltyProductHit.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<LoyaltyProductGroup>> productGroups() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/product-groups');
    final raw = response.data is Map ? response.data['items'] : response.data;
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LoyaltyProductGroup.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<LoyaltyBirthday>> birthdays({
    int days = 30,
    int? status,
    String? fmt,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/birthdays',
      queryParameters: {
        'days': days,
        if (status != null) 'status': status,
        if (fmt != null && fmt.isNotEmpty) 'fmt': fmt,
      },
    );
    final data = response.data;
    final raw = data is Map ? data['items'] : data;
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LoyaltyBirthday.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<LoyaltyMessageRow>> messages({int page = 1}) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/messages',
      queryParameters: {'page': page, 'size': 40},
    );
    final raw = _map(response.data)['items'];
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LoyaltyMessageRow.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyMessageSummary> messageSummary() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/messages/summary');
    return LoyaltyMessageSummary.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<LoyaltyTemplate>> messageTemplates() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/messages/templates');
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          LoyaltyTemplate.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<String> previewMessageTemplate({
    required String kind,
    required String locale,
    required String body,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/messages/templates/preview',
      data: {'kind': kind, 'locale': locale, 'body': body},
    );
    return '${_map(response.data)['text'] ?? ''}';
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<LoyaltyTemplate> saveMessageTemplate({
    required String kind,
    required String locale,
    required String body,
    String? note,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/messages/templates',
      data: {
        'kind': kind,
        'locale': locale,
        'body': body.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return LoyaltyTemplate.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<LoyaltyTemplateVersion>> messageTemplateVersions({
    required String kind,
    required String locale,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/messages/templates/$kind/$locale',
    );
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map)
          LoyaltyTemplateVersion.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<LoyaltyBroadcastRow>> broadcasts() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/broadcasts');
    final raw = response.data is Map ? response.data['items'] : response.data;
    if (raw is! List) return const [];
    return [
      for (final item in raw)
        if (item is Map)
          LoyaltyBroadcastRow.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<BroadcastPreview> previewBroadcast({
    required Map<String, dynamic> filters,
    required String textTj,
    required String textRu,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/broadcasts/preview',
      data: {
        'filters': filters,
        'text_tj': textTj.trim(),
        'text_ru': textRu.trim(),
      },
    );
    return BroadcastPreview.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> sendBroadcast({
    required Map<String, dynamic> filters,
    required String textTj,
    required String textRu,
    required String clientKey,
  }) => _call(() async {
    await _dio.post<dynamic>(
      '/loyalty/broadcasts',
      data: {
        'filters': filters,
        'text_tj': textTj.trim(),
        'text_ru': textRu.trim(),
        'client_key': clientKey,
      },
    );
  }, fallback: ErrorKeys.saveFailed);

  // ---------------------------------------------------------------- акции по размерам

  @override
  Future<SizeOffersPage> sizeOffers({required String status, int? beforeId}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/size-offers',
          queryParameters: {
            'status': status,
            'limit': 50,
            if (beforeId != null) 'before_id': beforeId,
          },
        );
        return SizeOffersPage.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<SizeOfferDetail> sizeOffer(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/size-offers/$id');
    return SizeOfferDetail.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<int> previewSizeOffer({
    required String category,
    required List<String> targetSizes,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/size-offers/preview',
      data: {'category': category, 'target_sizes': targetSizes},
    );
    return jsonInt(_map(response.data)['matched_clients_count']);
  }, fallback: ErrorKeys.loadFailed);

  @override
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
  }) => _call(() async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(fileBytes, filename: fileName),
      'type': type,
      'category': category,
      'target_sizes': targetSizes.join(','),
      'title': title.trim(),
      'description': description.trim(),
      'original_price': originalPrice,
      'discount_price': discountPrice,
      'valid_hours': '$validHours',
      'request_id': requestId,
    });
    final response = await _dio.post<dynamic>(
      '/loyalty/size-offers',
      data: form,
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    return SizeOfferCreateResult.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> soldOutSizeOffer(int id) => _call(() async {
    await _dio.post<dynamic>('/loyalty/size-offers/$id/sold-out');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OfferCodeView> fetchOfferCode(String code) => _call(() async {
    final encoded = Uri.encodeComponent(code);
    final response = await _dio.get<dynamic>(
      '/loyalty/size-offers/code/$encoded',
    );
    return OfferCodeView.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<OfferCodeView> issueOfferCode(String code) => _call(() async {
    final encoded = Uri.encodeComponent(code);
    final response = await _dio.post<dynamic>(
      '/loyalty/size-offers/code/$encoded/issue',
    );
    return OfferCodeView.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  // ---------------------------------------------------------------- розыгрыши

  @override
  Future<List<RaffleRow>> raffles() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/raffles');
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map) RaffleRow.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<RaffleDetail> raffle(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/raffles/$id');
    return RaffleDetail.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<RaffleDetail> createRaffle(RaffleInput input) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/raffles',
      data: input.toJson(),
    );
    return RaffleDetail.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<RaffleDetail> updateRaffle(int id, Map<String, dynamic> input) =>
      _call(() async {
        final response = await _dio.patch<dynamic>(
          '/loyalty/raffles/$id',
          data: input,
        );
        return RaffleDetail.fromJson(_map(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> deleteRaffle(int id) => _call(() async {
    await _dio.delete<dynamic>('/loyalty/raffles/$id');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<RaffleDetail> drawRaffle(int id) => _call(() async {
    final response = await _dio.post<dynamic>('/loyalty/raffles/$id/draw');
    return RaffleDetail.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<RaffleCodesPage> raffleCodes(
    int id, {
    String? q,
    String? state,
    int? beforeId,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/raffles/$id/codes',
      queryParameters: {
        'limit': 50,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (state != null && state.isNotEmpty) 'state': state,
        if (beforeId != null) 'before_id': beforeId,
      },
    );
    return RaffleCodesPage.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  // ---------------------------------------------------------------- обращения

  @override
  Future<LoyaltyClaimsPage> claims({String status = 'open', int page = 1}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/claims',
          queryParameters: {'status': status, 'page': page, 'size': 20},
        );
        return LoyaltyClaimsPage.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyClaimDetail> claim(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/claims/$id');
    return LoyaltyClaimDetail.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyClaimRow> answerClaim(
    int id, {
    required String decision,
    required String text,
    required bool reverse,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/claims/$id/answer',
      data: {'decision': decision, 'text': text.trim(), 'reverse': reverse},
    );
    return LoyaltyClaimRow.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  // ---------------------------------------------------------------- 1С подключения, API и журнал

  @override
  Future<Map<String, OnecConnection>> onecConnections() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/onec/connections');
    final map = _map(response.data);
    return {
      for (final e in map.entries)
        if (e.value is Map)
          e.key: OnecConnection.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          ),
    };
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<OnecConnection> saveOnecConnection(
    String fmt, {
    required String url,
    required String login,
    String? password,
  }) => _call(() async {
    final response = await _dio.put<dynamic>(
      '/loyalty/onec/connections/$fmt',
      data: {'url': url.trim(), 'login': login.trim(), 'password': password},
    );
    return OnecConnection.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> resetOnecConnection(String fmt) => _call(() async {
    await _dio.delete<dynamic>('/loyalty/onec/connections/$fmt');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecCheckResult> checkOnecConnection(String fmt) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/onec/connections/$fmt/check',
      options: Options(receiveTimeout: const Duration(seconds: 75)),
    );
    return OnecCheckResult.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<OnecApiState> onecApi() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/onec-api');
    return OnecApiState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<OnecApiKey> createOnecApiKey(String name) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/onec-api/keys',
      data: {'name': name.trim()},
    );
    return OnecApiKey.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecApiKey> revokeOnecApiKey(int id) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/onec-api/keys/$id/revoke',
    );
    return OnecApiKey.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecApiState> addOnecApiPoint({
    required String organization,
    required String shop,
    int? terminalId,
  }) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/onec-api/points',
      data: {
        'organization': organization.trim(),
        'shop': shop.trim(),
        'terminal_id': terminalId,
      },
    );
    return OnecApiState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecApiState> bindOnecApiPoint(int id, int? terminalId) =>
      _call(() async {
        final response = await _dio.patch<dynamic>(
          '/loyalty/onec-api/points/$id',
          data: {'terminal_id': terminalId},
        );
        return OnecApiState.fromJson(_map(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecApiState> deleteOnecApiPoint(int id) => _call(() async {
    final response = await _dio.delete<dynamic>('/loyalty/onec-api/points/$id');
    return OnecApiState.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<OnecLogPage> onecLog({
    String? q,
    String? method,
    bool errors = false,
    int? beforeId,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/onec-api/log',
      queryParameters: {
        'limit': 50,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
        if (method != null && method.isNotEmpty) 'method': method,
        if (errors) 'errors': true,
        if (beforeId != null) 'before_id': beforeId,
      },
    );
    return OnecLogPage.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<OnecLogEntryFull> onecLogEntry(int id) => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/onec-api/log/$id');
    return OnecLogEntryFull.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  // ---------------------------------------------------------------- отчёты и финансы

  @override
  Future<LoyaltyDashboard> dashboard({String? from, String? to}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/reports/dashboard',
          queryParameters: {
            if (from != null && from.isNotEmpty) 'from': from,
            if (to != null && to.isNotEmpty) 'to': to,
          },
        );
        return LoyaltyDashboard.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<IdentifiedSlice>> identified({String? from, String? to}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/reports/identified',
          queryParameters: {
            if (from != null && from.isNotEmpty) 'from': from,
            if (to != null && to.isNotEmpty) 'to': to,
          },
        );
        final byFormat = jsonMap(_map(response.data)['by_format']);
        return [
          for (final entry in byFormat.entries)
            IdentifiedSlice.fromJson(jsonMap(entry.value), entry.key),
        ];
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyFinanceSummary> financeSummary() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/reports/finance');
    return LoyaltyFinanceSummary.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyGiftsReport> giftsReport({String? from, String? to}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/reports/gifts',
          queryParameters: {
            if (from != null && from.isNotEmpty) 'from': from,
            if (to != null && to.isNotEmpty) 'to': to,
          },
        );
        return LoyaltyGiftsReport.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<ProductsReport> productsReport({
    required String dFrom,
    required String dTo,
    String by = 'product',
    String metric = 'amount',
    int? status,
    String? fmt,
    int limit = 100,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/reports/products',
      queryParameters: {
        'd_from': dFrom,
        'd_to': dTo,
        'by': by,
        'metric': metric,
        'limit': limit,
        if (status != null) 'status': status,
        if (fmt != null && fmt.isNotEmpty) 'fmt': fmt,
      },
    );
    return ProductsReport.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<PairRow>> pairsReport({
    required String dFrom,
    required String dTo,
    String? fmt,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/reports/pairs',
      queryParameters: {
        'd_from': dFrom,
        'd_to': dTo,
        'limit': 50,
        if (fmt != null && fmt.isNotEmpty) 'fmt': fmt,
      },
    );
    final data = response.data;
    if (data is! List) return const [];
    return [
      for (final item in data)
        if (item is Map) PairRow.fromJson(Map<String, dynamic>.from(item)),
    ];
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<ItemsQuality> itemsQualityReport({String? from, String? to}) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/reports/items',
          queryParameters: {
            if (from != null && from.isNotEmpty) 'from': from,
            if (to != null && to.isNotEmpty) 'to': to,
          },
        );
        return ItemsQuality.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyCostReport> costReport({String? day}) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/reports/cost',
      queryParameters: {if (day != null && day.isNotEmpty) 'day': day},
    );
    return LoyaltyCostReport.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyDebtsReport> debtsReport() => _call(() async {
    final response = await _dio.get<dynamic>('/loyalty/reports/debts');
    return LoyaltyDebtsReport.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltySuspiciousReport> suspiciousReport({
    String? from,
    String? to,
  }) => _call(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/reports/suspicious',
      queryParameters: {
        if (from != null && from.isNotEmpty) 'from': from,
        if (to != null && to.isNotEmpty) 'to': to,
      },
    );
    return LoyaltySuspiciousReport.fromJson(_map(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyOnecChecksReport> onecChecksReport(String day) =>
      _call(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/reports/onec/checks',
          queryParameters: {'day': day},
        );
        return LoyaltyOnecChecksReport.fromJson(_map(response.data));
      }, fallback: ErrorKeys.loadFailed);

  @override
  Future<LoyaltyOnecChecksReport> syncOnecChecks(String day) => _call(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/reports/onec/checks/sync',
      queryParameters: {'day': day},
      options: Options(receiveTimeout: const Duration(seconds: 75)),
    );
    return LoyaltyOnecChecksReport.fromJson(_map(response.data));
  }, fallback: ErrorKeys.saveFailed);
}
