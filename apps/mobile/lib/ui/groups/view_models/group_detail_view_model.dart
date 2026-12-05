import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../data/services/groups/groups_service.dart';
import '../../../domain/models/group.dart';
import '../../../domain/use_cases/group_balances.dart';
import '../../../utils/dates.dart';

/// One group: live expenses, payments and balances; add / delete expenses, settle up, leave (FR-101).
class GroupDetailViewModel extends ChangeNotifier {
  GroupDetailViewModel(this._service, this.groupId, this.me) {
    _subs = [
      _service.watchGroup(groupId).listen((g) => _set(() => _group = g, ready: true), onError: _fail),
      _service.watchExpenses(groupId).listen((e) => _set(() => _expenses = e), onError: _fail),
      _service.watchSettlements(groupId).listen((s) => _set(() => _settlements = s), onError: _fail),
    ];
  }

  final GroupsService _service;
  final String groupId;

  /// The signed-in user's uid.
  final String me;
  late final List<StreamSubscription<Object?>> _subs;

  Group? _group;
  List<GroupExpense> _expenses = const [];
  List<Settlement> _settlements = const [];
  bool _ready = false;
  Object? _error;

  Group? get group => _group;
  bool get ready => _ready;
  Object? get error => _error;
  List<GroupExpense> get expenses => _expenses;
  List<Settlement> get settlements => _settlements;

  Map<String, int> get balances => netBalances(_expenses, _settlements);
  int get myBalance => balances[me] ?? 0;
  List<Transfer> get plan => simplifyDebts(balances);
  int get total => _expenses.fold(0, (a, e) => a + e.amount);

  /// The user's own share of all expenses (what the group cost them).
  int get myShare => _expenses.fold(0, (a, e) => a + (e.split[me] ?? 0));

  bool canDelete(GroupExpense e) => me == e.createdBy || me == e.paidBy || me == _group?.ownerUid;

  void _set(VoidCallback f, {bool ready = false}) {
    f();
    if (ready) _ready = true;
    _error = null;
    notifyListeners();
  }

  void _fail(Object e) {
    _error = e;
    _ready = true;
    notifyListeners();
  }

  Future<void> addExpense({
    required String title,
    required int amount,
    required String paidBy,
    required SplitMode mode,
    required List<String> participants,
    required Map<String, int> weights,
    String? date,
  }) =>
      _service.addExpense(
        groupId: groupId,
        title: title,
        amount: amount,
        paidBy: paidBy,
        mode: mode,
        participants: participants,
        weights: weights,
        date: date ?? todayIso(),
      );

  Future<void> deleteExpense(GroupExpense e) => _service.deleteExpense(groupId, e.id);

  Future<void> settle({required String from, required String to, required int amount}) =>
      _service.settleUp(groupId, from: from, to: to, amount: amount, date: todayIso());

  Future<void> leave() => _service.leaveGroup(groupId);

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }
}
