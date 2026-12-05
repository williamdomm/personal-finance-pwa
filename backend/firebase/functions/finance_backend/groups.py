"""Groups and split bills (FR-100, FR-101): validation and money maths, independent of Firestore.

All amounts are integer VND. Splits always add up exactly to the expense amount: remainders are
handed out one dong at a time in a deterministic order, so every client computes the same balances.
"""

from __future__ import annotations

import re
import secrets
from collections.abc import Iterable, Mapping
from dataclasses import dataclass
from datetime import date

MAX_AMOUNT = 100_000_000_000
MAX_NAME = 60
MAX_TITLE = 120
MAX_MEMBERS = 50
MODES = ("equal", "shares", "exact")
# No 0/O/1/I/L so codes are easy to read aloud and type.
CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
CODE_LENGTH = 6


class GroupError(ValueError):
    """The request breaks a group rule; the message is safe to show to the user."""


def clean_text(value: object, limit: int) -> str:
    if not isinstance(value, str):
        return ""
    s = re.sub(r"[\x00-\x1f\x7f]", " ", value)
    return re.sub(r"\s+", " ", s).strip()[:limit]


def group_name(value: object) -> str:
    name = clean_text(value, MAX_NAME)
    if not name:
        raise GroupError("Group name is required")
    return name


def new_invite_code() -> str:
    return "".join(secrets.choice(CODE_ALPHABET) for _ in range(CODE_LENGTH))


def normalize_code(value: object) -> str:
    code = re.sub(r"[^A-Za-z0-9]", "", value if isinstance(value, str) else "").upper()
    if len(code) != CODE_LENGTH or any(c not in CODE_ALPHABET for c in code):
        raise GroupError("Invalid invite code")
    return code


def amount(value: object) -> int:
    if isinstance(value, bool) or not isinstance(value, int | float) or value != int(value):
        raise GroupError("Amount must be a whole number of VND")
    v = int(value)
    if v <= 0 or v > MAX_AMOUNT:
        raise GroupError("Amount is out of range")
    return v


def iso_day(value: object, today: date) -> str:
    if value in (None, ""):
        return today.isoformat()
    try:
        return date.fromisoformat(str(value)).isoformat()
    except ValueError as e:
        raise GroupError("Date must be YYYY-MM-DD") from e


def _members(value: object, members: set[str], what: str) -> list[str]:
    if not isinstance(value, list) or not value:
        raise GroupError(f"Choose at least one {what}")
    out: list[str] = []
    for uid in value:
        if not isinstance(uid, str) or uid not in members:
            raise GroupError(f"Every {what} must be a group member")
        if uid not in out:
            out.append(uid)
    return out


def split(
    total: int, mode: str, participants: list[str], weights: Mapping[str, object] | None = None
) -> dict[str, int]:
    """Who owes how much of `total`.

    - equal: same share for everyone; the remainder goes 1 VND each to the first participants.
    - shares: proportional to positive integer weights (largest remainder method).
    - exact: the given amounts, which must add up to `total`.
    """
    if mode not in MODES:
        raise GroupError("Unknown split mode")
    if mode == "equal":
        base, rest = divmod(total, len(participants))
        return {uid: base + (1 if i < rest else 0) for i, uid in enumerate(participants)}
    weights = weights or {}
    if mode == "exact":
        parts = {uid: amount_or_zero(weights.get(uid)) for uid in participants}
        if sum(parts.values()) != total:
            raise GroupError("Exact amounts must add up to the total")
        return {uid: v for uid, v in parts.items() if v > 0}
    shares = {uid: share_weight(weights.get(uid)) for uid in participants}
    total_weight = sum(shares.values())
    raw = {uid: total * w / total_weight for uid, w in shares.items()}
    out = {uid: int(v) for uid, v in raw.items()}
    left = total - sum(out.values())
    for uid in sorted(participants, key=lambda u: (-(raw[u] - out[u]), participants.index(u)))[:left]:
        out[uid] += 1
    return {uid: v for uid, v in out.items() if v > 0}


def amount_or_zero(value: object) -> int:
    if value in (None, 0):
        return 0
    if isinstance(value, bool) or not isinstance(value, int | float) or value != int(value) or value < 0:
        raise GroupError("Amounts must be whole, non-negative numbers")
    return int(value)


def share_weight(value: object) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or not 1 <= value <= 1000:
        raise GroupError("Shares must be whole numbers from 1 to 1000")
    return value


@dataclass(frozen=True)
class ExpenseInput:
    title: str
    amount: int
    paid_by: str
    mode: str
    split: dict[str, int]
    date: str

    @classmethod
    def from_json(cls, data: object, members: set[str], today: date) -> ExpenseInput:
        if not isinstance(data, dict):
            raise GroupError("Request must be an object")
        title = clean_text(data.get("title"), MAX_TITLE)
        if not title:
            raise GroupError("Title is required")
        total = amount(data.get("amount"))
        paid_by = data.get("paidBy")
        if paid_by not in members:
            raise GroupError("The payer must be a group member")
        mode = data.get("mode", "equal")
        participants = _members(data.get("participants"), members, "participant")
        weights = data.get("weights") if isinstance(data.get("weights"), dict) else None
        return cls(
            title=title,
            amount=total,
            paid_by=str(paid_by),
            mode=str(mode),
            split=split(total, str(mode), participants, weights),
            date=iso_day(data.get("date"), today),
        )


def balances(expenses: Iterable[Mapping[str, object]], settlements: Iterable[Mapping[str, object]]) -> dict[str, int]:
    """Net balance per member: positive = others owe them, negative = they owe. Deleted rows are skipped."""
    net: dict[str, int] = {}
    for e in expenses:
        if e.get("deleted"):
            continue
        payer = str(e["paidBy"])
        net[payer] = net.get(payer, 0) + int(e["amount"])  # type: ignore[arg-type]
        for uid, part in dict(e["split"]).items():  # type: ignore[arg-type]
            net[uid] = net.get(uid, 0) - int(part)
    for s in settlements:
        if s.get("deleted"):
            continue
        payer, receiver, value = str(s["from"]), str(s["to"]), int(s["amount"])  # type: ignore[arg-type]
        net[payer] = net.get(payer, 0) + value
        net[receiver] = net.get(receiver, 0) - value
    return net
