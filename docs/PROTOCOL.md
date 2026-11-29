# PROTOCOL.md — the Taca bridge, protocol 1

How a program on the same PC talks to the Taca mod. It is written before any client code
(BRG-3) and is the contract for both sides: `FS25_Taca/src/bridge/` in the mod and
`companion/` in this repo. Nothing here has run in the game yet; spike S9 settles the
transport (PRD §7, M5).

The bridge exists for speech. The game's Lua sandbox has no sound synthesis, no microphone
and no sockets, so a companion program speaks Taca's text aloud and listens for voice
commands. The mod works the same with no companion running (BRG-5).

## 1. Rules

1. **Local only (BRG-4).** A named pipe and four files in the player's own game folder.
   The mod contains no network code. The companion listens on no network port; for voice
   commands it makes one kind of outgoing connection, to the speech hub on `127.0.0.1`,
   and refuses any other address.
2. **No extra powers (BRG-2).** The only thing a client can ask for is a command from the
   mod's command registry, run through the same checks as a mouse click. The only state
   sent out is what the player can already see on Taca's own screens.
3. **The mod decides what is spoken.** The companion speaks the `say` events it receives, in
   order, one at a time. It never composes text of its own.
4. **Every line of text comes from the mod's string table**, in the language the player
   chose, as a `text` (short, as shown) and a `speak` (as said) pair.

## 2. Where things are

The game's user folder varies (a `-profile` launch option, the Microsoft Store build). The
mod reports the real path in every `state` frame as `dir`; a client that cannot yet read a
frame uses the usual default below.

```
<Documents>\My Games\FarmingSimulator2025\modSettings\FS25_Taca\bridge\
    session.xml     written by the companion, read by the mod
    command.xml     written by the companion, read and deleted by the mod
    state.json      written by the mod: the latest `state` frame
    commands.json   written by the mod: the latest `commands` frame
\\.\pipe\FS25_Taca  hosted by the companion; the mod connects as a write-only client
```

All text is UTF-8. JSON frames never contain a raw newline.

The mod writes the pipe from the game's own thread, and that write waits while the pipe is
full. A client must therefore keep reading whatever else it is doing: the thread that reads
the pipe does nothing else and hands each line on to another. A client that stops reading
stops the game.

## 3. Presence and reconnecting

The mod sends nothing, writes nothing and polls no command file until a companion shows it
is there.

- The companion writes `session.xml` at start and rewrites it every second, adding 1 to
  `beat` each time, and deletes it on a clean exit. It writes to a temporary file in the same
  folder and renames it over the old one, retrying for up to a second if Windows refuses
  the rename because the mod has the file open.

  ```xml
  <session id="7f3a91c2" beat="412" protocol="1" name="taca-companion" version="0.1.0"/>
  ```

  `id` is a new random value each time the companion starts.
- The mod looks at `session.xml` every 2 s (an existence check first, so an absent companion
  costs one file check every 2 s). The companion is **present** while `id` or `beat` has
  changed within the last 6 s. The first time the mod sees the file only sets its starting
  point, so a file left behind by a companion that was closed without a clean exit never
  counts as one that is running; a companion that is running is noticed on the next check.
- On becoming present the mod deletes any stale `command.xml`, opens the pipe, sends `hello`
  and starts the timers in §4. If the pipe will not open it carries on with the files alone
  and tries the pipe again every 5 s.
- A changed `id` means the companion restarted: the mod closes its pipe handle, opens the
  pipe again at once, and sends `hello` and `commands` again. It also forgets the last
  command `id` it handled, so the new companion's first command is never taken for a repeat.
  (A write to a dead pipe does not reliably fail on Windows, so the mod cannot rely on write
  errors to notice a restart.)
- When the companion stops being present the mod closes the pipe, stops writing the files
  and stops polling. The speech commands report `disabled` until it returns.
- If `protocol` in `session.xml` differs from the mod's, the mod logs one warning and carries
  on. The companion compares the mod's `protocol` (in `hello` and `state`) with its own: if
  the mod's is higher it speaks nothing, sends no commands, and tells the user to update. Its
  heartbeat carries on.

## 4. Mod to companion

Every frame is one JSON object with an `event` key. Each frame is written as one line to the
pipe when the pipe is open. The two state-like frames are also written to their files, so a
client can work from the files alone (the S9 fallback). A file write is not atomic: a reader
that gets a parse error tries again on its next poll.

| `event` | When | Pipe | File |
|---|---|---|---|
| `hello` | once each time the pipe opens | yes | — |
| `state` | every 250 ms | yes | `state.json` |
| `commands` | on becoming present, and when the language changes | yes | `commands.json` |
| `say`, `ack`, `listen`, `confirmed` | when they happen | yes | inside `state.recent` |

### `hello`

```json
{"event":"hello","protocol":1,"mod":"FS25_Taca","modVersion":"0.5.0.0"}
```

### `state`

```json
{"event":"state","protocol":1,"modVersion":"0.5.0.0",
 "dir":"C:/Users/x/Documents/My Games/FarmingSimulator2025/modSettings/FS25_Taca/bridge/",
 "n":1234,"upMs":308250,"language":"en",
 "settings":{"speech":true,"ratePct":100,"volumePct":100,"voice":false,"saveClips":false},
 "context":"vehicle","mode":"drive","overlay":"board","paused":false,
 "vehicle":{"id":"abc","name":"Fendt 942","speedKph":12,"setKph":15,"workerActive":false},
 "board":{"attention":2,"working":1,"next":3},
 "listening":false,
 "can":["vehicle.stop","tool.lower","game.board"],
 "seq":57,
 "recent":[{"event":"say","seq":56,"kind":"toast","text":"Seeder is empty","speak":"The seeder is empty","urgent":true},
           {"event":"ack","seq":57,"req":"r17","ok":true}]}
```

- `n` counts `state` frames and `upMs` is the mod's running time; both start again when a
  save is loaded. `upMs` going backwards means the mod restarted.
- `context` is `foot`, `vehicle` or `menu`; `mode` is `walk`, `drive`, `look` or `tool`;
  `overlay` is the open Taca overlay's name and is absent when none is open. `vehicle` is
  absent on foot. The mod never writes `null`: a key with no value is left out.
- `settings` are the player's speech settings from Taca's own settings screen. The companion
  applies `ratePct` and `volumePct` to the next utterance. `ratePct` 100 is the voice's
  normal rate and each 10 points is one step on the voice's own scale; `volumePct` is 0 to
  100.
- `board` gives the three Farm Board column counts.
- `can` lists the ids of the commands that would run right now. A command not in the list
  would be refused.
- `seq` is the number of the newest event; `recent` holds the last 16 events, oldest first.

### Events and `seq`

`say`, `ack`, `listen` and `confirmed` are events. Each carries a `seq` that goes up by one per event.
Each is sent once on the pipe and then stays in `state.recent` until 16 newer ones push it
out. A client handles an event only if its `seq` is higher than the last one it handled, so
it does not matter whether an event arrived by the pipe, by the file, or both.

When a client starts, or sees `upMs` go backwards, or sees `seq` lower than its own last
one, it takes the frame's `seq` as already handled: old speech is never replayed. The
starting point comes from a `state` frame, so an event that reaches a client before its
first `state` frame is not handled; the mod sends a `state` frame straight after `hello` and
`commands`. A client that has both the pipe and the file uses the file only while the pipe
is quiet, so an older file is never mistaken for the mod starting again.

### `say`

```json
{"event":"say","seq":56,"kind":"toast","text":"Seeder is empty","speak":"The seeder is empty","urgent":true}
```

The companion speaks `speak`, queued behind anything it is still saying, never two at once
(SPK-3). `kind` says where the line came from: `toast` (a notice), `result` (what a command
did or why it could not), `step` (a work sequence moved on), `board` (the summary when the
Farm Board opens), `read` ("Read this"), `again` ("Say again"). An `urgent` line goes to the
front of the queue but does not cut off the one being spoken. `say` events are only sent
while the player's speech setting is on.

"Say again" is done in the mod: it sends the last line again as a new event with kind
`again`. The companion keeps no history.

### `ack`

```json
{"event":"ack","seq":57,"req":"r17","ok":false,"reason":"wrong_context","text":"Not in a vehicle"}
```

The answer to a command that carried a `req`. `reason` is one of the mod's reason codes
(`docs/ARCHITECTURE.md` §3) and `text` its words; both are absent when `ok` is true. A
command the mod never read gets no ack: a client treats 2 s without one as "no answer".

### `listen`

```json
{"event":"listen","seq":58,"on":true}
```

The player pressed the voice button. `on: true` starts one recording; `on: false` cancels a
recording that has not finished. See §6.

### `confirmed`

```json
{"event":"confirmed","seq":61,"command":"vehicle.lights"}
```

Which command the last recording was, now that it is certain: a `run` answer whose command
ran, or the option the player clicked after a `choose` answer (the click is what makes it
certain, whether or not the command then runs). It is what lets the companion label a clip
(§6). A `run` whose command was refused, and a picker that was closed, send nothing.

### `commands`

```json
{"event":"commands","language":"en","voiceLanguage":"en","items":[
  {"id":"tool.lower","label":"Lower tool","speak":"Lower the tool","icon":"tool_lower",
   "phrases":["lower tool","lower the tool"]}]}
```

The whole command registry, with `label` and `speak` in the current language. `phrases`
are the things a player can say for that command: lower-case words in the language
`voiceLanguage` names, which is the language a client asks its recogniser for. In protocol 1
that is always English, whatever `language` is, because the hub's recogniser has no Irish.
The first phrase is the English words on the command's button. A command with an empty
list cannot be run by voice: that is every command that needs an argument, and the mod
refuses one if a client names it anyway. No phrase belongs to two commands. The frame is
sent rarely (when a companion arrives and when the language changes); what can run *now* is
`state.can`.

## 5. Companion to mod

One command at a time, as a file the mod polls every 100 ms while a companion is present:

```xml
<command id="k3" req="r17" name="vehicle.lights" source="bridge">
    <arg key="on" type="b" value="true"/>
</command>
```

- `name` is a command id from the registry. Anything else is refused with `unknown_command`.
- `id` must differ from the previous command's `id`. The mod ignores a file whose `id` it has
  just handled (the same file read twice); it does not compare for "greater".
- `req` is optional; with it, the mod answers with an `ack`.
- `source` is `bridge` (the default) or `voice`.
- Each `arg` has a `key`, a `type` (`s` string, `n` number, `b` boolean) and a `value`. A
  command's arguments are listed in `docs/ARCHITECTURE.md` §6.
- The companion writes to a temporary file and renames it to `command.xml`. It writes the
  next command only when the previous file is gone (the mod deletes it after reading), or
  after 2 s, when it may overwrite.
- A file that cannot be parsed, or has no `name`, is deleted. If its `req` could be read the
  ack says `failed`.

The command runs through the registry exactly like a click: the same context check, the
same repeat filter, the same refusals.

## 6. Voice commands

1. The player presses the voice button once (`voice.listen`; a toggle, never a hold). The mod
   sets `state.listening` and sends `listen` with `on: true`.
2. The companion records until the speaker stops (or 6 s), sends the audio to the local
   speech hub with `voiceLanguage` as the language, and matches the text against the
   `phrases` of the commands in `state.can`.
   It starts no new line while it records: `say` lines that arrive meanwhile wait their
   turn. A line already being spoken is allowed to finish.
3. It reports the result with one command, `voice.heard`:

   | `status` | Other args | The mod then |
   |---|---|---|
   | `run` | `first` (a command id), `heard` | runs `first` with source `voice` |
   | `choose` | `first`, optionally `second`, `heard` | shows the one or two as large icons to click (SPK-5) |
   | `none` | `heard` (may be empty) | says it did not catch that |
   | `error` | — | says voice is not working |

   All four arguments are strings (`type="s"`), and the command is sent with
   `source="voice"`. The companion sends `run` only for a confident match, and never for a
   low one, nor when what was heard could be a short form of another command. The mod
   accepts as `first` or `second` only a command that has phrases. After `run` with a
   command that cannot run now it says why, as it would for a click; after `choose` it
   shows only the options that can run, and says it did not catch that when none can. An
   answer it cannot make sense of (an unknown `status`, a `run` without a speakable
   `first`) is refused with `failed`, and the mod says voice is not working.
4. `voice.heard` ends the listening state. If none arrives within 12 s the mod ends it and
   says voice is not working. Pressing the button again while listening sends `listen`
   with `on: false`; the companion drops the recording and sends nothing, and a new
   `listen` may follow at once. The mod sends the same when "Voice commands" is switched
   off mid-recording. A `voice.heard`
   that arrives when the mod is not listening is refused with `timeout` and runs nothing.
5. The ack of `voice.heard` says only that the answer was taken, not that a command ran.
   A `confirmed` event says which command the recording was: it follows a `run` whose
   command ran, and a click in the picker.
6. Clips (SPK-6). Only while `state.settings.saveClips` is true, the companion keeps the
   recording when a `confirmed` event names one of the commands it sent for that recording.
   The label is the command id and the first phrase of that command. Nothing else is kept,
   and nothing is kept when the setting is off.

Voice commands take no arguments in protocol 1. A command that flips a state (lights, the
engine, lowering a tool) therefore has no "on" or "off" phrase.

## 7. Versions

`protocol` is a whole number, now 1. New keys and new `event` values may be added without
changing it: a client ignores what it does not know. A change that would break an existing
client raises the number. `modVersion` and the companion's `version` are for logs only.

## 8. Timings

| What | Value |
|---|---|
| `state` frame | every 250 ms |
| Command poll | every 100 ms |
| Session check by the mod | every 2 s |
| Companion heartbeat | every 1 s |
| Present if the session changed within | 6 s |
| Pipe retry while present | every 5 s |
| Ack wait before "no answer" | 2 s |
| Events kept in `recent` | 16 |

## 9. Credit

The transport (pipe out, polled XML in, session file for restarts, dedupe on a different id,
delete after read) follows the design proven by the Farmhand Companion mod (MIT,
getflowkits/fs25-farmhand-mod, `scripts/Transport.lua` and `PROTOCOL.md`). Taca's frames,
events and presence rule are its own.
