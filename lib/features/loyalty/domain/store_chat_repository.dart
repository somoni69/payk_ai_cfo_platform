import 'store_chat_models.dart';

/// Маршруты `/store-chats`: ящик магазина, лента, шаблоны и настройки чата.
abstract class StoreChatRepository {
  Future<List<StoreThread>> threads(String filter);

  Future<int> unread();

  Future<List<ChatAssignee>> assignees();

  /// «Написать в чат» из карточки клиента: вернёт диалог или создаст его.
  Future<StoreThread> open(int memberId);

  Future<StoreMessagesPage> messages(int threadId);

  Future<StoreMessage> send(int threadId, String text);

  /// Исправить текст сотрудника (48 часов с отправки): то же сообщение целиком.
  Future<StoreMessage> editMessage(int threadId, int messageId, String text);

  Future<StoreMessage> sendFile(
    int threadId, {
    required List<int> bytes,
    required String fileName,
    required String kind,
  });

  Future<void> markRead(int threadId);

  Future<StoreThread> assign(int threadId, int? assigneeId);

  Future<ChatSettings> settings();

  Future<ChatSettings> saveSettings({
    required String hoursFrom,
    required String hoursTo,
    String? autoReplyTj,
    String? autoReplyRu,
    required String signatureTj,
    required String signatureRu,
  });

  Future<List<ChatTemplate>> templates();

  Future<ChatTemplate> createTemplate({
    required String title,
    required String text,
    int? sort,
  });

  Future<ChatTemplate> updateTemplate(int id, {String? title, String? text});

  Future<void> deleteTemplate(int id);
}
