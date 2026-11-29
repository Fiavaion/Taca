import sys
import time
import uuid

import pytest

from conftest import wait_until

pytestmark = pytest.mark.skipif(sys.platform != "win32", reason="named pipes are Windows only")


def pipe_name():
    return rf"\\.\pipe\FS25_Taca_test_{uuid.uuid4().hex}"


def open_client(name):
    """Open the pipe the way the mod does: a plain write-only file."""
    deadline = time.monotonic() + 3
    while True:
        try:
            return open(name, "wb")
        except OSError:
            if time.monotonic() > deadline:
                raise
            time.sleep(0.02)


@pytest.fixture
def server():
    from taca_companion.pipe import PipeServer

    made = []

    def make(name, on_line):
        srv = PipeServer(name, on_line)
        assert srv.start()
        made.append(srv)
        return srv

    yield make
    for srv in made:
        srv.stop()


def test_round_trip_disconnect_and_second_client(server):
    name = pipe_name()
    lines = []
    server(name, lines.append)

    with open_client(name) as client:
        client.write('{"a":1}\n{"b":'.encode())
        client.flush()
        time.sleep(0.05)
        client.write('2}\n'.encode() + "caf\u00e9 \U0001F69C\n".encode("utf-8")[:-3])
        client.flush()
        time.sleep(0.05)
        client.write("caf\u00e9 \U0001F69C\n".encode("utf-8")[-3:])
    assert wait_until(lambda: len(lines) == 3)
    assert lines == ['{"a":1}', '{"b":2}', "caf\u00e9 \U0001F69C"]

    with open_client(name) as client:
        client.write(b"second client\n")
    assert wait_until(lambda: len(lines) == 4)
    assert lines[3] == "second client"


def test_bad_callback_does_not_end_the_connection(server):
    name = pipe_name()
    lines = []

    def on_line(line):
        lines.append(line)
        if line == "boom":
            raise ValueError("bad")

    server(name, on_line)
    with open_client(name) as client:
        client.write(b"boom\nnext\n")
    assert wait_until(lambda: lines == ["boom", "next"])


def test_stop_is_prompt_when_idle_and_when_a_client_is_silent(server):
    from taca_companion.pipe import PipeServer

    idle = PipeServer(pipe_name(), lambda line: None)
    assert idle.start()
    began = time.monotonic()
    idle.stop()
    assert time.monotonic() - began < 2

    name = pipe_name()
    lines = []
    silent = server(name, lines.append)
    client = open_client(name)
    client.write(b"hello\n")
    client.flush()
    assert wait_until(lambda: lines == ["hello"])
    began = time.monotonic()
    silent.stop()
    assert time.monotonic() - began < 2
    client.close()


def test_second_server_on_the_same_name_reports_failure():
    from taca_companion.pipe import PipeServer

    name = pipe_name()
    first = PipeServer(name, lambda line: None)
    assert first.start()
    try:
        assert PipeServer(name, lambda line: None).start() is False
    finally:
        first.stop()
