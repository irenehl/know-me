"""Background job worker placeholder.

Future: enqueue OCR → LLM extraction → biomarker matching tasks via Redis.
"""


def worker_status() -> dict[str, str | bool]:
    return {
        "implemented": False,
        "message": "Worker pipeline not configured yet",
    }
