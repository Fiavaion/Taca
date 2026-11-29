"""Small file helpers shared by the session and command writers and the state reader."""

import json
import os
import time
from pathlib import Path

RETRY_SECONDS = 1.0
RETRY_PAUSE = 0.02


def atomic_write(path, data, clock=time.monotonic, sleep=time.sleep, retry_seconds=RETRY_SECONDS):
    """Write data to a temporary file beside path, then rename it over path.

    Windows refuses the rename while the mod has the old file open. Retry for up to
    retry_seconds, then raise PermissionError.
    """
    path = Path(path)
    tmp = path.with_name(path.name + ".tmp")
    tmp.write_bytes(data)
    deadline = clock() + retry_seconds
    while True:
        try:
            os.replace(tmp, path)
            return
        except PermissionError:
            if clock() >= deadline:
                try:
                    tmp.unlink()
                except OSError:
                    pass
                raise
            sleep(RETRY_PAUSE)


def read_json_file(path):
    """Return the parsed object in a JSON file, or None when it is missing or not parseable yet."""
    try:
        raw = Path(path).read_bytes()
        return json.loads(raw)
    except (OSError, ValueError):
        return None
