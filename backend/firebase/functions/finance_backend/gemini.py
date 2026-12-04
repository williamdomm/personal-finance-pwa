"""Gemini on Vertex AI, called with the function's own service account (no API key anywhere)."""

from __future__ import annotations

import os
from functools import cache

MODEL = os.environ.get("GEMINI_MODEL", "gemini-2.5-flash-lite")
LOCATION = os.environ.get("GEMINI_LOCATION", "global")


@cache
def _client():  # pragma: no cover - needs Google Cloud
    from google import genai

    project = os.environ.get("GOOGLE_CLOUD_PROJECT") or os.environ.get("GCLOUD_PROJECT")
    return genai.Client(vertexai=True, project=project, location=LOCATION)


def generate_json(prompt: str) -> str:  # pragma: no cover - needs Google Cloud
    from google.genai import types

    res = _client().models.generate_content(
        model=MODEL,
        contents=prompt,
        config=types.GenerateContentConfig(
            response_mime_type="application/json",
            temperature=0.1,
            max_output_tokens=2048,
        ),
    )
    return res.text or ""
