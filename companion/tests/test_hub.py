import email.parser
import email.policy
import http.server
import json
import socket
import threading

import pytest

from taca_companion.hub import HubClient, HubError, build_request

WAV = b"RIFF\x00\x01binary\r\n--not-a-boundary\x00"


def parse_form(headers, body):
    """Read a multipart body back with the standard e-mail parser: {name: bytes}."""
    raw = f"Content-Type: {headers['Content-Type']}\r\n\r\n".encode() + body
    message = email.parser.BytesParser(policy=email.policy.HTTP).parsebytes(raw)
    return {part.get_param("name", header="content-disposition"): part.get_payload(decode=True)
            for part in message.iter_parts()}


@pytest.mark.parametrize("host", ["192.168.1.20", "10.0.0.1", "example.com", "0.0.0.0", "127.0.0.2",
                                  "localhost.example.com", "", "::", "8.8.8.8", "localhost", "::1",
                                  "127.0.0.1.example.com", None])
def test_a_request_for_any_host_but_this_pc_by_number_is_refused(host):
    with pytest.raises(ValueError):
        build_request(host, 8231, WAV, "en")


def test_the_loopback_address_is_allowed():
    path, _, _ = build_request("127.0.0.1", 8231, WAV, "en")
    assert path == "/v1/audio/transcriptions"


@pytest.mark.parametrize("port", [0, 70000, "8231", None])
def test_a_bad_port_is_refused(port):
    with pytest.raises(ValueError):
        build_request("127.0.0.1", port, WAV, "en")


def test_the_form_carries_the_wav_as_file_and_a_model_and_language():
    _, headers, body = build_request("127.0.0.1", 8231, WAV, "ga")
    assert headers["Content-Length"] == str(len(body))
    form = parse_form(headers, body)
    assert form["file"] == WAV
    assert form["model"] == b"whisper-1"
    assert form["language"] == b"ga"
    assert b'filename="command.wav"' in body


def test_no_language_field_when_the_language_is_unknown():
    _, headers, body = build_request("127.0.0.1", 8231, WAV, None)
    assert "language" not in parse_form(headers, body)


class FakeConnection:
    made = []

    def __init__(self, host, port, timeout):
        self.args = (host, port, timeout)
        self.closed = False
        FakeConnection.made.append(self)

    def request(self, method, path, body, headers):
        self.sent = (method, path, body, headers)

    def getresponse(self):
        return self

    def read(self):
        return self.answer

    def close(self):
        self.closed = True


def fake(status=200, answer=b'{"text": " Stop the tractor."}', error=None):
    class Connection(FakeConnection):
        def getresponse(self):
            if error:
                raise error
            self.status, self.answer = status, answer
            return self
    FakeConnection.made = []
    return Connection


def test_transcribe_posts_to_loopback_with_the_timeout_and_returns_text():
    client = HubClient(9000, fake())
    assert client.transcribe(WAV, "en", 4.5) == " Stop the tractor."
    connection = FakeConnection.made[0]
    assert connection.args == ("127.0.0.1", 9000, 4.5)
    assert connection.sent[:2] == ("POST", "/v1/audio/transcriptions")
    assert connection.closed


@pytest.mark.parametrize("connection", [
    fake(status=500), fake(answer=b"not json"), fake(answer=b"[1]"), fake(answer=b'{"text": 3}'),
    fake(error=ConnectionRefusedError()), fake(error=socket.timeout("timed out")),
])
def test_any_failure_is_a_hub_error(connection):
    with pytest.raises(HubError):
        HubClient(9000, connection).transcribe(WAV, "en", 1.0)
    assert FakeConnection.made[0].closed


def free_port():
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def test_no_hub_running_is_a_hub_error():
    with pytest.raises(HubError):
        HubClient(free_port()).transcribe(WAV, "en", 1.0)


def test_round_trip_with_a_real_loopback_server():
    seen = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_POST(self):
            body = self.rfile.read(int(self.headers["Content-Length"]))
            seen["form"] = parse_form(self.headers, body)
            answer = json.dumps({"text": "lights"}).encode()
            self.send_response(200)
            self.send_header("Content-Length", str(len(answer)))
            self.end_headers()
            self.wfile.write(answer)

        def log_message(self, *args):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    thread = threading.Thread(target=server.handle_request)
    thread.start()
    try:
        assert HubClient(server.server_address[1]).transcribe(WAV, "en", 5.0) == "lights"
    finally:
        thread.join(5)
        server.server_close()
    assert seen["form"]["file"] == WAV
