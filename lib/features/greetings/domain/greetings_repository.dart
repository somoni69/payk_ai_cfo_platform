import 'dart:typed_data';

import 'greetings_models.dart';

/// Ошибка загрузки фото документа с понятной причиной.
class DocPhotoException implements Exception {
  const DocPhotoException(this.problem);

  final DocPhotoProblem problem;
}

/// «Поздравления» владельца сети и спорные проверки паспорта всех магазинов.
abstract class GreetingsRepository {
  Future<BdaySwitch> birthday();

  /// Номера сервер приводит к +992XXXXXXXXX и убирает дубли.
  Future<BdaySwitch> saveBirthday({
    required bool chatLive,
    required bool bdayLive,
    required List<String> testPhones,
  });

  /// status = disputed | all.
  Future<DocCheckList> docChecks(String status);

  Future<DocCheckView> docCheck(int id);

  /// Расшифрованное фото; бросает [DocPhotoException].
  Future<Uint8List> docCheckPhoto(int id);

  /// action = confirm | reject | reshoot | spot_ok | revoke.
  Future<DocCheckView> decideDocCheck(
    int id, {
    required String action,
    String? birthDate,
    String? reason,
  });
}
