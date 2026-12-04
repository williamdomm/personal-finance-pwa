"""Cloud Functions entry point (Python, ADR-0005). Deployed from backend/firebase by CI."""

from __future__ import annotations

import logging
import os
from datetime import UTC, datetime, timedelta

from firebase_admin import firestore, initialize_app
from firebase_functions import https_fn, options, pubsub_fn
from firebase_functions.params import SecretParam

from finance_backend import billing_guard, gemini
from finance_backend.quick_add import InvalidRequest, QuickAddRequest, build_prompt, parse_model_answer
from finance_backend.quota import QuotaExceeded, consume

initialize_app()
options.set_global_options(region="asia-southeast1", max_instances=5, memory=options.MemoryOption.MB_256)

PROJECT = os.environ.get("GCLOUD_PROJECT") or os.environ.get("GOOGLE_CLOUD_PROJECT") or "personal-finance-2b338"

# Google AI Studio key (free tier), stored in Secret Manager.
GEMINI_API_KEY = SecretParam("GEMINI_API_KEY")

# Vietnam time decides "today" for the daily limit.
_VN = timedelta(hours=7)


@https_fn.on_call(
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
    """Kill switch: unlinks billing when the project budget reports any cost (see billing_guard)."""
    update = billing_guard.parse_message(event.data.message.data)
    if not billing_guard.should_stop(update):
        logging.info("Budget update, no action: %s", update)
        return
    changed = billing_guard.disable_billing(PROJECT)
    logging.warning("Budget exceeded (%s); billing %s", update, "disabled" if changed else "was already off")
