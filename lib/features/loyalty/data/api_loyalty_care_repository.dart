import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/loyalty_care_repository.dart';
import '../domain/loyalty_models.dart';
import 'loyalty_api_support.dart';

class ApiLoyaltyCareRepository implements LoyaltyCareRepository {
  ApiLoyaltyCareRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  static const _load = ErrorKeys.loadFailed;
  static const _save = ErrorKeys.saveFailed;

  // ---------------------------------------------------------------- подарки на кассе

  @override
  Future<LoyaltyPosState> applyGift(int previewId, {required bool apply}) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/pos/previews/$previewId/gift',
          data: {'apply': apply},
        );
        return LoyaltyPosState.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  @override
  Future<GiftItemResult> giveGiftItem(
    int previewId, {
    required double orderSum,
    required String checkNo,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/pos/previews/$previewId/gift-item',
      data: {'order_sum': orderSum, 'check_no': checkNo.trim()},
    );
    return GiftItemResult.fromJson(asJsonMap(response.data));
  }, fallback: _save);

  @override
  Future<String> undoGiftItem(int couponId) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/gifts/$couponId/undo-item',
    );
    return '${asJsonMap(asJsonMap(response.data)['gift'])['status'] ?? ''}';
  }, fallback: _save);

  // ---------------------------------------------------------------- личные подарки

  @override
  Future<PersonalGiftView> sendPersonalGift(PersonalGiftInput input) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/personal-gifts',
          data: input.toJson(),
        );
        return PersonalGiftView.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  @override
  Future<List<LoyaltyProductHit>> searchPersonalGiftProducts(String q) =>
      loyaltyApiCall(() async {
        final query = q.trim();
        if (query.length < 2) return const <LoyaltyProductHit>[];
        final response = await _dio.get<dynamic>(
          '/loyalty/personal-gifts/products',
          queryParameters: {'q': query},
        );
        return asJsonList(
          response.data,
        ).map(LoyaltyProductHit.fromJson).toList();
      }, fallback: _load);

  @override
  Future<String> uploadGiftPhoto({
    required List<int> bytes,
    required String fileName,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/files/upload',
      data: FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: fileName),
      }),
      queryParameters: {'images_only': true},
      options: Options(receiveTimeout: const Duration(seconds: 120)),
    );
    final url = '${asJsonMap(response.data)['url'] ?? ''}'.trim();
    if (url.isEmpty) throw const FormatException('url');
    return url;
  }, fallback: _save);

  @override
  Future<PersonalGiftsReport> personalGifts({
    String? from,
    String? to,
    String? status,
  }) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/personal-gifts',
      queryParameters: {
        'from': ?cleanText(from),
        'to': ?cleanText(to),
        if (kPersonalGiftStatuses.contains(status)) 'status': status,
      },
    );
    return PersonalGiftsReport.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<PersonalGiftView> cancelPersonalGift(int id) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/personal-gifts/$id/cancel',
        );
        return PersonalGiftView.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  @override
  Future<PersonalGiftPickResult> pickPersonalGift(int previewId) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/pos/previews/$previewId/personal-gift',
        );
        return PersonalGiftPickResult.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  // ---------------------------------------------------------------- проверка документов

  @override
  Future<DocCheckAccess> docCheckAccess() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/loyalty/doc-checks/access');
    return DocCheckAccess.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<DocCheckList> docChecks(String status) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/doc-checks',
      queryParameters: {
        'status': kDocCheckFilters.contains(status) ? status : 'waiting',
      },
    );
    return DocCheckList.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<DocCheckView> docCheck(int id) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/loyalty/doc-checks/$id');
    return DocCheckView.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<List<int>> docCheckPhoto(int id) async {
    try {
      final response = await _dio.get<List<int>>(
        '/loyalty/doc-checks/$id/photo',
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) {
        throw const DocPhotoException(DocPhotoError.failed);
      }
      return bytes;
    } on DioException catch (error) {
      throw DocPhotoException(
        DocPhotoException.fromStatus(error.response?.statusCode),
      );
    }
  }

  @override
  Future<DocCheckView> decideDocCheck(
    int id, {
    required String action,
    String? birthDate,
    String? reason,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/doc-checks/$id/decide',
      data: {
        'action': action,
        'birth_date': ?cleanText(birthDate),
        'reason': ?cleanText(reason),
      },
    );
    return DocCheckView.fromJson(asJsonMap(response.data));
  }, fallback: _save);

  List<DocChecker> _checkers(dynamic data) =>
      asJsonList(asJsonMap(data)['items']).map(DocChecker.fromJson).toList();

  @override
  Future<List<DocChecker>> docCheckers() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/loyalty/doc-checkers');
    return _checkers(response.data);
  }, fallback: _load);

  @override
  Future<List<DocChecker>> saveDocCheckers(List<int> userIds) =>
      loyaltyApiCall(() async {
        final response = await _dio.put<dynamic>(
          '/loyalty/doc-checkers',
          data: {'user_ids': userIds.toSet().toList()},
        );
        return _checkers(response.data);
      }, fallback: _save);

  // ---------------------------------------------------------------- календарь именинников

  @override
  Future<BirthdayCalendar> birthdayCalendar({
    required String month,
    int? status,
    String? fmt,
  }) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/birthdays/calendar',
      queryParameters: {'month': month, 'status': ?status, 'fmt': ?fmt},
    );
    return BirthdayCalendar.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<BirthdayDay> birthdayDay({
    required String date,
    int? status,
    String? fmt,
  }) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/birthdays/day',
      queryParameters: {'date': date, 'status': ?status, 'fmt': ?fmt},
    );
    return BirthdayDay.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  // ---------------------------------------------------------------- розыгрыши

  @override
  Future<RaffleDetail> confirmRaffleWinner(int raffleId, int winnerId) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/raffles/$raffleId/winners/$winnerId/confirm',
        );
        return RaffleDetail.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  @override
  Future<RaffleDetail> rejectRaffleWinner(
    int raffleId,
    int winnerId, {
    required String reason,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/raffles/$raffleId/winners/$winnerId/reject',
      data: {'reason': reason.trim()},
    );
    return RaffleDetail.fromJson(asJsonMap(response.data));
  }, fallback: _save);

  @override
  Future<RaffleBackfill> backfillRaffle(int raffleId, {required bool apply}) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/raffles/$raffleId/backfill',
          data: {'apply': apply},
        );
        return RaffleBackfill.fromJson(asJsonMap(response.data));
      }, fallback: _save);

  @override
  Future<RaffleIssuesPage> raffleIssues(
    int raffleId, {
    String? q,
    String? state,
    int? beforeId,
  }) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/loyalty/raffles/$raffleId/issues',
      queryParameters: {
        'limit': 50,
        'q': ?cleanText(q),
        if (state == 'ok' || state == 'retry') 'state': state,
        if (beforeId != null && beforeId > 0) 'before_id': beforeId,
      },
    );
    return RaffleIssuesPage.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<RaffleStaffView> raffleStaff() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/loyalty/raffle-staff');
    return RaffleStaffView.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<List<RaffleStaffRow>> searchRaffleStaff(String q) =>
      loyaltyApiCall(() async {
        final query = q.trim();
        if (query.length < 2) return const <RaffleStaffRow>[];
        final response = await _dio.get<dynamic>(
          '/loyalty/raffle-staff/search',
          queryParameters: {'q': query},
        );
        return asJsonList(response.data).map(RaffleStaffRow.fromJson).toList();
      }, fallback: _load);

  @override
  Future<RaffleStaffMarkResult> markRaffleStaff(
    int memberId, {
    bool? isStaff,
    bool? staffRelative,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/loyalty/raffle-staff/$memberId',
      data: {'is_staff': ?isStaff, 'staff_relative': ?staffRelative},
    );
    return RaffleStaffMarkResult.fromJson(asJsonMap(response.data));
  }, fallback: _save);

  // ---------------------------------------------------------------- клиент, рассылка, настройки

  @override
  Future<MemberCardSummary> memberCard(int memberId) =>
      loyaltyApiCall(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/members/$memberId/card',
        );
        return MemberCardSummary.fromJson(asJsonMap(response.data));
      }, fallback: _load);

  @override
  Future<String> revealPhone(int memberId, {required String purpose}) =>
      loyaltyApiCall(() async {
        final response = await _dio.post<dynamic>(
          '/loyalty/members/$memberId/phone',
          data: {'purpose': purpose == 'call' ? 'call' : 'show'},
        );
        final phone = '${asJsonMap(response.data)['phone'] ?? ''}'.trim();
        if (phone.isEmpty) throw const FormatException('phone');
        return phone;
      }, fallback: _load);

  @override
  Future<LoyaltyForecast> messagesForecast() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/loyalty/messages/forecast');
    return LoyaltyForecast.fromJson(asJsonMap(response.data));
  }, fallback: _load);

  @override
  Future<List<LoyaltyConfigChange>> configDiff(int versionId, {int? against}) =>
      loyaltyApiCall(() async {
        final response = await _dio.get<dynamic>(
          '/loyalty/config/versions/$versionId/diff',
          queryParameters: {
            if (against != null && against > 0) 'against': against,
          },
        );
        return LoyaltyConfigChange.listFromJson(response.data);
      }, fallback: _load);
}
