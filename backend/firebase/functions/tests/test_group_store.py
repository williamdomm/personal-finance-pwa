"""Group operations against the Firestore emulator (skipped when FIRESTORE_EMULATOR_HOST is unset).

Run: cd backend/firebase && npx firebase emulators:exec --only firestore --project demo-personal-finance \
       "functions/venv/bin/pytest -q functions/tests/test_group_store.py"
"""

import os
from datetime import date

import pytest

from finance_backend import group_store
from finance_backend.groups import GroupError

pytestmark = pytest.mark.skipif(not os.environ.get("FIRESTORE_EMULATOR_HOST"), reason="needs the Firestore emulator")
TODAY = date(2026, 12, 5)


@pytest.fixture
def db():
    from google.cloud import firestore

    client = firestore.Client(project="demo-personal-finance")
    yield client
    for col in ("groups", "invites"):
        for doc in client.collection(col).stream():
            for sub in doc.reference.collections():
                for d in sub.stream():
                    d.reference.delete()
            doc.reference.delete()


def token(name):
    return {"name": name, "picture": ""}


def test_full_group_flow(db):
    created = group_store.create_group(db, "an", token("An"), " Đà Lạt ")
    gid, code = created["groupId"], created["inviteCode"]
    group_store.join_group(db, "binh", token("Bình"), code.lower())
    group_store.join_group(db, "binh", token("Bình"), code)  # joining twice is a no-op
    group = db.collection("groups").document(gid).get().to_dict()
    assert group["name"] == "Đà Lạt"
    assert group["memberUids"] == ["an", "binh"]
    assert group["members"]["binh"]["name"] == "Bình"

    e = group_store.add_expense(
        db,
        "an",
        {"groupId": gid, "title": "Lẩu", "amount": 300_000, "paidBy": "an", "participants": ["an", "binh"]},
        TODAY,
    )
    exp = db.collection("groups").document(gid).collection("expenses").document(e["expenseId"]).get().to_dict()
    assert exp["split"] == {"an": 150_000, "binh": 150_000}

    with pytest.raises(GroupError):
        group_store.leave_group(db, "binh", {"groupId": gid})  # owes 150k
    group_store.settle_up(db, "binh", {"groupId": gid, "from": "binh", "to": "an", "amount": 150_000}, TODAY)
    group_store.leave_group(db, "binh", {"groupId": gid})
    assert db.collection("groups").document(gid).get().get("memberUids") == ["an"]


def test_outsiders_cannot_touch_a_group(db):
    gid = group_store.create_group(db, "an", token("An"), "Nhà")["groupId"]
    with pytest.raises(GroupError):
        group_store.add_expense(
            db, "eve", {"groupId": gid, "title": "x", "amount": 1, "paidBy": "eve", "participants": ["eve"]}, TODAY
        )
    with pytest.raises(GroupError):
        group_store.join_group(db, "eve", token("Eve"), "ZZZZZZ")


def test_only_payer_creator_or_owner_can_delete(db):
    created = group_store.create_group(db, "an", token("An"), "Nhà")
    gid = created["groupId"]
    group_store.join_group(db, "binh", token("Bình"), created["inviteCode"])
    group_store.join_group(db, "chi", token("Chi"), created["inviteCode"])
    e = group_store.add_expense(
        db,
        "binh",
        {"groupId": gid, "title": "Cafe", "amount": 90_000, "paidBy": "binh", "participants": ["binh", "chi"]},
        TODAY,
    )
    with pytest.raises(GroupError):
        group_store.delete_expense(db, "chi", {"groupId": gid, "expenseId": e["expenseId"]})
    group_store.delete_expense(db, "an", {"groupId": gid, "expenseId": e["expenseId"]})
    assert (
        db.collection("groups").document(gid).collection("expenses").document(e["expenseId"]).get().get("deleted") == 1
    )
