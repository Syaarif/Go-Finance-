/// Helper parsing JSON toleran untuk respons API (mendukung `snake_case`
/// maupun `camelCase`, angka berupa string, dan nilai `null`).
library;

/// Ambil nilai pertama yang tidak null dari daftar kunci.
dynamic pickJson(Map<String, dynamic> json, List<String> keys) {
  for (final k in keys) {
    final v = json[k];
    if (v != null) return v;
  }
  return null;
}

String jsonString(
  Map<String, dynamic> json,
  List<String> keys, {
  String fallback = '',
}) {
  final v = pickJson(json, keys);
  if (v == null) return fallback;
  final s = v.toString();
  return (s.isEmpty || s == 'null') ? fallback : s;
}

String? jsonStringOrNull(Map<String, dynamic> json, List<String> keys) {
  final s = jsonString(json, keys);
  return s.isEmpty ? null : s;
}

double jsonDouble(Map<String, dynamic> json, List<String> keys,
    {double fallback = 0}) {
  final v = pickJson(json, keys);
  if (v is num) return v.toDouble();
  if (v == null) return fallback;
  return double.tryParse(v.toString()) ?? fallback;
}

int jsonInt(Map<String, dynamic> json, List<String> keys, {int fallback = 0}) {
  final v = pickJson(json, keys);
  if (v is num) return v.toInt();
  if (v == null) return fallback;
  return int.tryParse(v.toString()) ??
      double.tryParse(v.toString())?.toInt() ??
      fallback;
}

bool jsonBool(Map<String, dynamic> json, List<String> keys,
    {bool fallback = false}) {
  final v = pickJson(json, keys);
  if (v is bool) return v;
  if (v is num) return v != 0;
  if (v == null) return fallback;
  final s = v.toString().toLowerCase().trim();
  if (s == 'true' || s == '1' || s == 'yes') return true;
  if (s == 'false' || s == '0' || s == 'no') return false;
  return fallback;
}

DateTime? jsonDate(Map<String, dynamic> json, List<String> keys) {
  final v = pickJson(json, keys);
  if (v == null) return null;
  return DateTime.tryParse(v.toString());
}

Map<String, dynamic> jsonMap(dynamic v) {
  if (v is Map) return Map<String, dynamic>.from(v);
  return <String, dynamic>{};
}

List<Map<String, dynamic>> jsonMapList(dynamic v) {
  if (v is! List) return const [];
  return v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
}

/// Inisial nama (maks. 2 huruf) untuk avatar.
String initialsOf(String name, {String fallback = 'GF'}) {
  final parts =
      name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return fallback;
  if (parts.length == 1) {
    final p = parts.first;
    return (p.length >= 2 ? p.substring(0, 2) : p).toUpperCase();
  }
  // Huruf pertama dari dua kata pertama (mis. "OSIS SMKN 8" -> "OS",
  // "Panitia Class Meeting" -> "PC"), sesuai desain avatar grup.
  return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
}
