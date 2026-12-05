/// Shared money between signed-in users (FR-100, FR-101). Groups live only on the backend:
/// the app reads them from Firestore and writes through the Python functions.
library;

class GroupMember {
  const GroupMember({required this.uid, required this.name, this.photoUrl = ''});
  final String uid;
  final String name;
  final String photoUrl;
}

class Group {
  const Group({
    required this.id,
    required this.name,
    required this.ownerUid,
    required this.members,
    required this.inviteCode,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String ownerUid;

  /// In join order.
  final List<GroupMember> members;
  final String inviteCode;
  final DateTime? updatedAt;

  GroupMember? member(String uid) => members.where((m) => m.uid == uid).firstOrNull;

  /// A member's display name; "?" for someone who has left the group.
  String nameOf(String uid) => member(uid)?.name ?? '?';
}

/// How an expense is divided.
enum SplitMode { equal, shares, exact }

class GroupExpense {
  const GroupExpense({
    required this.id,
    required this.title,
    required this.amount,
    required this.paidBy,
    required this.split,
    required this.date,
    required this.createdBy,
    this.mode = SplitMode.equal,
    this.deleted = false,
  });

  final String id;
  final String title;
  final int amount;
  final String paidBy;

  /// uid → share of [amount] (always adds up to [amount]).
  final Map<String, int> split;
  final String date;
  final String createdBy;
  final SplitMode mode;
  final bool deleted;
}

/// A payment between two members that pays back debt.
class Settlement {
  const Settlement({
    required this.id,
    required this.from,
    required this.to,
    required this.amount,
    required this.date,
    this.deleted = false,
  });

  final String id;
  final String from;
  final String to;
  final int amount;
  final String date;
  final bool deleted;
}

/// "[from] pays [to] [amount]".
class Transfer {
  const Transfer(this.from, this.to, this.amount);
  final String from;
  final String to;
  final int amount;

  @override
  bool operator ==(Object other) => other is Transfer && other.from == from && other.to == to && other.amount == amount;

  @override
  int get hashCode => Object.hash(from, to, amount);

  @override
  String toString() => '$from→$to:$amount';
}
