"""The local speech hub client: one recording in, its text out (SPK-4, RESEARCH 7.2).

The hub serves the OpenAI-compatible POST /v1/audio/transcriptions. This is the only module
with network code, and it connects to this PC's loopback address only (BRG-4, D15): a request
for any other host, even a name that should mean this PC, is refused before it is built.
"""

import http.client
import json
import secrets

DEFAULT_PORT = 8231
LOOPBACK = "127.0.0.1"
PATH = "/v1/audio/transcriptions"
# The hub accepts the field for compatibility and serves its own fixed model.
MODEL = "whisper-1"


class HubError(Exception):
    """The hub is not running, did not answer in time, or answered with something unusable."""


def build_request(host, port, wav, language):
    """Return (path, headers, body) for one transcription. Refuse any host that is not loopback."""
    if host != LOOPBACK:
        raise ValueError(f"the speech hub must be on this PC (127.0.0.1), not {host!r}")
    if not isinstance(port, int) or not 0 < port < 65536:
        raise ValueError(f"bad port {port!r}")
    boundary = "taca" + secrets.token_hex(12)
    fields = [("model", MODEL), ("response_format", "json")]
    if language:
        fields.append(("language", language))
    parts = [
        f'--{boundary}\r\nContent-Disposition: form-data; name="{name}"\r\n\r\n{value}\r\n'.encode("utf-8")
        for name, value in fields
    ]
    parts.append(
        f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="command.wav"\r\n'
        "Content-Type: audio/wav\r\n\r\n".encode("ascii") + wav + b"\r\n"
    )
    parts.append(f"--{boundary}--\r\n".encode("ascii"))
    body = b"".join(parts)
    headers = {"Content-Type": f"multipart/form-data; boundary={boundary}", "Content-Length": str(len(body))}
    return PATH, headers, body


class HubClient:
    def __init__(self, port=DEFAULT_PORT, connection=http.client.HTTPConnection):
        self._host = LOOPBACK
        self._port = port
        self._connection = connection

    def transcribe(self, wav, language, timeout):
        """Return the recognised text. Raise HubError on any failure, within about timeout seconds."""
        path, headers, body = build_request(self._host, self._port, wav, language)
        connection = self._connection(self._host, self._port, timeout=timeout)
        try:
            connection.request("POST", path, body=body, headers=headers)
            response = connection.getresponse()
            raw = response.read()
            status = response.status
        except (OSError, http.client.HTTPException) as exc:
            raise HubError(f"the speech hub on port {self._port} did not answer: {exc}") from exc
        finally:
            connection.close()
        if status != 200:
            raise HubError(f"the speech hub answered {status}")
        try:
            text = json.loads(raw).get("text")
        except (ValueError, AttributeError) as exc:
            raise HubError("the speech hub's answer was not JSON with text") from exc
        if not isinstance(text, str):
            raise HubError("the speech hub's answer had no text")
        return text
