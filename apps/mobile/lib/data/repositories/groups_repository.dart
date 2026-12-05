import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../domain/models/group.dart';
import '../services/groups/groups_service.dart';
import 'auth_repository.dart';

/// The signed-in user's groups, kept live from Firestore (FR-100). Empty in guest mode.
class GroupsRepository extends ChangeNotifier {
  GroupsRepository(this._service, this._auth) {
    _auth.addListener(_onAuth);
    _onAuth();
  }

  final GroupsService _service;
  final AuthRepository _auth;
  StreamSubscription<List<Group>>? _sub;
  String? _uid;
  List<Group> _groups = const [];
  bool _loading = false;
  Object? _error;

  GroupsService get service => _service;
  List<Group> get groups => _groups;
  bool get loading => _loading;
  Object? get error => _error;
  String? get uid => _uid;

  void _onAuth() {
    final uid = _auth.user?.uid;
    if (uid == _uid) return;
    _uid = uid;
    _sub?.cancel();
    _groups = const [];
    _error = null;
    _loading = uid != null;
    if (uid != null) {
      _sub = _service.watchMyGroups(uid).listen(
        (g) {
          _groups = g;
          _loading = false;
          _error = null;
          notifyListeners();
        },
        onError: (Object e) {
          _loading = false;
          _error = e;
          notifyListeners();
        },
      );
    }
    notifyListeners();
  }

  Group? group(String id) => _groups.where((g) => g.id == id).firstOrNull;

  Future<String> create(String name) => _service.createGroup(name);
  Future<String> join(String code) => _service.joinGroup(code);

  @override
  void dispose() {
    _auth.removeListener(_onAuth);
    _sub?.cancel();
    super.dispose();
  }
}
