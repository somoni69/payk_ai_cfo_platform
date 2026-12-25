import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/user_facing_error.dart';
import '../domain/store_chat_models.dart';
import '../domain/store_chat_repository.dart';
import 'loyalty_api_support.dart';

class ApiStoreChatRepository implements StoreChatRepository {
  ApiStoreChatRepository({Dio? dio}) : _dio = dio ?? ApiClient().dio;

  final Dio _dio;

  @override
  Future<List<StoreThread>> threads(String filter) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>(
      '/store-chats',
      queryParameters: {
        'filter': kStoreChatFilters.contains(filter) ? filter : 'all',
      },
    );
    return sortStoreThreads(
      asJsonList(response.data).map(StoreThread.fromJson),
    );
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<int> unread() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/store-chats/unread');
    final data = asJsonMap(response.data)['unread'];
    return data is num ? data.toInt() : int.tryParse('${data ?? ''}') ?? 0;
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<List<ChatAssignee>> assignees() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/store-chats/assignees');
    return [
      for (final m in asJsonList(response.data))
        ChatAssignee(
          id: m['id'] is num ? (m['id'] as num).toInt() : 0,
          name: '${m['name'] ?? ''}',
        ),
    ].where((a) => a.id > 0).toList();
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<StoreThread> open(int memberId) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/store-chats/open',
      data: {'member_id': memberId},
    );
    return StoreThread.fromJson(asJsonMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<StoreMessagesPage> messages(int threadId) => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/store-chats/$threadId/messages');
    return StoreMessagesPage.fromJson(asJsonMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  /// 409 chat_off / member_deleted — ответить нельзя: панель покажет плашку.
  Future<T> _sending<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (error) {
      final coded = apiErrorCode(error);
      if (coded.code == 'chat_off' || coded.code == 'member_deleted') {
        throw StoreChatClosedException(
          coded.code!,
          coded.message ?? ErrorKeys.conflict,
        );
      }
      rethrow;
    }
  }

  @override
  Future<StoreMessage> send(int threadId, String text) => loyaltyApiCall(
    () => _sending(() async {
      final value = text.trim();
      final response = await _dio.post<dynamic>(
        '/store-chats/$threadId/messages',
        data: {
          'text': value.length > kStoreChatTextMax
              ? value.substring(0, kStoreChatTextMax)
              : value,
        },
      );
      return StoreMessage.fromJson(asJsonMap(response.data));
    }),
    fallback: ErrorKeys.saveFailed,
  );

  @override
  Future<StoreMessage> editMessage(int threadId, int messageId, String text) =>
      loyaltyApiCall(
        () => _sending(() async {
          final response = await _dio.patch<dynamic>(
            '/store-chats/$threadId/messages/$messageId',
            data: {'text': text.trim()},
          );
          return StoreMessage.fromJson(asJsonMap(response.data));
        }),
        fallback: ErrorKeys.saveFailed,
      );

  @override
  Future<StoreMessage> sendFile(
    int threadId, {
    required List<int> bytes,
    required String fileName,
    required String kind,
  }) => loyaltyApiCall(
    () => _sending(() async {
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: fileName),
        'kind': kind == 'photo' ? 'photo' : 'file',
      });
      final response = await _dio.post<dynamic>(
        '/store-chats/$threadId/files',
        data: form,
        options: Options(receiveTimeout: const Duration(seconds: 120)),
      );
      return StoreMessage.fromJson(asJsonMap(response.data));
    }),
    fallback: ErrorKeys.saveFailed,
  );

  @override
  Future<void> markRead(int threadId) => loyaltyApiCall(() async {
    await _dio.post<dynamic>('/store-chats/$threadId/read');
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<StoreThread> assign(int threadId, int? assigneeId) =>
      loyaltyApiCall(() async {
        final response = await _dio.patch<dynamic>(
          '/store-chats/$threadId',
          data: {'assignee_id': assigneeId},
        );
        return StoreThread.fromJson(asJsonMap(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<ChatSettings> settings() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/store-chats/settings');
    return ChatSettings.fromJson(asJsonMap(response.data));
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<ChatSettings> saveSettings({
    required String hoursFrom,
    required String hoursTo,
    String? autoReplyTj,
    String? autoReplyRu,
    required String signatureTj,
    required String signatureRu,
  }) => loyaltyApiCall(() async {
    final response = await _dio.put<dynamic>(
      '/store-chats/settings',
      data: {
        'hours_from': hoursFrom.trim(),
        'hours_to': hoursTo.trim(),
        // null — текст по умолчанию.
        'auto_reply_tj': cleanText(autoReplyTj),
        'auto_reply_ru': cleanText(autoReplyRu),
        'signature_tj': signatureTj.trim(),
        'signature_ru': signatureRu.trim(),
      },
    );
    return ChatSettings.fromJson(asJsonMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<List<ChatTemplate>> templates() => loyaltyApiCall(() async {
    final response = await _dio.get<dynamic>('/store-chats/templates');
    final list = asJsonList(response.data).map(ChatTemplate.fromJson).toList()
      ..sort((a, b) => a.sort.compareTo(b.sort));
    return list;
  }, fallback: ErrorKeys.loadFailed);

  @override
  Future<ChatTemplate> createTemplate({
    required String title,
    required String text,
    int? sort,
  }) => loyaltyApiCall(() async {
    final response = await _dio.post<dynamic>(
      '/store-chats/templates',
      data: {'title': title.trim(), 'text': text.trim(), 'sort': ?sort},
    );
    return ChatTemplate.fromJson(asJsonMap(response.data));
  }, fallback: ErrorKeys.saveFailed);

  @override
  Future<ChatTemplate> updateTemplate(int id, {String? title, String? text}) =>
      loyaltyApiCall(() async {
        final response = await _dio.patch<dynamic>(
          '/store-chats/templates/$id',
          data: {'title': ?title?.trim(), 'text': ?text?.trim()},
        );
        return ChatTemplate.fromJson(asJsonMap(response.data));
      }, fallback: ErrorKeys.saveFailed);

  @override
  Future<void> deleteTemplate(int id) => loyaltyApiCall(() async {
    await _dio.delete<dynamic>('/store-chats/templates/$id');
  }, fallback: ErrorKeys.saveFailed);
}
