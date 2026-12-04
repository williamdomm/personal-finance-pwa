"""Cloud Functions entry point (Python, ADR-0005). Deployed from backend/firebase by CI."""

from __future__ import annotations

from datetime import UTC, datetime, timedelta

from firebase_admin import firestore, initialize_app
from firebase_functions import https_fn, options

from finance_backend import gemini
from finance_backend.quick_add import InvalidRequest, QuickAddRequest, build_prompt, parse_model_answer
from finance_backend.quota import QuotaExceeded, consume

initialize_app()
options.set_global_options(region="asia-southeast1", max_instances=5, memory=options.MemoryOption.MB_256)

# Vietnam time decides "today" for the daily limit.
_VN = timedelta(hours=7)


@https_fn.on_call(timeout_sec=30)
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
        answer = gemini.generate_json(build_prompt(request))
    except Exception as e:
        raise https_fn.HttpsError(https_fn.FunctionsErrorCode.UNAVAILABLE, "AI is unavailable, try again") from e
    return {"items": parse_model_answer(answer), "left": left}
