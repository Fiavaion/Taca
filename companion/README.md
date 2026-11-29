# Taca companion

The Taca mod for Farming Simulator 25 cannot make sound. This small program can. It runs
on the same PC, takes the lines of text the mod sends, and says them aloud with a Windows
voice. It is optional: the mod works the same without it.

It speaks each line once, in order, never two at once. An urgent line goes to the front of
the queue but does not cut off the line already being spoken.

## What you need

- Windows, with Python 3.11 or newer.
- Nothing to install. The program uses only what comes with Python and Windows.
- The Windows voice is the one built into Windows (System.Speech). Pick the voice and its
  language in the Windows speech settings.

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
| `-v`, `--verbose` | Also log details. This includes the spoken text, which is left out otherwise. |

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

## What it does not do yet

Voice commands (microphone) come later and are not part of this version. If the mod sends
an event this version does not know, it is ignored.

## Network

The companion uses no network. It listens on no port and makes no connection. It talks to
the mod only through a Windows named pipe (`\\.\pipe\FS25_Taca`) and three files in the
bridge folder, all on this PC. It writes nothing anywhere else. A test checks that no
network code is in the program.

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

The tests use `tmp_path` and a fake voice, so they are silent and never touch the game
folder. Two tests, which run on Windows only, use a real named pipe with a unique name and
the real speech host with its output switched off.
