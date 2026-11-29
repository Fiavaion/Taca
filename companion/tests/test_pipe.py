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


def test_a_blocked_handler_does_not_stop_the_pipe_being_drained(server):
    import threading

    name = pipe_name()
    release = threading.Event()
    lines = []

    def stuck(line):
        release.wait(10)  # a handler waiting on a lock, or on a frozen console
        lines.append(line)

    server(name, stuck)
    frame = b'{"event":"state","pad":"' + b"x" * 1000 + b'"}\n'
    count = 2000  # 2 MB, far beyond the 64 KB pipe buffer
    written = threading.Event()

    def mod():
        with open_client(name) as client:
            for _ in range(count):
                client.write(frame)
                client.flush()
        written.set()

    writer = threading.Thread(target=mod, daemon=True)
    writer.start()
    try:
        assert written.wait(5), "the writer was blocked: the pipe was not drained"
    finally:
        release.set()
    assert wait_until(lambda: len(lines) == count, 10)
