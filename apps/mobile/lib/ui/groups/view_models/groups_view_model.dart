import '../../../data/repositories/auth_repository.dart';
import '../../../data/repositories/groups_repository.dart';
import '../../../data/repositories/sync_repository.dart';
import '../../../domain/models/group.dart';
import '../../core/view_model.dart';

/// Group list: create, join with a code, or sign in first (FR-100).
class GroupsViewModel extends DerivedViewModel {
  GroupsViewModel(this._groups, this._auth, this._sync) : super([_groups, _auth, _sync]);

  final GroupsRepository _groups;
  final AuthRepository _auth;
  final SyncRepository _sync;

  bool get signedIn => _auth.signedIn;
  bool get online => _sync.online;
  bool get loading => _groups.loading;
  Object? get error => _groups.error;
  List<Group> get groups => _groups.groups;

  /// Signs in with Google (also turns on cloud sync); false when cancelled.
  Future<bool> signIn() => _sync.signIn();

  Future<String> create(String name) => _groups.create(name);
  Future<String> join(String code) => _groups.join(code);
}
