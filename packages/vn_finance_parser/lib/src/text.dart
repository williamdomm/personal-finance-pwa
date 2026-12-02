import 'package:unorm_dart/unorm_dart.dart' as unorm;

final _combiningMarks = RegExp('[̀-ͯ]');

/// Unicode NFC form, so "a" + combining accent and the precomposed letter compare equal.
String nfc(String s) => unorm.nfc(s);

/// Removes Vietnamese diacritics while keeping the string length (UTF-16 code units),
/// so indexes found in the folded text map back to the original text.
///
/// `"Phở Bò"` → `"Pho Bo"`, `"đ"` → `"d"`.
String fold(String s) {
  final out = StringBuffer();
  for (final rune in s.runes) {
    final ch = String.fromCharCode(rune);
    if (ch == 'đ') {
      out.write('d');
      continue;
    }
    if (ch == 'Đ') {
      out.write('D');
      continue;
    }
    final base = unorm.nfd(ch).replaceAll(_combiningMarks, '');
    out.write(base.length == 1 && ch.length == 1 ? base : ch);
  }
  return out.toString();
}

/// Collapses whitespace runs to one space and trims.
String squeeze(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

/// `YYYY-MM-DD` of a local date.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Parses `YYYY-MM-DD` as a local date at midnight.
DateTime parseIsoDate(String s) {
  final p = s.split('-').map(int.parse).toList();
  return DateTime(p[0], p[1], p[2]);
}

/// Escapes a literal for use inside a [RegExp].
String escapeRegExp(String s) => s.replaceAllMapped(RegExp(r'[.*+?^${}()|[\]\\]'), (m) => '\\${m[0]}');
