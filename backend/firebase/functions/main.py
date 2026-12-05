"""Cloud Functions entry point (Python, ADR-0005). Deployed from backend/firebase by CI."""

from __future__ import annotations

import logging
import os
from datetime import UTC, datetime, timedelta

from firebase_admin import firestore, initialize_app
from firebase_functions import https_fn, options, pubsub_fn
from firebase_functions.params import SecretParam

from finance_backend import billing_guard, gemini, group_store
from finance_backend.groups import GroupError
from finance_backend.quick_add import InvalidRequest, QuickAddRequest, build_prompt, parse_model_answer
from finance_backend.quota import QuotaExceeded, consume

REGION = "us-central1"

initialize_app()
# us-central1 (Tier 1 pricing) keeps compute inside the free tier; Firestore stays in asia-southeast1.
options.set_global_options(region=REGION, max_instances=5, memory=options.MemoryOption.MB_256)

PROJECT = os.environ.get("GCLOUD_PROJECT") or os.environ.get("GOOGLE_CLOUD_PROJECT") or "personal-finance-2b338"

# Google AI Studio key (free tier), stored in Secret Manager.
GEMINI_API_KEY = SecretParam("GEMINI_API_KEY")

# Vietnam time decides "today" for the daily limit.
_VN = timedelta(hours=7)


@https_fn.on_call(
    invoker="public",
    timeout_sec=30,
    secrets=[GEMINI_API_KEY],
    service_account=f"functions-runtime@{PROJECT}.iam.gserviceaccount.com",
)
def parse_quick_add(req: https_fn.CallableRequest) -> dict[str, object]:
    """Online step of quick add (FR-013): only for signed-in users, after the offline parser and
    the on-device model. Input: the sentence plus category / wallet names. Output: {items, left}."""
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED, "Sign in to use online AI")
    try:
        request = QuickAddRequest.from_json(req.data)
    except InvalidRequest as e:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, str(e)) from e
    try:
        left = consume(firestore.client(), req.auth.uid, (datetime.now(UTC) + _VN).date())
    except QuotaExceeded as e:
        raise https_fn.HttpsError(
            https_fn.FunctionsErrorCode.RESOURCE_EXHAUSTED, "Daily online AI limit reached"
        ) from e
    try:
        answer = gemini.generate_json(build_prompt(request), GEMINI_API_KEY.value)
    except Exception as e:
        logging.exception("Gemini call failed")
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE, "AI is unavailable, try again") from e
    return {"items": parse_model_answer(answer), "left": left}


@pubsub_fn.on_message_published(
    topic="billing-alerts",
    service_account=f"stop-billing@{PROJECT}.iam.gserviceaccount.com",
    max_instances=1,
)
def stop_billing(event: pubsub_fn.CloudEvent[pubsub_fn.MessagePublishedData]) -> None:
    """Kill switch: unlinks billing when spending reaches the project budget (see billing_guard)."""
    update = billing_guard.parse_message(event.data.message.data)
    if not billing_guard.should_stop(update):
        logging.info("Budget update, no action: %s", update)
        return
    changed = billing_guard.disable_billing(PROJECT)
    logging.warning("Budget exceeded (%s); billing %s", update, "disabled" if changed else "was already off")


# ---------- Groups and split bills (FR-100, FR-101) ----------

# Callables are reachable by anyone (invoker "public"); each checks the Firebase ID token itself.
_RUNTIME_SA = f"functions-runtime@{PROJECT}.iam.gserviceaccount.com"


def _vn_today():
    return (datetime.now(UTC) + _VN).date()


def _group_call(req: https_fn.CallableRequest, action):
    if req.auth is None:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAUTHENTICATED, "Sign in to use groups")
    try:
        return action(firestore.client(), req.auth.uid)
    except GroupError as e:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.FAILED_PRECONDITION, str(e)) from e


# One callable for every group action, so a single warm instance serves them all.
_GROUP_ACTIONS = {
    "create": lambda db, uid, req: group_store.create_group(db, uid, req.auth.token, req.data.get("name")),
    "join": lambda db, uid, req: group_store.join_group(db, uid, req.auth.token, req.data.get("code")),
    "addExpense": lambda db, uid, req: group_store.add_expense(db, uid, req.data, _vn_today()),
    "deleteExpense": lambda db, uid, req: group_store.delete_expense(db, uid, req.data),
    "settleUp": lambda db, uid, req: group_store.settle_up(db, uid, req.data, _vn_today()),
    "leave": lambda db, uid, req: group_store.leave_group(db, uid, req.data),
}


@https_fn.on_call(invoker="public", service_account=_RUNTIME_SA)
def groups(req: https_fn.CallableRequest) -> dict[str, object]:
    """Groups and split bills (FR-100, FR-101). `data.action` picks the operation:
    create {name} · join {code} · addExpense {groupId, title, amount, paidBy, mode, participants, weights?, date?}
    · deleteExpense {groupId, expenseId} · settleUp {groupId, from, to, amount, date?} · leave {groupId}."""
    if not isinstance(req.data, dict) or req.data.get("action") not in _GROUP_ACTIONS:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.INVALID_ARGUMENT, "Unknown group action")
    action = _GROUP_ACTIONS[req.data["action"]]
    return _group_call(req, lambda db, uid: action(db, uid, req))
