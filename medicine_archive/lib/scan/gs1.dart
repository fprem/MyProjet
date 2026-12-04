import '../data/expiry.dart';

/// Reads the GS1 Data Matrix printed on newer medicine boxes (EU Falsified
/// Medicines Directive): product code (01), expiry (17), batch (10), serial
/// (21) and, in Italy, the AIC (712).
abstract final class Gs1 {
  static const _separator = '\u001d';

  // How many characters each fixed-length identifier holds. The rest run to
  // a separator or the end.
  static const _fixed = {
    '00': 18,
    '01': 14,
    '02': 14,
    '11': 6,
    '12': 6,
    '13': 6,
    '15': 6,
    '16': 6,
    '17': 6,
    '20': 2,
  };

  static final _readable = RegExp(r'\((\d{2,4})\)([^(]*)');

  /// The expiry in a barcode's raw value, or null when it holds none.
  static Expiry? expiry(String raw) {
    final yymmdd = fields(raw)['17'];
    if (yymmdd == null || !RegExp(r'^\d{6}$').hasMatch(yymmdd)) return null;
    return Expiry.valid(
      2000 + int.parse(yymmdd.substring(0, 2)),
      int.parse(yymmdd.substring(2, 4)),
    );
  }

  /// The element string's fields by application identifier. Empty when
  /// [raw] is not GS1.
  static Map<String, String> fields(String raw) {
    var value = raw.trim();
    if (value.startsWith(']d2') || value.startsWith(']C1')) value = value.substring(3);
    if (value.startsWith('(')) {
      return {for (final m in _readable.allMatches(value)) m[1]!: m[2]!.trim()};
    }
    if (!value.startsWith('01')) return const {};
    final out = <String, String>{};
    var i = 0;
    while (i < value.length) {
      if (value[i] == _separator) {
        i++;
        continue;
      }
      if (i + 2 > value.length) break;
      final ai2 = value.substring(i, i + 2);
      final ai = _fixed.containsKey(ai2)
          ? ai2
          : (i + 3 <= value.length &&
                const {'712', '714', '240', '241'}.contains(value.substring(i, i + 3)))
          ? value.substring(i, i + 3)
          : ai2;
      i += ai.length;
      final length = _fixed[ai];
      if (length != null) {
        if (i + length > value.length) break;
        out[ai] = value.substring(i, i + length);
        i += length;
      } else {
        final end = value.indexOf(_separator, i);
        out[ai] = value.substring(i, end < 0 ? value.length : end);
        i = end < 0 ? value.length : end + 1;
      }
    }
    return out;
  }
}
