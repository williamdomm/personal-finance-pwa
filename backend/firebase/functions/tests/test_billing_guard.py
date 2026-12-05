import base64
import json
from types import SimpleNamespace

from finance_backend.billing_guard import GUARDED_BUDGET, disable_billing, parse_message, should_stop


def message(**over):
    body = {
        "budgetDisplayName": GUARDED_BUDGET,
        "costAmount": 0.0,
        "budgetAmount": 50_000.0,
        "currencyCode": "VND",
        **over,
    }
    return json.dumps(body).encode()


def test_no_cost_keeps_billing():
    assert not should_stop(parse_message(message()))


def test_small_costs_below_the_budget_keep_billing():
    assert not should_stop(parse_message(message(costAmount=12.5)))


def test_reaching_the_budget_stops_billing():
    assert should_stop(parse_message(message(costAmount=50_000)))
    assert should_stop(parse_message(message(costAmount=73_000.4)))


def test_a_tiny_budget_never_trips_on_the_first_dong():
    assert not should_stop(parse_message(message(budgetAmount=1.0, costAmount=5)))
    assert should_stop(parse_message(message(budgetAmount=1.0, costAmount=1_000)))


def test_base64_payload_is_accepted():
    assert should_stop(parse_message(base64.b64encode(message(costAmount=60_000))))


def test_other_budgets_are_ignored():
    assert not should_stop(parse_message(message(budgetDisplayName="Generated spend cap", costAmount=99_999)))


def test_garbage_is_ignored():
    for data in (None, b"", b"not json", b"[1,2]", json.dumps({"x": 1}).encode(), message(costAmount="abc")):
        assert not should_stop(parse_message(data))


class FakeBilling:
    def __init__(self, enabled):
        self.enabled = enabled
        self.updates = []

    def get_project_billing_info(self, name):
        return SimpleNamespace(billing_enabled=self.enabled)

    def update_project_billing_info(self, name, project_billing_info):
        self.updates.append((name, project_billing_info))
        self.enabled = False


def test_disable_billing_unlinks_the_account():
    fake = FakeBilling(enabled=True)
    assert disable_billing("p1", fake) is True
    assert fake.updates == [("projects/p1", {"billing_account_name": ""})]


def test_disable_billing_is_idempotent():
    fake = FakeBilling(enabled=False)
    assert disable_billing("p1", fake) is False
    assert fake.updates == []
