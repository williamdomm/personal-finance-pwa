import 'package:intl/intl.dart';

import 'dates.dart';

/// Money and date formatting for the current language (vi | en), matching v1.
class Fmt {
  Fmt(this.lang)
      : _num = NumberFormat.decimalPattern(lang == 'vi' ? 'vi_VN' : 'en_US'),
        _dec = NumberFormat('#,##0.#', lang == 'vi' ? 'vi_VN' : 'en_US'),
        _dec2 = NumberFormat('#,##0.##', lang == 'vi' ? 'vi_VN' : 'en_US');

  final String lang;
  final NumberFormat _num, _dec, _dec2;
  bool get vi => lang == 'vi';

  static const currency = '₫';
  static const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static const _wdLongEn = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
  static const _wdLongVi = ['Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'];
  static const _calWdEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _calWdVi = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Grouped digits only (for amount inputs): `1,234,567` / `1.234.567`.
  String digits(int n) => _num.format(n);

  /// `1,234,567 ₫`.
  String money(int n) => '${_num.format(n)} $currency';

  /// `28M` / `28 tr`, `1.2B` / `1,2 tỷ`, else full amount.
  String short(int n) {
    final a = n.abs(), s = n < 0 ? '−' : '';
    if (a >= 1e9) return '$s${_dec2.format(a / 1e9)}${vi ? ' tỷ' : 'B'}';
    if (a >= 1e6) return '$s${_dec.format(a / 1e6)}${vi ? ' tr' : 'M'}';
    return '$s${money(a)}';
  }

  /// Calendar cells: `12M` / `12tr`, `45k`.
  String compact(int n) {
    final a = n.abs();
    if (a >= 1e9) return '${_dec.format(a / 1e9)}${vi ? 'tỷ' : 'B'}';
    if (a >= 1e6) return '${(a >= 1e7 ? NumberFormat('#,##0', _num.locale) : _dec).format(a / 1e6)}${vi ? 'tr' : 'M'}';
    if (a >= 1e3) return '${(a / 1e3).round()}k';
    return '$a';
  }

  /// `30/11` / `Nov 30`.
  String date(String iso) {
    final d = int.parse(iso.substring(8, 10)), m = int.parse(iso.substring(5, 7));
    return vi ? '$d/$m' : '${_monthsEn[m - 1]} $d';
  }

  String weekdayLong(String iso) => (vi ? _wdLongVi : _wdLongEn)[parseDay(iso).weekday - 1];

  /// `Today, Nov 30` / `Monday, Nov 30`.
  String dayLong(String iso, {required String todayLabel}) =>
      '${iso == todayIso() ? todayLabel : weekdayLong(iso)}, ${date(iso)}';

  /// `Tháng 11/2026` / `Nov 2026`.
  String month(String ym) {
    final m = int.parse(ym.substring(5, 7));
    return vi ? 'Tháng $m/${ym.substring(0, 4)}' : '${_monthsEn[m - 1]} ${ym.substring(0, 4)}';
  }

  String monthShort(int m) => vi ? 'Th$m' : _monthsEn[m - 1];
  String monthLabel(int m) => vi ? 'Tháng $m' : _monthsEn[m - 1];
  List<String> get calendarWeekdays => vi ? _calWdVi : _calWdEn;
}

/// Parses a typed amount: keeps digits (and a leading minus when [allowNegative]).
int parseMoney(String v, {bool allowNegative = false}) {
  final neg = allowNegative && v.trim().startsWith('-');
  final d = v.replaceAll(RegExp(r'\D'), '');
  final n = d.isEmpty ? 0 : int.parse(d);
  return neg ? -n : n;
}
