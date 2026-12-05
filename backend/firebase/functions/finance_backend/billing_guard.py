"""Kill switch: unlinks the billing account from the project when spending reaches the budget.

Cloud Billing sends budget updates to the Pub/Sub topic `billing-alerts` a few times a day. When the
project's budget reports a cost at or above the budget amount, `stop_billing` removes the billing
account, so no
further charges are possible; paid services stop and the project behaves like the free plan until
the owner re-links billing in the console. Data in Firestore and Authentication is kept.
"""

from __future__ import annotations

import base64
import json
from dataclasses import dataclass
from typing import Any

# The project-wide budget created for this project; spend caps per service have other names.
GUARDED_BUDGET = "Firebase Project personal-finance-2b338"
# The budget amount (set in the console, VND) is the limit; this is only a floor so a budget
# accidentally set to 0 does not unlink billing on the first tiny charge.
MIN_LIMIT = 1_000.0


@dataclass(frozen=True)
class BudgetUpdate:
    budget_name: str
    cost: float
    budget: float
    currency: str


def parse_message(data: bytes | str | None) -> BudgetUpdate | None:
    """Decodes a budget notification (JSON, possibly base64); None if it is not one."""
    if not data:
        return None
    raw = data if isinstance(data, bytes) else data.encode()
    try:
        payload: Any = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError):
        try:
            payload = json.loads(base64.b64decode(raw, validate=True))
        except (ValueError, json.JSONDecodeError):
            return None
    if not isinstance(payload, dict) or "costAmount" not in payload:
        return None
    try:
        return BudgetUpdate(
            budget_name=str(payload.get("budgetDisplayName", "")),
            cost=float(payload["costAmount"]),
            budget=float(payload.get("budgetAmount", 0)),
            currency=str(payload.get("currencyCode", "")),
        )
    except (TypeError, ValueError):
        return None


def should_stop(update: BudgetUpdate | None) -> bool:
    if update is None or update.budget_name != GUARDED_BUDGET:
        return False
    return update.cost >= max(update.budget, MIN_LIMIT)


def disable_billing(project_id: str, client: Any = None) -> bool:
    """Unlinks billing; returns False when it was already off."""
    if client is None:  # pragma: no cover - needs Google Cloud
        from google.cloud import billing_v1

        client = billing_v1.CloudBillingClient()
    name = f"projects/{project_id}"
    info = client.get_project_billing_info(name=name)
    if not info.billing_enabled:
        return False
    client.update_project_billing_info(name=name, project_billing_info={"billing_account_name": ""})
    return True
