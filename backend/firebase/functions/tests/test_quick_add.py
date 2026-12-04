from datetime import date

import pytest

from finance_backend.quick_add import (
    MAX_TEXT,
    InvalidRequest,
    QuickAddRequest,
    build_prompt,
    parse_model_answer,
)


def request(**over):
    data = {
        "text": "hôm qua phở 45k tiền mặt",
        "today": "2026-12-04",
        "expenseCategories": ["Ăn uống", "Di chuyển"],
        "incomeCategories": ["Lương"],
        "wallets": ["Tiền mặt", "Ngân hàng"],
        "defaultWallet": "Ngân hàng",
        **over,
    }
    return QuickAddRequest.from_json(data)


def test_valid_request_builds_the_prompt():
    prompt = build_prompt(request())
    assert "Today is 2026-12-04 (Friday)" in prompt
    assert "Expense categories: Ăn uống, Di chuyển." in prompt
    assert 'If no wallet is mentioned, use "Ngân hàng"' in prompt
    assert prompt.endswith("Note: «hôm qua phở 45k tiền mặt»")


@pytest.mark.parametrize(
    "over",
    [{"text": ""}, {"text": 42}, {"today": "04/12/2026"}, {"wallets": []}, {"wallets": "Cash"}],
)
def test_invalid_requests_are_rejected(over):
    with pytest.raises(InvalidRequest):
        request(**over)


def test_request_must_be_an_object():
    with pytest.raises(InvalidRequest):
        QuickAddRequest.from_json(["text"])


def test_text_is_cleaned_and_truncated():
    r = request(text="a«b»\nc\x00" + "x" * 1000)
    assert "«" not in r.text and "»" not in r.text and "\n" not in r.text
    assert len(r.text) == MAX_TEXT


def test_names_are_deduplicated_and_default_wallet_falls_back():
    r = request(wallets=["Cash", "Cash", "", 7, "Bank"], defaultWallet=None)
    assert r.wallets == ("Cash", "Bank")
    assert r.default_wallet == "Cash"


def test_model_answer_is_cleaned():
    answer = """Sure! {"items":[
      {"type":"expense","amount":45000,"category":"Ăn uống","wallet":"Tiền mặt","date":"2026-12-03","note":"phở"},
      {"type":"gift","amount":"30.000đ","date":"hôm qua","note":"cafe"},
      {"type":"income","amount":0},
      {"type":"income","amount":true},
      "nonsense"
    ]}"""
    items = parse_model_answer(answer)
    assert items == [
        {
            "type": "expense",
            "amount": 45000,
            "category": "Ăn uống",
            "wallet": "Tiền mặt",
            "toWallet": "",
            "date": "2026-12-03",
            "note": "phở",
        },
        {
            "type": "expense",
            "amount": 30000,
            "category": "",
            "wallet": "",
            "toWallet": "",
            "date": "",
            "note": "cafe",
        },
    ]


@pytest.mark.parametrize("answer", ["", "no json", "{broken", '{"items": "x"}', "[1, 2]"])
def test_unusable_answers_give_no_items(answer):
    assert parse_model_answer(answer) == []


def test_weekday_follows_the_given_date():
    assert "(Sunday)" in build_prompt(request(today=date(2026, 12, 6).isoformat()))
