import 'package:intl/intl.dart';

/// Reading loosely typed JSON from the website's pages.

double numOf(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v.replaceAll(',', '')) ?? 0;
  if (v is bool) return v ? 1 : 0;
  return 0;
}

int? intOf(Object? v) => v is num ? v.toInt() : (v is String ? int.tryParse(v) : null);

String strOf(Object? v, [String fallback = '']) => v == null ? fallback : '$v';

bool boolOf(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

Map<String, dynamic> mapOf(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> listOf(Object? v) {
  if (v is Map && v['data'] is List) v = v['data']; // Laravel paginator
  if (v is Map) v = v.values.toList(); // collection keyed by id
  if (v is! List) return const [];
  return [for (final e in v) if (e is Map) Map<String, dynamic>.from(e)];
}

/// Value at a dotted path: `pick(row, 'member.full_name')`.
Object? pick(Object? row, String path) {
  Object? cur = row;
  for (final part in path.split('.')) {
    if (cur is Map) {
      cur = cur[part];
    } else if (cur is List) {
      final i = int.tryParse(part);
      cur = i != null && i < cur.length ? cur[i] : null;
    } else {
      return null;
    }
  }
  return cur;
}

final _money = NumberFormat('#,##0', 'en_US');
final _money2 = NumberFormat('#,##0.##', 'en_US');

/// 1,250,000 (no decimals unless there are cents).
String money(Object? v) {
  final n = numOf(v);
  return n == n.roundToDouble() ? _money.format(n) : _money2.format(n);
}

String tsh(Object? v) => 'TSh ${money(v)}';

DateTime? dateOf(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  final d = DateTime.tryParse('$v');
  // Laravel sends UTC ISO strings for timestamps; dates without time stay as they are.
  return d == null ? null : (d.isUtc ? d.toLocal() : d);
}

/// 19/12/2026
String day(Object? v) {
  final d = dateOf(v);
  return d == null ? strOf(v) : DateFormat('dd/MM/yyyy').format(d);
}

/// 19/12/2026 14:05
String dayTime(Object? v) {
  final d = dateOf(v);
  return d == null ? strOf(v) : DateFormat('dd/MM/yyyy HH:mm').format(d);
}

/// 2026-12-19, as forms and filters send dates.
String ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

const monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

String monthName(Object? m) {
  final i = intOf(m);
  return i != null && i >= 1 && i <= 12 ? monthNames[i - 1] : strOf(m);
}

/// "full_name" → "Full name".
String humanize(String key) {
  final s = key.replaceAll(RegExp(r'[_\.]+'), ' ').trim();
  return s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}
