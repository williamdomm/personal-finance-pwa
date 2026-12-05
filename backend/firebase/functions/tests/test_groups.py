from datetime import date

import pytest

from finance_backend.groups import (
    CODE_LENGTH,
    ExpenseInput,
    GroupError,
    balances,
    group_name,
    new_invite_code,
    normalize_code,
    split,
)

TODAY = date(2026, 12, 5)
MEMBERS = {"an", "binh", "chi"}


def test_equal_split_hands_out_the_remainder():
    assert split(100_000, "equal", ["an", "binh", "chi"]) == {"an": 33_334, "binh": 33_333, "chi": 33_333}


def test_shares_split_is_exact_and_proportional():
    parts = split(1_000_000, "shares", ["an", "binh", "chi"], {"an": 2, "binh": 1, "chi": 1})
    assert parts == {"an": 500_000, "binh": 250_000, "chi": 250_000}
    odd = split(100, "shares", ["an", "binh", "chi"], {"an": 1, "binh": 1, "chi": 1})
    assert sum(odd.values()) == 100


def test_exact_split_must_add_up():
    assert split(90_000, "exact", ["an", "binh"], {"an": 60_000, "binh": 30_000}) == {"an": 60_000, "binh": 30_000}
    with pytest.raises(GroupError):
        split(90_000, "exact", ["an", "binh"], {"an": 60_000, "binh": 20_000})


@pytest.mark.parametrize("weights", [{"an": 0, "binh": 1}, {"an": 1.5, "binh": 1}, {"an": True, "binh": 1}, {}])
def test_bad_shares_are_rejected(weights):
    with pytest.raises(GroupError):
        split(100, "shares", ["an", "binh"], weights)


def test_expense_input_validates_everything():
    e = ExpenseInput.from_json(
        {
            "title": " Lẩu\n tối thứ 6 ",
            "amount": 1_200_000,
            "paidBy": "an",
            "participants": ["an", "binh", "chi", "an"],
        },
        MEMBERS,
        TODAY,
    )
    assert e.title == "Lẩu tối thứ 6"
    assert e.date == "2026-12-05"
    assert e.split == {"an": 400_000, "binh": 400_000, "chi": 400_000}


@pytest.mark.parametrize(
    "over",
    [
        {"title": ""},
        {"amount": 0},
        {"amount": 10.5},
        {"amount": "100"},
        {"paidBy": "stranger"},
        {"participants": []},
        {"participants": ["an", "stranger"]},
        {"mode": "random"},
        {"date": "05/12/2026"},
    ],
)
def test_bad_expenses_are_rejected(over):
    data = {"title": "Cafe", "amount": 90_000, "paidBy": "an", "participants": ["an", "binh"], **over}
    with pytest.raises(GroupError):
        ExpenseInput.from_json(data, MEMBERS, TODAY)


def test_balances_follow_expenses_and_settlements():
    expenses = [
        {"paidBy": "an", "amount": 300, "split": {"an": 100, "binh": 100, "chi": 100}},
        {"paidBy": "binh", "amount": 60, "split": {"an": 30, "binh": 30}},
        {"paidBy": "chi", "amount": 999, "split": {"chi": 999}, "deleted": 1},
    ]
    settlements = [{"from": "chi", "to": "an", "amount": 100}]
    net = balances(expenses, settlements)
    assert net == {"an": 70, "binh": -70, "chi": 0}
    assert sum(net.values()) == 0


def test_invite_codes():
    code = new_invite_code()
    assert len(code) == CODE_LENGTH
    assert normalize_code(f" {code.lower()[:3]}-{code[3:]} ") == code
    for bad in ("", "ABC", "ABCDE0", 123):
        with pytest.raises(GroupError):
            normalize_code(bad)


def test_group_name_is_required():
    with pytest.raises(GroupError):
        group_name("   ")
    assert group_name("  Đà Lạt  2026 ") == "Đà Lạt 2026"
