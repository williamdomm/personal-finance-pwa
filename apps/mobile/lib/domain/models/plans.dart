import 'package:vn_finance_parser/vn_finance_parser.dart';

/// Recurring transactions, debts and savings goals ("plans"). All three are synced like the
/// other records (`users/{uid}/{recurring|debts|goals}/{id}`) and stored locally in one generic
/// table as JSON (see `PlanRows` in the database).

bool _flag(Object? v) => v == true || v == 1 || v == '1';
int _int(Object? v) => v is num ? v.round() : int.tryParse('$v'.replaceAll(RegExp(r'[^\d-]'), '')) ?? 0;
String _str(Object? v) => v == null ? '' : '$v';

/// One dated amount: a debt repayment or a goal deposit.
class Entry {
  const Entry(this.date, this.amount);
  final String date;
  final int amount;

  Map<String, Object?> toJson() => {'date': date, 'amount': amount};
  static Entry fromJson(Object? j) => j is Map ? Entry(_str(j['date']), _int(j['amount'])) : const Entry('', 0);
  static List<Entry> listOf(Object? v) => v is List ? v.map(fromJson).where((e) => e.amount != 0).toList() : const [];
}

/// Common sync fields.
abstract class PlanRecord {
  String get id;
  int get updatedAt;
  bool get deleted;
  bool get dirty;
  Map<String, Object?> toSyncJson();
}

enum Freq { weekly, monthly, yearly }

/// A transaction that repeats: rent, internet, salary… (FR-110).
/// Occurrences follow [startDate]: same weekday (weekly), same day of month, clamped to the
/// month's length (monthly), or same day and month (yearly).
class Recurring implements PlanRecord {
  const Recurring({
    required this.id,
    required this.type,
    required this.amount,
    this.categoryId = '',
    required this.walletId,
    this.note = '',
    this.freq = Freq.monthly,
    required this.startDate,
    this.lastDate = '',
    this.auto = false,
    required this.updatedAt,
    this.deleted = false,
    this.dirty = false,
  });

  @override
  final String id;
  final EntryType type;
  final int amount;
  final String categoryId;
  final String walletId;
  final String note;
  final Freq freq;

  /// First occurrence, `YYYY-MM-DD`.
  final String startDate;

  /// Last occurrence already turned into a draft / transaction ('' = none yet).
  final String lastDate;

  /// true = add the transaction automatically; false = put a draft in the inbox to confirm.
  final bool auto;
  @override
  final int updatedAt;
  @override
  final bool deleted;
  @override
  final bool dirty;

  Recurring copyWith({
    String? id,
    EntryType? type,
    int? amount,
    String? categoryId,
    String? walletId,
    String? note,
    Freq? freq,
    String? startDate,
    String? lastDate,
    bool? auto,
    int? updatedAt,
    bool? deleted,
    bool? dirty,
  }) =>
      Recurring(
        id: id ?? this.id,
        type: type ?? this.type,
        amount: amount ?? this.amount,
        categoryId: categoryId ?? this.categoryId,
        walletId: walletId ?? this.walletId,
        note: note ?? this.note,
        freq: freq ?? this.freq,
        startDate: startDate ?? this.startDate,
        lastDate: lastDate ?? this.lastDate,
        auto: auto ?? this.auto,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        dirty: dirty ?? this.dirty,
      );

  /// The n-th occurrence (0 = [startDate]).
  String occurrence(int n) {
    final s = DateTime.parse(startDate);
    final d = switch (freq) {
      Freq.weekly => s.add(Duration(days: 7 * n)),
      Freq.monthly => _clampDay(s.year, s.month + n, s.day),
      Freq.yearly => _clampDay(s.year + n, s.month, s.day),
    };
    return _iso(d);
  }

  /// Occurrences after [lastDate] up to and including [today] (at most [max], oldest first).
  List<String> due(String today, {int max = 12}) {
    final out = <String>[];
    for (var n = 0; n < 1000 && out.length < max; n++) {
      final d = occurrence(n);
      if (d.compareTo(today) > 0) break;
      if (lastDate.isEmpty || d.compareTo(lastDate) > 0) out.add(d);
    }
    return out;
  }

  /// The next occurrence not turned into a transaction yet (may be today or overdue).
  String next(String today) {
    for (var n = 0; n < 1000; n++) {
      final d = occurrence(n);
      if (lastDate.isEmpty || d.compareTo(lastDate) > 0) return d;
    }
    return startDate;
  }

  /// Stable transaction id for one occurrence, so two devices never create it twice.
  String txId(String date) => 'r${id}_${date.replaceAll('-', '')}';

  static DateTime _clampDay(int y, int m, int d) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d > last ? last : d);
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Map<String, Object?> toSyncJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'categoryId': categoryId,
        'walletId': walletId,
        'note': note,
        'freq': freq.name,
        'startDate': startDate,
        'lastDate': lastDate,
        'auto': auto ? 1 : 0,
        'updatedAt': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  static Recurring fromSyncJson(Map<String, Object?> j) => Recurring(
        id: _str(j['id']),
        type: EntryType.values.asNameMap()[j['type']] ?? EntryType.expense,
        amount: _int(j['amount']),
        categoryId: _str(j['categoryId']),
        walletId: _str(j['walletId']),
        note: _str(j['note']),
        freq: Freq.values.asNameMap()[j['freq']] ?? Freq.monthly,
        startDate: _str(j['startDate']),
        lastDate: _str(j['lastDate']),
        auto: _flag(j['auto']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

enum DebtKind { lent, borrowed }

/// Money lent to someone or borrowed from someone, with repayments (FR-111).
/// Tracking only: it does not change wallet balances.
class Debt implements PlanRecord {
  const Debt({
    required this.id,
    required this.person,
    required this.kind,
    required this.amount,
    required this.date,
    this.dueDate = '',
    this.note = '',
    this.payments = const [],
    required this.updatedAt,
    this.deleted = false,
    this.dirty = false,
  });

  @override
  final String id;
  final String person;
  final DebtKind kind;
  final int amount;
  final String date;
  final String dueDate;
  final String note;
  final List<Entry> payments;
  @override
  final int updatedAt;
  @override
  final bool deleted;
  @override
  final bool dirty;

  int get paid => payments.fold(0, (s, p) => s + p.amount);
  int get left => amount - paid > 0 ? amount - paid : 0;
  bool get settled => left == 0;
  bool overdue(String today) => !settled && dueDate.isNotEmpty && dueDate.compareTo(today) < 0;

  Debt copyWith({
    String? id,
    String? person,
    DebtKind? kind,
    int? amount,
    String? date,
    String? dueDate,
    String? note,
    List<Entry>? payments,
    int? updatedAt,
    bool? deleted,
    bool? dirty,
  }) =>
      Debt(
        id: id ?? this.id,
        person: person ?? this.person,
        kind: kind ?? this.kind,
        amount: amount ?? this.amount,
        date: date ?? this.date,
        dueDate: dueDate ?? this.dueDate,
        note: note ?? this.note,
        payments: payments ?? this.payments,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        dirty: dirty ?? this.dirty,
      );

  @override
  Map<String, Object?> toSyncJson() => {
        'id': id,
        'person': person,
        'kind': kind.name,
        'amount': amount,
        'date': date,
        'dueDate': dueDate,
        'note': note,
        'payments': [for (final p in payments) p.toJson()],
        'updatedAt': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  static Debt fromSyncJson(Map<String, Object?> j) => Debt(
        id: _str(j['id']),
        person: _str(j['person']),
        kind: j['kind'] == 'borrowed' ? DebtKind.borrowed : DebtKind.lent,
        amount: _int(j['amount']),
        date: _str(j['date']),
        dueDate: _str(j['dueDate']),
        note: _str(j['note']),
        payments: Entry.listOf(j['payments']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// A savings goal with deposits (FR-112). Tracking only: it does not change wallet balances.
class Goal implements PlanRecord {
  const Goal({
    required this.id,
    required this.name,
    this.icon = '🎯',
    required this.target,
    this.deadline = '',
    this.deposits = const [],
    required this.updatedAt,
    this.deleted = false,
    this.dirty = false,
  });

  @override
  final String id;
  final String name;
  final String icon;
  final int target;
  final String deadline;
  final List<Entry> deposits;
  @override
  final int updatedAt;
  @override
  final bool deleted;
  @override
  final bool dirty;

  int get saved => deposits.fold(0, (s, d) => s + d.amount);
  int get left => target - saved > 0 ? target - saved : 0;
  bool get reached => saved >= target && target > 0;

  /// Amount to put aside per month to reach the target by [deadline] (0 if done / no deadline).
  int perMonth(String today) {
    if (deadline.isEmpty || reached) return 0;
    final a = DateTime.parse(today), b = DateTime.parse(deadline);
    final months = (b.year - a.year) * 12 + b.month - a.month + (b.day >= a.day ? 0 : -1);
    final per = months <= 0 ? left : (left / months).ceil();
    return (per / 1000).ceil() * 1000; // a round amount to put aside
  }

  Goal copyWith({
    String? id,
    String? name,
    String? icon,
    int? target,
    String? deadline,
    List<Entry>? deposits,
    int? updatedAt,
    bool? deleted,
    bool? dirty,
  }) =>
      Goal(
        id: id ?? this.id,
        name: name ?? this.name,
        icon: icon ?? this.icon,
        target: target ?? this.target,
        deadline: deadline ?? this.deadline,
        deposits: deposits ?? this.deposits,
        updatedAt: updatedAt ?? this.updatedAt,
        deleted: deleted ?? this.deleted,
        dirty: dirty ?? this.dirty,
      );

  @override
  Map<String, Object?> toSyncJson() => {
        'id': id,
        'name': name,
        'icon': icon,
        'target': target,
        'deadline': deadline,
        'deposits': [for (final d in deposits) d.toJson()],
        'updatedAt': updatedAt,
        'deleted': deleted ? 1 : 0,
      };

  static Goal fromSyncJson(Map<String, Object?> j) => Goal(
        id: _str(j['id']),
        name: _str(j['name']),
        icon: _str(j['icon']).isEmpty ? '🎯' : _str(j['icon']),
        target: _int(j['target']),
        deadline: _str(j['deadline']),
        deposits: Entry.listOf(j['deposits']),
        updatedAt: _int(j['updatedAt']),
        deleted: _flag(j['deleted']),
      );
}

/// Sync table name → parser, for the three plan tables.
const planTables = ['recurring', 'debts', 'goals'];

PlanRecord parsePlan(String table, Map<String, Object?> j) => switch (table) {
      'recurring' => Recurring.fromSyncJson(j),
      'debts' => Debt.fromSyncJson(j),
      _ => Goal.fromSyncJson(j),
    };

PlanRecord withSyncState(PlanRecord r, {int? updatedAt, bool? dirty, bool? deleted, String? id}) => switch (r) {
      Recurring x => x.copyWith(updatedAt: updatedAt, dirty: dirty, deleted: deleted, id: id),
      Debt x => x.copyWith(updatedAt: updatedAt, dirty: dirty, deleted: deleted, id: id),
      Goal x => x.copyWith(updatedAt: updatedAt, dirty: dirty, deleted: deleted, id: id),
      _ => r,
    };

String tableOf(PlanRecord r) => switch (r) {
      Recurring _ => 'recurring',
      Debt _ => 'debts',
      _ => 'goals',
    };
