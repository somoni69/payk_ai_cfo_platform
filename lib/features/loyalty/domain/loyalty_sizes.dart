/// Чистые функции для размеров клиентов, акций по размерам и кодов ПАЙК.
/// Повторяют логику `Payk-Ecosystem/frontend/src/entities/loyalty/model/sizes.ts`
/// и `features/cash/model/use-payk-cart.ts`.
library;

const kSizeCategories = <String>['SHOE', 'PANTS', 'TOP'];
const kSizeOfferTypes = <String>['FLASH_SALE', 'NEW_ARRIVAL'];
const kSizeOfferStatuses = <String>['ACTIVE', 'EXPIRED', 'SOLD_OUT'];

const kMaxTargetSizes = 12;
const kValidHoursMin = 1;
const kValidHoursMax = 168;
const kValidHoursPresets = <int>[6, 12, 24, 48, 72];
const kOfferTitleMax = 120;
const kOfferTextMax = 1000;
const kOfferImageMaxBytes = 10 * 1024 * 1024;
const kOfferSendCap = 2000;
const kDefaultPaykCodeDigits = 6;

List<String> _tenths(int from, int to, int step) {
  final out = <String>[];
  for (var v = from; v <= to; v += step) {
    out.add(v % 10 == 0 ? '${v ~/ 10}' : '${v ~/ 10}.${v % 10}');
  }
  return out;
}

final Map<String, List<List<String>>> kSizeGroups = {
  'SHOE': [_tenths(360, 460, 10), _tenths(365, 455, 10)],
  'PANTS': [
    _tenths(280, 600, 20),
    const ['S', 'M', 'L', 'XL', '2XL', '3XL'],
  ],
  'TOP': [
    const ['S', 'M', 'L', 'XL', '2XL', '3XL', '4XL'],
    _tenths(460, 600, 20),
  ],
};

List<String> sizesOf(String category) {
  final groups = kSizeGroups[category];
  if (groups == null) return const [];
  return [for (final g in groups) ...g];
}

String normalizeSize(String? raw) {
  if (raw == null) return '';
  return raw
      .trim()
      .toUpperCase()
      .replaceAll(RegExp(r'\s+'), '')
      .replaceAll(',', '.')
      .replaceAll('Х', 'X')
      .replaceAll('М', 'M')
      .replaceAll('А', 'A');
}

List<String> sizeList(dynamic value) {
  if (value is List) {
    return [
      for (final item in value)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  if (value is String && value.trim().isNotEmpty) {
    return value
        .split(RegExp(r'[,;]'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }
  return const [];
}

List<String> toggleSize(List<String> selected, String size, String category) {
  if (selected.contains(size)) {
    return selected.where((s) => s != size).toList();
  }
  if (selected.length >= kMaxTargetSizes) return List<String>.from(selected);
  final order = sizesOf(category);
  final next = [...selected, size];
  next.sort((a, b) => order.indexOf(a).compareTo(order.indexOf(b)));
  return next;
}

const _lookalike = <String, String>{
  'А': 'A',
  'В': 'B',
  'Е': 'E',
  'К': 'K',
  'М': 'M',
  'Н': 'H',
  'О': 'O',
  'Р': 'P',
  'С': 'C',
  'Т': 'T',
  'У': 'Y',
  'Х': 'X',
};

String normalizeOfferCode(String raw) {
  final upper = raw.toUpperCase().replaceAll(RegExp(r'[\s\-_]+'), '');
  final buf = StringBuffer();
  for (final ch in upper.split('')) {
    buf.write(_lookalike[ch] ?? ch);
  }
  return buf.toString();
}

bool isOfferCode(String code) => RegExp(r'^[A-Z0-9]{4,16}$').hasMatch(code);

/// Возвращает цену «123.45», пустую строку `''` если поле пустое, или `null` при ошибке.
String? parseOfferPrice(String raw) {
  final text = raw.trim().replaceAll(',', '.');
  if (text.isEmpty) return '';
  final match = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(text);
  if (match == null) return null;
  final g1 = match.group(1) ?? '';
  final g2 = match.group(2) ?? '';
  if (g1.isEmpty && g2.isEmpty) return null;
  final whole = (g1.isEmpty ? '0' : g1).replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final frac = '${g2}00'.substring(0, 2);
  return '$whole.$frac';
}

int offerPriceCents(String value) {
  final parts = value.split('.');
  final whole = int.tryParse(parts[0]) ?? 0;
  final fracStr = parts.length > 1 ? '${parts[1]}00'.substring(0, 2) : '00';
  final frac = int.tryParse(fracStr) ?? 0;
  return whole * 100 + frac;
}

bool _priceOverMax(String text) {
  final parts = text.trim().replaceAll(',', '.').split('.');
  final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]) ?? 0;
  final frac = parts.length > 1 ? parts[1] : '';
  return whole > 10000000 ||
      (whole == 10000000 && RegExp(r'[1-9]').hasMatch(frac));
}

enum OfferPriceProblem {
  invalid,
  zero,
  tooBig,
  required,
  needOriginal,
  notLower,
}

({OfferPriceProblem? original, OfferPriceProblem? discount}) offerPriceProblems(
  String type,
  String originalRaw,
  String discountRaw,
) {
  ({String? value, OfferPriceProblem? problem}) check(String raw) {
    final parsed = parseOfferPrice(raw);
    if (parsed == null) {
      return (value: null, problem: OfferPriceProblem.invalid);
    }
    if (parsed.isEmpty) return (value: null, problem: null);
    if (_priceOverMax(raw)) {
      return (value: null, problem: OfferPriceProblem.tooBig);
    }
    if (offerPriceCents(parsed) <= 0) {
      return (value: null, problem: OfferPriceProblem.zero);
    }
    return (value: parsed, problem: null);
  }

  final orig = check(originalRaw);
  final disc = check(discountRaw);
  var origErr = orig.problem;
  var discErr = disc.problem;

  final origEmpty = origErr == null && orig.value == null;
  final discEmpty = discErr == null && disc.value == null;

  if (origEmpty && !discEmpty) {
    origErr = OfferPriceProblem.needOriginal;
  } else if (type == 'FLASH_SALE' && origEmpty) {
    origErr = OfferPriceProblem.required;
  }
  if (type == 'FLASH_SALE' && discEmpty) {
    discErr = OfferPriceProblem.required;
  }
  if (origErr == null &&
      discErr == null &&
      orig.value != null &&
      disc.value != null) {
    if (offerPriceCents(disc.value!) >= offerPriceCents(orig.value!)) {
      discErr = OfferPriceProblem.notLower;
    }
  }
  return (original: origErr, discount: discErr);
}

bool validHoursOk(int value) =>
    value >= kValidHoursMin && value <= kValidHoursMax;

({int h, int m, int s}) splitSeconds(int total) {
  final t = total < 0 ? 0 : total;
  return (h: t ~/ 3600, m: (t % 3600) ~/ 60, s: t % 60);
}

// ---------------------------------------------------------------- код клиента ПАЙК

const _qrPrefix = 'PAYK-L:';
const _enKeys = 'qwertyuiopasdfghjklzxcvbnm';
const _ruKeys = 'йцукенгшщзфывапролдячсмить';

String _fromRuLayout(String text) {
  final out = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final ch = text[i];
    if (ch == 'Ж') {
      out.write(':');
      continue;
    }
    final lower = ch.toLowerCase();
    final idx = _ruKeys.indexOf(lower);
    if (idx < 0) {
      out.write(ch);
    } else {
      out.write(ch == lower ? _enKeys[idx] : _enKeys[idx].toUpperCase());
    }
  }
  return out.toString();
}

bool isDigitsCode(String raw, [int digits = kDefaultPaykCodeDigits]) {
  final clean = raw.replaceAll(RegExp(r'\s+'), '');
  final len = digits < 4 ? kDefaultPaykCodeDigits : digits;
  return RegExp('^\\d{$len}\$').hasMatch(clean);
}

({String kind, String code})? parsePaykCode(
  String raw, {
  int digits = kDefaultPaykCodeDigits,
}) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  final hasCyrillic = RegExp(r'[Ѐ-ӿ]').hasMatch(text);
  final latin = hasCyrillic ? _fromRuLayout(text) : text;
  if (latin.length > _qrPrefix.length &&
      latin.toUpperCase().startsWith(_qrPrefix)) {
    return (kind: 'qr', code: latin);
  }
  final plain = text.replaceAll(RegExp(r'\s+'), '');
  if (isDigitsCode(plain, digits)) {
    return (kind: 'digits', code: plain);
  }
  return null;
}

bool isPaykQrCode(String raw) => parsePaykCode(raw)?.kind == 'qr';
