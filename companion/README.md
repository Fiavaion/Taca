# Taca companion

The Taca mod for Farming Simulator 25 cannot make sound or hear. This small program can. It
runs on the same PC, takes the lines of text the mod sends and says them aloud with a
Windows voice, and listens for voice commands when the player presses Taca's voice button.
It is optional: the mod works the same without it.

It speaks each line once, in order, never two at once. An urgent line goes to the front of
the queue but does not cut off the line already being spoken.

## What you need

- Windows, with Python 3.11 or newer.
- Nothing to install. The program uses only what comes with Python and Windows.
- The Windows voice is the one built into Windows (System.Speech). Pick the voice and its
  language in the Windows speech settings.
- For voice commands only: a microphone (the Windows default recording device), and the
  local speech hub running on this PC at `127.0.0.1:8231` (the speech project's
  `stt-daemon`). Without them, speech output still works and a voice command answers
  "Voice is not working".

## Start it

Open a terminal in the `companion` folder and run:

```
python -m taca_companion
```

It prints one line when it starts, one when the mod connects, and one when the mod goes
away. It prints more only when something is wrong. Start it before or after the game; both
work. It also copes with the game, or itself, being restarted.

## Stop it

Press Ctrl+C in the terminal. It removes its `session.xml` file and exits. If you close the
terminal window instead, the file stays behind and the mod simply notices, within a few
seconds, that the companion has gone.

## Options

| Option | Meaning |
|---|---|
| `--dir FOLDER` | The bridge folder. The default is `modSettings\FS25_Taca\bridge` inside the game's folder in your Documents (the real Documents folder, even if it is moved to OneDrive). The program creates it if it is missing. |
| `-v`, `--verbose` | Also log details. This includes the spoken text and what the microphone heard, which are left out otherwise. |
| `--hub-port PORT` | The port of the speech hub (default 8231). The hub is always on this PC (`127.0.0.1`); no other address can be set. |

If the mod reports a different folder than the one the companion uses, the companion prints
a warning with both. Restart it with `--dir` set to the one the mod reports.

Speech rate and volume are not options here. They come from the speech settings inside Taca.

## Check that it works: `send`

`send` sends one command to the mod and prints the mod's answer. Use it to check that the
companion and the mod can talk, with the game running and the companion started.

```
python -m taca_companion send game.board
python -m taca_companion send vehicle.lights on=true
```

Arguments are `key=value`. `true` and `false` are sent as booleans, numbers as numbers,
anything else as text. Add `--dir FOLDER` if you started the companion with it.

It prints one of:

- `ok`: the mod ran the command.
- `refused: <reason> - <words>`: the mod understood it and said no, for example when you
  are not in a vehicle.
- `no answer`: nothing came back within 2 seconds.

`send` does not start a second companion. It writes `command.xml` and then looks in
`state.json`, which the mod writes, for the answer to its request. So the companion that is
already running must be left running: the mod only reads commands while it sees that
companion's `session.xml`. `send` prints a warning if that file is missing.

A command id that does not exist is refused by the mod with `unknown_command`.

## Voice commands

Turn on voice in Taca's settings. Then:

1. Press the voice button once (no holding). The companion starts recording from the
   default microphone. It starts no new spoken line while it records: lines that arrive
   meanwhile wait and are spoken afterwards, in order.
2. Speak the command in English, for example "stop" or "the lights". Recording ends when
   you stop speaking (about one second of quiet), or after 6 seconds. Commands are spoken
   in English even when Taca's screens are set to Irish: the hub's recogniser has no Irish.
3. The recording goes to the speech hub on this PC, and the text that comes back is
   compared with the phrases of the commands that can run right now. Only those can match.
4. A clear match runs the command. An unsure one shows the one or two likeliest commands as
   large icons to click; nothing runs until you click. The same happens when what was
   heard could be a short form of another command ("lower" for "lower tool"). Anything
   else: Taca says it did not
   catch that. With no microphone or no hub, Taca says voice is not working.

Pressing the button again while it records cancels: the recording is dropped and nothing is
sent. The answer comes back within about 11 seconds; the mod gives up after 12.

The hub loads its model on its first request, which can take longer than that. If the first
voice command answers "Voice is not working", try again once the hub is loaded.

If the mod sends an event this version does not know, it is ignored.

### Saved clips (opt-in)

Only while "save clips" is on in Taca's settings, the recording of a confirmed command (one
that ran, or that you clicked in the choice) is kept, labelled with the command, so the
speech model can later be refined on the player's own voice. Nothing is kept while the
setting is off, and recordings that were cancelled or not confirmed are never kept.

Clips go in `modSettings\FS25_Taca\clips\`, beside the bridge folder: `audio\<id>.wav`
(16 kHz mono) and one line per clip in `manifest.jsonl` (the command's words, what the hub
heard, the length and the time). That is the sample part of the speech project's dataset
bundle (manifest version 4). The bundle's `bundle.json` header, which describes the
speaker, is not written by this program: add it in the speech project when importing. To
remove clips, delete the folder.

## Network

The companion listens on no port. It talks to the mod only through a Windows named pipe
(`\\.\pipe\FS25_Taca`) and four files in the bridge folder, all on this PC. Its one outgoing
connection is to the speech hub at `127.0.0.1` (this PC only), for voice commands; the code
refuses to build a request for any other address. It writes nothing outside
`modSettings\FS25_Taca\`. Nothing leaves the machine.

Tests read the code and check what it names: it may load only a listed set of standard
Python modules and Windows libraries, only the speech hub client may use HTTP, and the hub
client refuses every address but `127.0.0.1`. That catches network code added in the
ordinary way, and the plain ways of hiding it; it is not a proof against code written to get
past the check.

## If it is silent

1. Is the companion running, and did it print "the mod is connected"? If not, the mod does
   not see it: check that both use the same bridge folder.
2. Is speech turned on in Taca's settings? The mod only sends lines when it is.
3. Did it print "speech failed"? The Windows voice could not start. Check that Windows has a
   speech voice installed.
4. Did it print "please update the companion"? The mod is newer than this program.

## Tests (for the person maintaining the code)

From the repository root:

```
python -m pytest companion -q
```

The tests use `tmp_path`, a fake voice, a fake microphone and a fake speech hub, so they
are silent and never touch the game folder. Some tests, which run on Windows only, use a real
named pipe with a unique name and the real speech host with its output switched off. One
opens the real microphone for a moment and drops what it heard; it skips itself on a PC with
no recording device.
