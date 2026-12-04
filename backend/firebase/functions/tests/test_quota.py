from datetime import date

import pytest

from finance_backend.quota import QuotaExceeded, next_usage

DAY = date(2026, 12, 4)


def test_first_call_of_the_day_starts_at_one():
    assert next_usage(None, DAY) == {"day": "2026-12-04", "count": 1}


def test_counter_increases_within_the_day():
    assert next_usage({"day": "2026-12-04", "count": 3}, DAY)["count"] == 4


def test_counter_restarts_on_a_new_day():
    assert next_usage({"day": "2026-12-03", "count": 50}, DAY)["count"] == 1


def test_limit_is_enforced():
    with pytest.raises(QuotaExceeded):
        next_usage({"day": "2026-12-04", "count": 5}, DAY, limit=5)
