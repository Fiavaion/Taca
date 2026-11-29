"""Command line: run the companion, or send one command to the mod."""

import argparse
import logging
import sys
import threading
from pathlib import Path

from . import PIPE_NAME, PROTOCOL, __version__
from .bridge import Bridge
from .clips import ClipStore
from .commands import CommandWriter, parse_arg, wait_for_ack
from .fsutil import read_json_file
from .hub import DEFAULT_PORT, HubClient
from .paths import default_bridge_dir
from .periodic import Periodic
from .pipe import PipeServer
from .recorder import WinmmRecorder
from .session import Session
from .speech import PowerShellBackend, Speaker
from .voice import VoiceSession

log = logging.getLogger("taca_companion")

POLL_SECONDS = 0.25


def _port(text):
    port = int(text)
    if not 0 < port < 65536:
        raise argparse.ArgumentTypeError("a port is a number from 1 to 65535")
    return port


def _parser():
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--dir", type=Path, help="the bridge folder (default: the game's modSettings\\FS25_Taca\\bridge)")
    common.add_argument("-v", "--verbose", action="store_true", help="also log details, including the spoken text")
    parser = argparse.ArgumentParser(prog="taca_companion", description="Speaks what the Taca mod sends.")
    sub = parser.add_subparsers(dest="action", required=True)
    run_parser = sub.add_parser("run", parents=[common], help="run the companion (the default)")
    run_parser.add_argument("--hub-port", type=_port, default=DEFAULT_PORT,
                            help=f"the port of the speech hub on 127.0.0.1 (default {DEFAULT_PORT})")
    send = sub.add_parser("send", parents=[common], help="send one command to the mod and print its answer")
    send.add_argument("command", help="a command id, for example vehicle.lights")
    send.add_argument("args", nargs="*", help="key=value; true/false are booleans, numbers are numbers")
    return parser


def _setup_logging(verbose):
    logging.basicConfig(
        level=logging.DEBUG if verbose else logging.INFO,
        format="%(asctime)s %(levelname)s %(message)s",
        datefmt="%H:%M:%S",
    )


def run(directory, stop, backend=None, pipe_name=PIPE_NAME, hub_port=DEFAULT_PORT, recorder=None):
    """Run until stop is set or Ctrl+C. Whatever ends it, the session file is removed."""
    directory.mkdir(parents=True, exist_ok=True)
    speaker = Speaker(backend or PowerShellBackend())
    voice = VoiceSession(
        recorder or WinmmRecorder(),
        HubClient(hub_port),
        CommandWriter(directory),
        speaker,
        ClipStore(directory.parent / "clips"),
        directory / "commands.json",
    )
    bridge = Bridge(speaker, voice, directory)
    session = Session(directory)
    pipe = PipeServer(pipe_name, bridge.on_pipe_line)
    poller = Periodic(bridge.poll, POLL_SECONDS, "state-file")
    try:
        speaker.start()
        session.start()
        pipe.start()
        poller.start()
        log.info("Taca companion %s running (protocol %d, bridge folder %s). Ctrl+C stops it.", __version__, PROTOCOL, directory)
        while not stop.wait(0.5):
            pass
    finally:
        poller.stop()
        pipe.stop()
        voice.stop()
        session.stop()
        speaker.stop()
        log.info("stopped")


def send(directory, command, raw_args):
    """Write one command and print the mod's answer. Return the exit code."""
    args = [parse_arg(text) for text in raw_args]
    state_path = directory / "state.json"
    state = read_json_file(state_path)
    protocol = state.get("protocol") if isinstance(state, dict) else None
    if isinstance(protocol, int) and protocol > PROTOCOL:
        print(f"The mod speaks protocol {protocol}, this program only {PROTOCOL}. Please update it.", file=sys.stderr)
        return 1
    if not (directory / "session.xml").exists():
        print("No companion is running, so the mod is not reading commands. Start it first.", file=sys.stderr)
    directory.mkdir(parents=True, exist_ok=True)
    req = CommandWriter(directory).send(command, args)
    ack = wait_for_ack(state_path, req)
    if ack is None:
        print("no answer")
        return 1
    if ack.get("ok") is True:
        print("ok")
        return 0
    print(f"refused: {ack.get('reason', 'unknown')} - {ack.get('text', '')}")
    return 1


def main(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    if not argv or (argv[0].startswith("-") and argv[0] not in ("-h", "--help")):
        argv.insert(0, "run")
    parser = _parser()
    options = parser.parse_args(argv)
    _setup_logging(options.verbose)
    directory = options.dir or default_bridge_dir()
    if options.action == "send":
        try:
            return send(directory, options.command, options.args)
        except ValueError as exc:
            parser.error(str(exc))
    try:
        run(directory, threading.Event(), hub_port=options.hub_port)
    except KeyboardInterrupt:
        pass
    return 0
