"""Per-user daily limit on online AI calls, kept in Firestore (`ai_usage/{uid}`).

Clients cannot read or write this collection (no rule matches it); only the Admin SDK can.
"""

from __future__ import annotations

from datetime import date
from typing import Any

DAILY_LIMIT = 50


class QuotaExceeded(Exception):
    """The user reached today's limit."""


def next_usage(current: dict[str, Any] | None, today: date, limit: int = DAILY_LIMIT) -> dict[str, Any]:
    """Pure rule: the counter restarts every day; raises when the limit is reached."""
    day = today.isoformat()
    count = int(current.get("count", 0)) if current and current.get("day") == day else 0
    if count >= limit:
        raise QuotaExceeded
    return {"day": day, "count": count + 1}


def consume(db: Any, uid: str, today: date, limit: int = DAILY_LIMIT) -> int:
    """Atomically counts one call for `uid`; returns the calls left today."""
    from google.cloud import firestore  # imported lazily so unit tests need no credentials

    ref = db.collection("ai_usage").document(uid)

    @firestore.transactional
    def run(tx: Any) -> dict[str, Any]:
        snap = ref.get(transaction=tx)
        usage = next_usage(snap.to_dict() if snap.exists else None, today, limit)
        tx.set(ref, {**usage, "updatedAt": firestore.SERVER_TIMESTAMP})
        return usage

    usage = run(db.transaction())
    return limit - int(usage["count"])
