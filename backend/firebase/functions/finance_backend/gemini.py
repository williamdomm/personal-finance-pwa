"""Gemini Developer API (Google AI Studio key, free tier).

The key lives in Secret Manager as GEMINI_API_KEY and is injected into the function at runtime;
it is never in the app or the repository.
"""

from __future__ import annotations

import os
from functools import cache

MODEL = os.environ.get("GEMINI_MODEL", "gemini-flash-lite-latest")


@cache
def _client(api_key: str):  # pragma: no cover - needs network
    from google import genai
    from google.genai import types

    # The "-latest" aliases are served on v1beta only.
    return genai.Client(api_key=api_key, http_options=types.HttpOptions(api_version="v1beta"))


def generate_json(prompt: str, api_key: str) -> str:  # pragma: no cover - needs network
    from google.genai import types

    res = _client(api_key).models.generate_content(
        model=MODEL,
        contents=prompt,
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            temperature=0.1,
            max_output_tokens=2048,
        ),
    )
    return res.text or ""
