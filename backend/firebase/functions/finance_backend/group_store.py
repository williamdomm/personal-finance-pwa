"""Firestore side of groups (Admin SDK). Clients can only read groups they belong to; every write
goes through these functions, which apply the rules in `groups`.

Layout:
  groups/{gid}                 name, ownerUid, memberUids[], members{uid: {name, photoUrl}}, inviteCode, updatedAt
  groups/{gid}/expenses/{id}   title, amount, paidBy, mode, split{uid: amount}, date, createdBy, deleted, timestamps
  groups/{gid}/settlements/{id} from, to, amount, date, createdBy, deleted, timestamps
  invites/{code}               groupId (server only)
"""

from __future__ import annotations

from datetime import date
from typing import Any

from . import groups as g


def _fs():
    from google.cloud import firestore

    return firestore


def _member_info(token: dict[str, Any] | None) -> dict[str, str]:
    token = token or {}
    name = g.clean_text(token.get("name") or token.get("email") or "", g.MAX_NAME) or "Member"
    return {"name": name, "photoUrl": str(token.get("picture") or "")[:500]}


def create_group(db: Any, uid: str, token: dict[str, Any] | None, name: object) -> dict[str, str]:
    fs = _fs()
    title = g.group_name(name)
    ref = db.collection("groups").document()
    for _ in range(5):
        code = g.new_invite_code()
        invite = db.collection("invites").document(code)
        if not invite.get().exists:
            break
    else:  # pragma: no cover - astronomically unlikely
        raise g.GroupError("Could not create an invite code, try again")
    batch = db.batch()
    batch.set(
        ref,
        {
            "name": title,
            "ownerUid": uid,
            "memberUids": [uid],
            "members": {uid: _member_info(token)},
            "inviteCode": code,
            "createdAt": fs.SERVER_TIMESTAMP,
            "updatedAt": fs.SERVER_TIMESTAMP,
        },
    )
    batch.set(invite, {"groupId": ref.id, "createdBy": uid, "createdAt": fs.SERVER_TIMESTAMP})
    batch.commit()
    return {"groupId": ref.id, "inviteCode": code}


def join_group(db: Any, uid: str, token: dict[str, Any] | None, code_value: object) -> dict[str, str]:
    fs = _fs()
    code = g.normalize_code(code_value)
    invite = db.collection("invites").document(code).get()
    if not invite.exists:
        raise g.GroupError("Invalid invite code")
    ref = db.collection("groups").document(invite.get("groupId"))

    @fs.transactional
    def run(tx: Any) -> None:
        snap = ref.get(transaction=tx)
        if not snap.exists or snap.get("inviteCode") != code:
            raise g.GroupError("Invalid invite code")
        members = list(snap.get("memberUids"))
        if uid in members:
            return
        if len(members) >= g.MAX_MEMBERS:
            raise g.GroupError("This group is full")
        tx.update(
            ref,
            {
                "memberUids": fs.ArrayUnion([uid]),
                f"members.{uid}": _member_info(token),
                "updatedAt": fs.SERVER_TIMESTAMP,
            },
        )

    run(db.transaction())
    return {"groupId": ref.id}


def _group(db: Any, gid: object, uid: str) -> tuple[Any, dict[str, Any]]:
    if not isinstance(gid, str) or not gid or "/" in gid:
        raise g.GroupError("Unknown group")
    ref = db.collection("groups").document(gid)
    snap = ref.get()
    data = snap.to_dict() if snap.exists else None
    if not data or uid not in data.get("memberUids", []):
        raise g.GroupError("You are not a member of this group")
    return ref, data


def add_expense(db: Any, uid: str, data: object, today: date) -> dict[str, str]:
    fs = _fs()
    ref, group = _group(db, data.get("groupId") if isinstance(data, dict) else None, uid)
    e = g.ExpenseInput.from_json(data, set(group["memberUids"]), today)
    doc = ref.collection("expenses").document()
    batch = db.batch()
    batch.set(
        doc,
        {
            "title": e.title,
            "amount": e.amount,
            "paidBy": e.paid_by,
            "mode": e.mode,
            "split": e.split,
            "date": e.date,
            "createdBy": uid,
            "deleted": 0,
            "createdAt": fs.SERVER_TIMESTAMP,
            "updatedAt": fs.SERVER_TIMESTAMP,
        },
    )
    batch.update(ref, {"updatedAt": fs.SERVER_TIMESTAMP})
    batch.commit()
    return {"expenseId": doc.id}


def delete_expense(db: Any, uid: str, data: object) -> dict[str, bool]:
    fs = _fs()
    ref, group = _group(db, data.get("groupId") if isinstance(data, dict) else None, uid)
    eid = data.get("expenseId") if isinstance(data, dict) else None
    if not isinstance(eid, str) or not eid or "/" in eid:
        raise g.GroupError("Unknown expense")
    doc = ref.collection("expenses").document(eid)
    snap = doc.get()
    if not snap.exists:
        raise g.GroupError("Unknown expense")
    if uid not in (snap.get("createdBy"), snap.get("paidBy"), group.get("ownerUid")):
        raise g.GroupError("Only the payer, the person who added it or the group owner can delete it")
    doc.update({"deleted": 1, "updatedAt": fs.SERVER_TIMESTAMP})
    ref.update({"updatedAt": fs.SERVER_TIMESTAMP})
    return {"ok": True}


def settle_up(db: Any, uid: str, data: object, today: date) -> dict[str, str]:
    fs = _fs()
    if not isinstance(data, dict):
        raise g.GroupError("Request must be an object")
    ref, group = _group(db, data.get("groupId"), uid)
    members = set(group["memberUids"])
    payer, receiver = data.get("from"), data.get("to")
    if payer not in members or receiver not in members or payer == receiver:
        raise g.GroupError("Choose two different group members")
    if uid not in (payer, receiver):
        raise g.GroupError("Only the payer or the receiver can record a payment")
    doc = ref.collection("settlements").document()
    batch = db.batch()
    batch.set(
        doc,
        {
            "from": payer,
            "to": receiver,
            "amount": g.amount(data.get("amount")),
            "date": g.iso_day(data.get("date"), today),
            "createdBy": uid,
            "deleted": 0,
            "createdAt": fs.SERVER_TIMESTAMP,
            "updatedAt": fs.SERVER_TIMESTAMP,
        },
    )
    batch.update(ref, {"updatedAt": fs.SERVER_TIMESTAMP})
    batch.commit()
    return {"settlementId": doc.id}


def leave_group(db: Any, uid: str, data: object) -> dict[str, bool]:
    fs = _fs()
    ref, group = _group(db, data.get("groupId") if isinstance(data, dict) else None, uid)
    expenses = [d.to_dict() for d in ref.collection("expenses").stream()]
    settlements = [d.to_dict() for d in ref.collection("settlements").stream()]
    if g.balances(expenses, settlements).get(uid, 0) != 0:
        raise g.GroupError("Settle up before leaving the group")
    rest = [m for m in group["memberUids"] if m != uid]
    update: dict[str, Any] = {
        "memberUids": fs.ArrayRemove([uid]),
        f"members.{uid}": fs.DELETE_FIELD,
        "updatedAt": fs.SERVER_TIMESTAMP,
    }
    if group.get("ownerUid") == uid and rest:
        update["ownerUid"] = rest[0]
    ref.update(update)
    return {"ok": True}
