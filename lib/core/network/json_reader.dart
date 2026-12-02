import '../format/dates.dart';
import 'api_exception.dart';

/// Reads typed values out of a decoded JSON object. Anything missing or of the
/// wrong type becomes an [ApiException] the UI can show, instead of a crash
/// somewhere far from the cause.
class JsonObject {
  JsonObject(this._map);

  /// Accepts any decoded JSON value; throws unless it is an object.
  factory JsonObject.of(Object? json) {
    if (json is Map<String, Object?>) return JsonObject(json);
    throw unreadable();
  }

  final Map<String, Object?> _map;

  static ApiException unreadable() => const ApiException(
    kind: ApiErrorKind.unexpected,
    message: 'The server sent data the app could not understand.',
  );

  Object? _raw(String key) => _map[key];

  String string(String key) {
    final v = _raw(key);
    if (v is String) return v;
    throw unreadable();
  }

  String? stringOrNull(String key) {
    final v = _raw(key);
    if (v == null) return null;
    if (v is String) return v;
    throw unreadable();
  }

  int integer(String key) {
    final v = _raw(key);
    if (v is int) return v;
    throw unreadable();
  }

  int? integerOrNull(String key) {
    final v = _raw(key);
    if (v == null) return null;
    if (v is int) return v;
    throw unreadable();
  }

  double? decimalOrNull(String key) {
    final v = _raw(key);
    if (v == null) return null;
    if (v is num) return v.toDouble();
    throw unreadable();
  }

  double decimal(String key) => decimalOrNull(key) ?? (throw unreadable());

  bool boolean(String key) {
    final v = _raw(key);
    if (v is bool) return v;
    throw unreadable();
  }

  /// A calendar date sent as `yyyy-MM-dd`.
  DateTime date(String key) =>
      tryParseApiDate(string(key)) ?? (throw unreadable());

  DateTime? dateOrNull(String key) {
    final v = stringOrNull(key);
    if (v == null) return null;
    return tryParseApiDate(v) ?? (throw unreadable());
  }

  /// An instant sent as ISO-8601, converted to local time.
  DateTime instant(String key) {
    final parsed = DateTime.tryParse(string(key));
    if (parsed == null) throw unreadable();
    return parsed.toLocal();
  }

  DateTime? instantOrNull(String key) {
    final v = stringOrNull(key);
    if (v == null) return null;
    final parsed = DateTime.tryParse(v);
    if (parsed == null) throw unreadable();
    return parsed.toLocal();
  }

  /// An API enum such as `IN_PROGRESS` mapped onto the Dart enum `inProgress`.
  T enumeration<T extends Enum>(String key, List<T> values) {
    final name = string(key);
    for (final value in values) {
      if (apiName(value) == name) return value;
    }
    throw unreadable();
  }

  JsonObject object(String key) => JsonObject.of(_raw(key));

  List<JsonObject> objects(String key) {
    final v = _raw(key);
    if (v is! List) throw unreadable();
    return [for (final e in v) JsonObject.of(e)];
  }

  /// A JSON object whose values are all integers, such as `{"Truck": 3}`.
  Map<String, int> integerMap(String key) {
    final v = _raw(key);
    if (v is! Map) throw unreadable();
    final result = <String, int>{};
    for (final entry in v.entries) {
      final k = entry.key;
      final n = entry.value;
      if (k is! String || n is! int) throw unreadable();
      result[k] = n;
    }
    return result;
  }
}

/// `inProgress` -> `IN_PROGRESS`: the name the API uses for a Dart enum value.
String apiName(Enum value) => value.name
    .replaceAllMapped(RegExp(r'[A-Z]'), (m) => '_${m.group(0)}')
    .toUpperCase();
