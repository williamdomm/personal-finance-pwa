"""Quick add with AI: validate the app's request, build the prompt, clean the model's answer.

The app only calls this when its offline parser and the on-device model (Gemini Nano) could not
handle a sentence. The prompt is built here, not by the app, so the function cannot be used as a
general-purpose model proxy.
"""

from __future__ import annotations

import json
import re
from dataclasses import dataclass
from datetime import date

MAX_TEXT = 500
MAX_NAMES = 100
MAX_NAME = 60
MAX_NOTE = 140
MAX_ITEMS = 20
MAX_AMOUNT = 100_000_000_000  # 100 billion VND

TYPES = ("expense", "income", "transfer")
_WEEKDAYS = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
_ISO_DAY = re.compile(r"^\d{4}-\d{2}-\d{2}$")


class InvalidRequest(ValueError):
    """The request from the app is malformed."""


@dataclass(frozen=True)
class QuickAddRequest:
    text: str
    today: date
    expense_categories: tuple[str, ...]
    income_categories: tuple[str, ...]
    wallets: tuple[str, ...]
    default_wallet: str

    @classmethod
    def from_json(cls, data: object) -> QuickAddRequest:
        if not isinstance(data, dict):
            raise InvalidRequest("Request must be an object")
        text = _clean(data.get("text"), MAX_TEXT)
        if not text:
            raise InvalidRequest("Empty text")
        try:
            today = date.fromisoformat(str(data.get("today", "")))
        except ValueError as e:
            raise InvalidRequest("today must be YYYY-MM-DD") from e
        wallets = _names(data.get("wallets"))
        if not wallets:
            raise InvalidRequest("At least one wallet is required")
        default_wallet = _clean(data.get("defaultWallet"), MAX_NAME) or wallets[0]
        return cls(
            text=text,
            today=today,
            expense_categories=_names(data.get("expenseCategories")),
            income_categories=_names(data.get("incomeCategories")),
            wallets=wallets,
            default_wallet=default_wallet,
        )


def _clean(value: object, limit: int) -> str:
    """One line of plain text: no control characters or prompt delimiters, at most `limit` chars."""
    if not isinstance(value, str):
        return ""
    s = re.sub(r"[\x00-\x1f\x7f«»]", " ", value)
    return re.sub(r"\s+", " ", s).strip()[:limit]


def _names(value: object) -> tuple[str, ...]:
    if not isinstance(value, list):
        return ()
    out: list[str] = []
    for v in value[:MAX_NAMES]:
        n = _clean(v, MAX_NAME)
        if n and n not in out:
            out.append(n)
    return tuple(out)


def build_prompt(req: QuickAddRequest) -> str:
    """Same instructions as the on-device prompt in the app (ParseQuickAddUseCase.buildPrompt)."""
    return (
        "You turn a short note about money (Vietnamese or English) into transactions for a personal finance app.\n"
        f"Today is {req.today.isoformat()} ({_WEEKDAYS[req.today.weekday()]}). Currency: VND. "
        '"k", "nghìn", "ngàn" = x1,000. "tr", "triệu", "củ" = x1,000,000. "1tr2" = 1,200,000.\n'
        f"Expense categories: {', '.join(req.expense_categories)}.\n"
        f"Income categories: {', '.join(req.income_categories)}.\n"
        f'Wallets: {", ".join(req.wallets)}. If no wallet is mentioned, use "{req.default_wallet}".\n'
        "Rules: one item per amount spent or received. If the user paid only a share of a bill, use the user's "
        'share. Moving money between the user\'s own wallets is type "transfer" with "wallet" (from) and '
        '"toWallet" (to). "date" is YYYY-MM-DD; resolve words like "yesterday", "hôm qua", "thứ 7". '
        '"note" is a short description in the user\'s own words and language. Pick "category" exactly from the '
        "lists above.\n"
        "Answer with JSON only, no explanation:\n"
        '{"items":[{"type":"expense|income|transfer","amount":0,"category":"","wallet":"","toWallet":"",'
        '"date":"YYYY-MM-DD","note":""}]}\n'
        f"Note: «{req.text}»"
    )


def parse_model_answer(text: str) -> list[dict[str, object]]:
    """Extracts the first JSON object of the model's answer and returns clean items."""
    m = re.search(r"\{[\s\S]*\}", text or "")
    if not m:
        return []
    try:
        data = json.loads(m.group(0))
    except json.JSONDecodeError:
        return []
    raw = data.get("items") if isinstance(data, dict) else None
    if not isinstance(raw, list):
        return []
    return [item for item in (_clean_item(x) for x in raw[:MAX_ITEMS]) if item]


def _amount(value: object) -> int:
    if isinstance(value, bool):
        return 0
    if isinstance(value, int | float):
        return round(value)
    if isinstance(value, str):
        digits = re.sub(r"\D", "", value)
        return int(digits) if digits else 0
    return 0


def _clean_item(x: object) -> dict[str, object] | None:
    if not isinstance(x, dict):
        return None
    amount = _amount(x.get("amount"))
    if amount <= 0 or amount > MAX_AMOUNT:
        return None
    kind = x.get("type") if x.get("type") in TYPES else "expense"
    day = str(x.get("date", ""))
    return {
        "type": kind,
        "amount": amount,
        "category": _clean(x.get("category"), MAX_NAME),
        "wallet": _clean(x.get("wallet"), MAX_NAME),
        "toWallet": _clean(x.get("toWallet"), MAX_NAME),
        "date": day if _ISO_DAY.match(day) else "",
        "note": _clean(x.get("note"), MAX_NOTE),
    }
