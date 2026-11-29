# Taca architecture and module contracts

This file is the contract every module is written against. `docs/PRD.md` says *what* the mod
does; this file says *how the code is cut up* and what each piece promises. When code and this
file disagree, fix one of them in the same change.

Engine facts (function names, signatures, evidence) live in `docs/engine/*.md`. No file outside
`FS25_Taca/src/engine/` may mention a game global.

## 1. Layers

```
input (mouse, keys, console, bridge)
        │
        ▼
src/control   modes and per-frame control loops        ─┐
src/ui        Action Wheel, Farm Board, toasts, …      ─┤ call only: core + commands + ports
        │                                               │
        ▼                                               │
src/commands  every player-triggerable behaviour  ◄─────┘
        │        (pure Lua given a `ports` table)
        ▼
src/core      registry, models, maths, strings (pure Lua, no ports, no engine)
        ▲
        │ plain-table snapshots
src/engine    adapters: the only code that touches game globals; implements `ports`
```

Rules:

1. `src/core/` is pure: it uses only the Lua 5.1 ∩ Luau standard library and the `Taca` table.
   No `os`, `io`, `require`, `print`, `debug`, `coroutine`, `loadstring`, `setfenv`, `getfenv`,
   `module`, `goto`, `table.move`, `table.pack`, `table.unpack` (use the global `unpack`).
   Time is always passed in (`nowMs`), never read.
2. `src/commands/`, `src/control/`, `src/ui/`, `src/diag/`, `src/bridge/` may use core and the
   `ports` table they are handed. They never touch a game global either.
3. `src/engine/` implements the ports. Every function that calls the game carries a comment
   naming the ledger file and entry, `-- control.md: <entry heading>`. A call with no ledger entry is not
   written; it becomes an open item instead.
4. The code must be valid in **both** Lua 5.1 (unit tests) and Luau (the game). No Luau-only
   syntax (`continue`, `+=`, type annotations, `if-then-else` expressions, string interpolation)
   and nothing Lua 5.1 has that Luau lacks.
5. Engine calls that could throw on a nil are wrapped by `Taca.Safe.call` at the adapter
   boundary, so a game patch degrades one feature instead of erroring every frame.

## 2. Files and loading

The game loads `FS25_Taca/src/main.lua` (the only `extraSourceFiles` entry). `main.lua` creates
the global `Taca` table and loads every other file, in the order listed in
`FS25_Taca/src/manifest.lua`, with the game's `source()`.

Every other file has this shape and defines exactly one module table:

```lua
local Thing = {}
Thing.__index = Thing          -- only when instances are created

function Thing.new(deps) ... end

Taca.Thing = Thing
```

`manifest.lua` returns nothing; it assigns `Taca.MANIFEST = { core = {...}, commands = {...},
engine = {...}, control = {...}, ui = {...}, diag = {...}, bridge = {...} }`, each a list of
paths relative to the mod root. Tests load the same lists (`spec/support/load.lua`), so a file
missing from the manifest fails a spec, not the game.

Naming: files are `PascalCase.lua` and define `Taca.PascalCase`. Functions are `camelCase`.
Constants are `UPPER_SNAKE`. Command ids are `dotted.lower`. String ids are `dotted.lower`.

## 3. Shared conventions

### Results
Anything that can fail returns `ok, reason` where `ok` is a boolean and `reason` is a reason
code from `Taca.Reasons` (a string such as `"no_vehicle"`), or `nil` when `ok` is true. Nothing
in commands, control or UI throws on a normal failure.

### Reason codes (`Taca.Reasons`)
`Reasons.CODES` is a set of every code. `Reasons.stringId(code)` returns the string id
`"reason.<code>"`. Initial codes: `unknown_command`, `wrong_context`, `too_soon`, `no_vehicle`,
`no_tool`, `not_supported`, `already`, `blocked`, `engine_off`, `worker_active`, `no_worker`,
`assist_unavailable`, `nothing_in_range`, `not_owned`, `not_found`, `busy`, `timeout`,
`failed`, `engine_error`, `no_field`, `no_job`, `empty`, `full`, `paused`, `not_ready`,
`disabled`, `nothing_said`.

### Strings (`Taca.Strings`)
All user-facing text. `Strings.TABLES[lang][id] = { label = "...", speak = "..." }`.
`Strings.setLanguage(lang)`, `Strings.label(id, args)`, `Strings.speak(id, args)`,
`Strings.has(id)`. Placeholders are `{name}` and are filled from `args`. A missing id returns
the id itself and is reported once through `Taca.Log.warn`. English lives in
`src/core/strings/En*.lua`, one file per area, Irish in the `Ga*.lua` file of the same name. Rules checked by specs:
every id has a non-empty `label` and `speak`; command labels are at most 3 words; card texts at
most 6 words once placeholders are filled with typical values.

### Logging (`Taca.Log`)
`Log.setSink(fn)`, `Log.setLevel("error"|"warn"|"info"|"debug")`, `Log.error/warn/info/debug(fmt, ...)`.
Every line is `[Taca] LEVEL message`. Default level `warn` (quiet). The engine layer installs
the sink (`print`). Core never prints.

### Time
Milliseconds since mission start as a number, passed in as `nowMs` or `dtMs`.

## 4. The state snapshot

Built by `Taca.StateBuilder.build(services)` (in `src/commands/`, pure given ports) and
handed to `canRun`/`run`. Plain tables only. Absent facts are `nil`, never guessed.

```lua
state = {
  nowMs = 0,
  context = "vehicle" | "foot",
  paused = false,
  mode = "drive" | "look" | "tool" | "walk",              -- from ModeMachine
  overlay = nil | "wheel" | "board" | "picker" | "resume" | "settings" | "actions",
  supports = { save = false, showField = false, sendWorker = false },   -- see below
  vehicle = nil | {
    id = "uniqueId", name = "Fendt 942",
    speedKph = 0, direction = 1,              -- 1 forward, -1 reverse
    maxKph = 50,
    motorOn = true,
    cruiseOn = false, cruiseKph = 0,
    lightsOn = false, beaconOn = false,
    workerActive = false, canStartWorker = true,
    assistAvailable = true, assistActive = false, assistLines = false,
    attachTarget = nil | { name = "Plough" }, -- something attachable in range
    hasToolAxes = false,
    tools = {                                  -- every attached implement, attach order
      { id = "uniqueId", name = "Seeder", selected = true, kind = "seeder",
        canLower = true, lowered = false,
        canFold = true, unfolded = false, folding = false,
        canPower = true, on = false,
        canTip = false, tipping = false,
        hasPipe = false, pipeOut = false,
        hasCover = false, coverOpen = false,
        workKph = 15 },
    },
  },
  foot = nil | { enterTarget = nil | { id = "uniqueId", name = "Fendt 942" } },
}
```

`supports` says what this game build lets Taca do at all, read from the ports' `can...`
functions. A command that needs one has `canRun = Taca.StateBuilder.supported(name)` and
answers `not_supported` without it, so a screen shows it dimmed instead of offering a button
that cannot work. All three are false until an in-game check names the game call (spikes S4,
S8).

`kind` is one of `seeder`, `plough`, `cultivator`, `sprayer` (takes herbicide), `spreader`
(takes lime), `fertiliser` (manure, slurry: fertilises only), `mower`, `header`, `trailer`,
`loader`, `baler`, `other`.

## 5. Ports (the adapter interface)

`ports` is a table of tables. Every function returns `ok, reason` unless stated. Commands and
control code are written against this list; `src/engine/` implements it; specs use
`spec/support/fake_ports.lua`.

```
ports.clock.nowMs() -> number

ports.game.isPaused() -> bool            ports.game.setPaused(bool)
ports.game.timeScale() -> number         ports.game.stepTimeScale(+1|-1)
ports.game.canSave() -> bool             ports.game.save()
ports.game.day() -> int, minuteOfDay
ports.game.loadedMods() -> { "FS25_x", ... }
ports.game.context() -> "vehicle"|"foot"|"menu"
ports.game.info() -> { modVersion, gameVersion, hooks = {names}, actions = {names}, specializations = {names} }
ports.game.log(line)                     -- one line to log.txt, already prefixed
ports.game.registerConsole(name, help, fn(argsText) -> text)   -- removed again on unload

ports.vehicle.snapshot() -> table|nil    -- the `state.vehicle` table above
ports.vehicle.setMotor(bool)
ports.vehicle.setSteer(axis)             -- -1..1, called every frame Taca steers (not while a worker or the steering assist does)
ports.vehicle.setTargetSpeed(kph, direction)   -- called every frame; 0 kph = hold stopped.
                                         -- Uses the game's own cruise control (minimalism ladder)
ports.vehicle.stop()                     -- brake to stop, cruise off
ports.vehicle.setLights(bool)
ports.vehicle.setBeacon(bool)            ports.vehicle.changeDirection()
ports.vehicle.nextCamera()               ports.vehicle.lookBehind(bool)
ports.vehicle.setToolAxes(x, y, pairIndex)  -- tool mode; (0,0) stops all axes
ports.vehicle.toolAxisPairs() -> int

ports.tool.setLowered(target, bool)      -- target: nil = the selected tool, "all" = every
ports.tool.setUnfolded(target, bool)     --   attached tool that can, or one tool's id
ports.tool.setOn(target, bool)
ports.tool.attachNearest()               ports.tool.detachSelected()
ports.tool.toggleTip()                   -- these three act on the selected tool if it can,
ports.tool.togglePipe()                  --   else on the first attached tool that can
ports.tool.toggleCover()
ports.tool.selectNext()                  -- the game's own cycle, which includes the vehicle itself

ports.assist.setWorker(bool)             ports.assist.setSteer(bool)
ports.assist.toggleLines()

ports.fleet.list() -> { vehicleCard, ... }   -- see FleetModel; fills are { kind, name, pct }
ports.fleet.enter(vehicleId)             ports.fleet.leave()

ports.player.snapshot() -> table|nil     -- the `state.foot` table above
ports.player.setWalk(forward, run)       -- forward -1..1, called every frame while latched
ports.player.enterNearest()

ports.camera.setLookEnabled(bool)        -- true: mouse moves the camera; false: it does not
ports.camera.setZoomEnabled(bool)        -- false: the mouse wheel sets speed, so it must not zoom
ports.input.mouseDelta() -> dx, dy       -- since last frame, normalised screen units
ports.input.setCursor(bool)

ports.ai.activeJobs() -> { jobCard, ... }    -- see JobsModel
ports.ai.subscribe({ started = fn(jobCard), stopped = fn(stopInfo) })   ports.ai.unsubscribe()
                                             -- stopInfo = { jobId, vehicleId, vehicleName, reasonClass }
ports.ai.stopJob(jobId)
ports.ai.canSendToField() -> bool            -- false until spike S8 passes
ports.ai.sendToField(vehicleId, fieldId)     -- BRD-10

ports.fields.list() -> { { id, name, areaHa, x, z }, ... }   -- owned fields only
ports.fields.scan(fieldId) -> fieldSnapshot|nil              -- see FieldAdvice; expensive
ports.fields.rules() -> { plough = bool, lime = bool, weeds = bool }
ports.fields.canShowOnMap() -> bool          ports.fields.showOnMap(fieldId)

ports.animals.list() -> { { id, name, foodPct, waterPct, count }, ... }

ports.storage.loadSettings() -> table    ports.storage.saveSettings(table)
ports.storage.loadSave() -> table|nil    ports.storage.saveSave(table)
ports.storage.writeDiag(name, text)      ports.storage.settingsPath() -> string
ports.storage.onGameSave(fn)             -- fn() runs each time the game saves

ports.sound.play(cueId)
ports.render.*                           -- see section 9
ports.bridge.dir() -> string|nil          -- modSettings/FS25_Taca/bridge/; the companion creates it
ports.bridge.readSession() -> { id, beat, protocol }|nil     -- the companion's session.xml
ports.bridge.readCommand() -> { id, req, name, source, args = { { key, type, value } } }|nil
                                         -- attribute strings; the file is deleted once read
ports.bridge.clearCommand()
ports.bridge.openPipe()                  ports.bridge.closePipe()
ports.bridge.writePipe(line)             ports.bridge.writeFile(name, text)   -- state.json, commands.json
```

## 6. Commands

### Registry (`Taca.CommandRegistry`)

```lua
local reg = Taca.CommandRegistry.new({ minIntervalMs = 250 })
reg:register({
  id = "vehicle.stop", group = "vehicle",
  icon = "stop", string = "cmd.vehicle.stop",       -- Strings id (label ≤ 3 words + speak)
  context = "vehicle" | "foot" | "any",
  canRun = function(state) return ok, reason end,   -- pure, cheap, no side effects
  run = function(state, args, ports) return ok, reason end,
  repeatable = false,                                -- true: exempt from the rate limit
})
reg:get(id) -> def|nil
reg:list() -> { def, ... }                           -- registration order
reg:canRun(id, state) -> ok, reason                  -- includes the context check
reg:dispatch(id, state, args, source) -> result
reg:onResult(fn)                                     -- fn(result) after every dispatch
reg:setMinInterval(ms)
```

`result = { id, ok, reason, source, nowMs, args }`. `dispatch` order: unknown id →
`unknown_command`; context mismatch → `wrong_context`; same id accepted less than
`minIntervalMs` ago (and not `repeatable`) → `too_soon`; `canRun` false → its reason; then
`pcall(run)`. A thrown error becomes `ok = false, reason = "engine_error"` and is logged; it
never propagates (CMD-3). `source` says who asked: `"input"` (a button or key), `"mouse"`
(smart click), `"wheel"`, `"board"` (any full-screen view), `"actions"`, `"console"`,
`"check"`, `"sequence"`, `"code"`, and from the companion `"bridge"` and `"voice"`. The rate limit
applies per command id and only to accepted dispatches.

`ports` reaches `run` through `reg.ports` (set once by `main.lua`); `dispatch` passes it as the
third argument.

### Command catalogue

Defined in `src/commands/*.lua`. Each file defines one module with
`register(reg, services)`; `services` is the table `Taca.App` builds: `{ ports, modes, speed,
pace, toolAxes, sequencer, settings, overlays, attention, fleet }`. Commands reach models
through `services` and the game through `ports` (also passed as `run`'s third argument).

| id | context | does | key failure reasons |
|---|---|---|---|
| `vehicle.engine` | vehicle | motor on/off (`args.on` optional = toggle) | `worker_active` |
| `vehicle.stop` | vehicle | brake to stop, cruise off, speed setpoint 0 (`repeatable`) | — |
| `vehicle.speed.up` / `.down` | vehicle | one setpoint step (`repeatable`) | `worker_active` |
| `vehicle.speed.set` | vehicle | `args.kph`, `args.direction` | `worker_active` |
| `vehicle.cruise` | vehicle | cruise on/off | `engine_off` |
| `vehicle.lights` / `vehicle.beacon` | vehicle | toggle | — |
| `vehicle.direction` | vehicle | change driving direction | `not_supported` |
| `vehicle.camera` | vehicle | next camera | — |
| `vehicle.lookbehind` | vehicle | toggle look-behind latch | `not_supported` |
| `tool.lower` / `tool.fold` / `tool.power` | vehicle | toggle on selected tool (`args.on`, `args.all`) | `no_tool`, `not_supported`, `blocked` |
| `tool.attach` | vehicle | attach nearest, or detach selected when nothing is in range | `nothing_in_range` |
| `tool.unload` / `tool.pipe` / `tool.cover` | vehicle | toggle | `no_tool`, `not_supported` |
| `tool.next` | vehicle | select next tool | `no_tool` |
| `assist.worker` | vehicle | start/stop the AI worker on this vehicle | `not_ready` |
| `assist.steer` | vehicle | steering assist on/off | `assist_unavailable` |
| `assist.lines` | vehicle | steering lines on/off | `assist_unavailable` |
| `fleet.next` / `fleet.prev` | any | switch vehicle (favourites first) | `not_found` |
| `fleet.enter` | any | `args.id` | `not_found`, `not_owned` |
| `fleet.leave` | vehicle | get out | — |
| `fleet.picker` | any | open the vehicle picker (M4) | — |
| `mode.look` | vehicle | toggle Drive ↔ Look | — |
| `mode.tool` | vehicle | toggle Tool mode | `not_supported` |
| `mode.toolaxes` | vehicle | next axis pair | `not_supported` |
| `mode.walk` | foot | walk latch on/off | — |
| `walk.stop` | foot | stand still: Stop on foot (`repeatable`) | — |
| `walk.faster` / `walk.slower` | foot | one pace step (`repeatable`) | — |
| `foot.enter` | foot | enter the nearest vehicle | `nothing_in_range` |
| `smart.click` | any | run the single hinted action (off by default); the router sends it only when it can run, so an ordinary click says nothing | `disabled`, `nothing_in_range` |
| `work.start` / `work.stop` | vehicle | run the work sequence (section 7) | `no_tool`, `busy` |
| `game.wheel` / `game.board` | any | open the overlay | — |
| `game.pause` | any | toggle pause | — |
| `game.time.faster` / `.slower` | any | time-scale step | — |
| `game.save` | any | save the game | `not_supported`, `busy` |
| `worker.stop` | any | `args.jobId` | `no_job` |
| `worker.send` | any | `args.vehicleId`, `args.fieldId` (S8) | `not_supported` |
| `field.show` | any | `args.fieldId` on the map | `not_supported`, `no_field` |
| `board.dismiss` | any | `args.key`: hide one attention item until it recurs | `not_found` |
| `wheel.more` | any | switch the open wheel to its other ring | — |
| `overlay.close` | any | close whichever overlay is open | — |
| `game.settings` | any | open the Taca settings overlay | — |
| `game.actions` | any | open the "All actions" screen | — |
| `speech.again` | any | say the last line again (SPK-3) | `disabled`, `nothing_said` |
| `speech.read` | any | say the Taca element under the pointer, else the hint line, else the mouse mode (SPK-2) | `disabled` |
| `voice.listen` | any | start listening for one voice command, or cancel it (SPK-4); a toggle | `disabled` |
| `voice.heard` | any | the companion's answer: `args.status` (`run`, `choose`, `none`, `error`), `args.first`, `args.second`, `args.heard` (PROTOCOL §6) | `disabled`, `timeout`, `failed` |

No command spends money, sells, deletes or resets anything (D14). A spec asserts the catalogue
contains no such id and that `ports` has no such function.

Toggles accept `args.on` (boolean) to force a state; without it they flip the state read from
the snapshot. A command whose effect is instant confirms it by reading the snapshot back
through its port before returning `ok` (CMD-4). A command whose effect takes time (fold,
lower) returns `ok` once the game accepted the request; the Sequencer's wait condition
confirms the end state.

## 7. Sequences (`Taca.Sequencer`)

```lua
local seq = Taca.Sequencer.new(registry)
seq:define("work.start", function(state) return { step, ... } end)
step = { command = "tool.fold", args = { on = true, all = true },
         skipIf = function(state) return bool end,           -- optional
         waitFor = function(state) return bool end,          -- optional, polled each update
         timeoutMs = 20000, label = "seq.step.unfold" }
seq:start(id, state) -> ok, reason        -- `busy` when one is already running
seq:update(state)                          -- call every frame with a fresh state
seq:cancel()
seq:status() -> { id, index, count, label } | nil
seq:onFinish(fn)            -- fn({ id, ok, reason, failedLabel, index, count, cancelled })
```

A step runs its command through the registry with `source = "sequence"`; a failed dispatch or a
`waitFor` that does not turn true within `timeoutMs` ends the sequence with that step's
`label` in the result (CMD-5). A successful `vehicle.stop` from anything but the sequence
itself cancels a running sequence (Stop always wins).

`work.start`: unfold all → lower all → power on all → set work speed (the lowest `workKph` of
the tools) → steering assist on (skipped when unavailable). `work.stop` is the reverse:
assist off → speed 0 → power off → raise → fold.

## 8. Control

`Taca.ModeMachine` (core) holds which mode the mouse is in. Contexts and modes:

- vehicle: `drive` (mouse X steers, wheel sets speed), `look` (mouse moves camera, steering
  holds), `tool` (mouse X/Y drive tool axes).
- foot: `walk` (mouse turns, wheel sets pace) — on foot the mouse always turns the player, so
  the only latch is the pace.
- overlays (`wheel`, `board`, `picker`, `resume`, `settings`) sit on top; the mode underneath
  is untouched and is back in force when the overlay closes.

```lua
local mm = Taca.ModeMachine.new({ lookReturnMs = 4000 })   -- 0 disables auto-return
mm:setContext("vehicle"|"foot")      -- entering a vehicle selects drive; leaving selects walk
mm:mode() -> string                  mm:overlay() -> string|nil
mm:toggleLook()  mm:toggleTool()     mm:openOverlay(name) mm:closeOverlay()
mm:update(dtMs, mouseMoved)          -- runs the auto-return timer in look mode
mm:steersWithMouse(assistActive) -> bool   -- drive mode, no overlay, assist not steering
mm:serialize() -> table              mm:restore(table)
mm:onChange(fn)                      -- fn(mode, overlay, context)
```

`Taca.SteeringModel`, `Taca.SpeedSetpoint`, `Taca.WalkPace` and `Taca.ToolAxes` (core) hold
the maths; `src/control/DriveLoop.lua` and `FootLoop.lua` call them each frame and push the
result to `ports`.

```lua
-- position-based steering: the axis holds when the mouse stops (CTL-1, CTL-11)
local s = Taca.SteeringModel.new()
s:update(dx, dtMs, speedKph, cfg) -> axis   -- cfg: sensitivity, deadZone, speedReduce, autoCentre
s:axis() -> number   s:reset()

-- speed setpoint through reverse, stop, forward (CTL-2, CTL-5)
local sp = Taca.SpeedSetpoint.new({ stepKph = 5, maxKph = 50, reverseMaxKph = 15 })
sp:step(+1|-1)  sp:stop()  sp:set(kph, direction)  sp:setLimits(maxKph, reverseMaxKph)
sp:target(lookFactor) -> kph, direction    -- lookFactor 0..1 scales kph (1 = none)
sp:index() -> int                          -- 0 = stopped, negative = reverse

-- pace on foot: -1 back, 0 stop, 1 walk, 2 run (CTL-7)
local p = Taca.WalkPace.new()
p:step(+1|-1)  p:stop()  p:output() -> forward, run
```

## 9. UI

Drawing goes through `ports.render`, a thin immediate-mode surface in **reference pixels**
(1920 wide, height from the aspect ratio, origin top-left, y down). The engine adapter only
converts to the game's normalised bottom-left coordinates; the views apply Taca's own
`ui.scalePct` setting themselves, and the game's UI scale is not applied on top of it. UI code
never sees normalised units.

```
render.rect(x, y, w, h, colour)                 -- colour = { r, g, b, a } 0..1
render.frame(x, y, w, h, thickness, colour)
render.icon(iconId, x, y, size, colour)
render.text(x, y, sizePx, text, colour, align, bold)   -- align "left"|"center"|"right"
render.textWidth(sizePx, text, bold) -> px
render.screen() -> widthPx, heightPx            -- always 1920 wide; height from aspect
```

Core modules compute what to draw and where; `src/ui/*.lua` walks those results and calls
`render`. Hit-testing uses the same rectangles, so what is drawn is what is clickable.

- `Taca.Layout` — rectangles, grids, UI scale, `contains(rect, x, y)`.
- `Taca.Theme` — colours, sizes, minimum target sizes; a spec checks every text/background
  pair for WCAG contrast.
- `Taca.WheelLayout` — the Action Wheel: at most 8 slices per ring; selection by pointer
  **direction** from the centre (ACT-2). A ring is 8 units of 45°; a slice has a weight of 1
  or 2 units, so Stop can be the largest slice (CTL-3). Slices are laid out clockwise from
  north. `WheelLayout.sliceAt(dx, dy, slices, deadRadius) -> index|nil`.
- `Taca.WheelConfig` — which command sits in which slot for each context and ring. Fixed
  (ACT-3, D11). A spec asserts no command moves between openings.
- `Taca.ActionsConfig` — the fixed order of the "All actions" screen: every command with no
  slice and no mouse button of its own (G3). `spec/commands/reach_spec.lua` fails when a
  command is on neither the wheel, this list, nor a named mouse route.
- `Taca.BoardModel` — three columns of at most 5 cards plus "More" (BRD-5).
  `BoardModel.build(input)` takes `input.pageSize` (1 to 5): the Farm Board passes the number
  of cards that fit one column at the current scale.
- `Taca.Toasts` — queue, de-duplication, timing (BRD-8).

Every drawable element is described as `{ icon, stringId, args }` so the label and the `speak`
text come from the same place (D12).

### Services

`Taca.App` builds one `services` table and hands it to commands, control loops and views:

```
services.ports      the adapter interface (section 5)
services.registry   CommandRegistry          services.sequencer  Sequencer
services.modes      ModeMachine              services.overlays   Overlays (below)
services.speed      SpeedSetpoint            services.pace       WalkPace
services.toolAxes   ToolAxes                 services.steering   SteeringModel
services.settings   :get(key) -> value, :set(key, value), :onChange(fn(key, value))
services.attention  AttentionModel           services.jobs       JobsModel
services.fleet      FleetModel               services.activity   ActivityLog
services.scanner    FieldScanner             services.toasts     Toasts
services.flags      plain table of latches, e.g. flags.lookBehind
services.vehicles() -> the fleet list as last read (every 2 s, and when a screen opens)
services.advice()   -> FieldAdvice for every scanned field, most urgent first
services.boardCounts() -> { attention, working, next }: cards per Farm Board column
services.hint()     -> the hint bar's line { stringId, args, icon } or nil
services.bridge     Bridge (section 17)      services.speech     Speech (section 17)
services.voice      Voice (section 17)
services.showLine(line)  -- shows { stringId, args, icon } on the hint bar, which also speaks it
services.state()    -> a fresh state snapshot (section 4)
services.dispatch(id, args, source) -> result    -- builds the state and calls the registry
```

### Overlays and views

`Taca.Overlays` (`src/ui/Overlays.lua`) owns which overlay is open: `open(name, params, state)`,
`close()`, `toggle(name, params, state)`, `current()`, `update(dtMs, state)`, `draw(state)`,
`pointer(x, y)`, `click(x, y, state)`, `describeAt(x, y)`. While an overlay is open every
click belongs to it and none reaches the game (ACT-6). An overlay whose view has
`usesCursor = true` shows the real cursor and pauses the game when the `board.pause` setting is
on (BRD-7); the Action Wheel does neither, and tracks its pointer from mouse movement so the
vehicle keeps its steering angle and speed. When one of the game's own menus opens, the app
calls `yieldToMenu()`: the overlay closes and the cursor is left showing for the menu.

The views: `ActionWheel`, `FarmBoard`, `VehiclePicker` (with `TagEditor`), `ResumeCard`,
`SettingsView`, `ActionsView` and `VoiceChoice` (overlay `choice`: the two large buttons shown
after an unsure voice match, section 17). `ActionsView` is a paged grid of `Taca.ActionsConfig`'s
commands; one that cannot run now is dimmed in place and the bottom line gives its reason
while the pointer is on it.

Each view is a module with `View.new(services)` returning a table with the optional methods
listed at the top of `Overlays.lua`. Views draw only through `Taca.Draw` (`src/ui/Draw.lua`),
which wraps `ports.render` and applies the accessibility rules (mark icons for disabled and
urgent, shortening text to fit, minimum target size). The same rectangles are used for
drawing and for hit-testing.

`Taca.ViewKit` (`src/ui/ViewKit.lua`) holds what the full-screen views share: hit targets and
hover (`add`, `targetAt`, `pointer`, `click`, `describeAt`), the title and Close header, the
"More" page button, and the layout of the HUD's bottom bar (`bottomBar`, `hintRoom`). The
header records where Close is (`view.closeRect`).

Scale rule (CFG-3, BRD-5): at `ui.scalePct` = S every control and text is drawn S times its
100% size, capped with `Draw:fitScale` at the largest scale where one item per page still
fits the screen (`ViewKit.frame`). A view then shows as many items per page as fit
(`ViewKit.fitCount`) and the rest is reached with "More"; nothing is drawn off screen and
nothing shrinks below the scale the player chose.

Always-on HUD pieces (`ModeIndicator`, `ToastView`, `HintBar`) are not overlays: they have
`draw(state)` only and are drawn every frame when no full-screen overlay hides them. Notices
are drawn after the overlay: under a full-screen view only urgent ones show, to the left of
its Close button. `ListenBadge` is drawn last of all, over every screen, for as long as a
voice recording is open.

## 10. Farm Board models

```lua
-- Taca.AttentionModel: what needs the player (BRD-2)
local am = Taca.AttentionModel.new({ thresholds })
am:workerStopped({ jobId, vehicleId, vehicleName, reasonClass }, nowMs)
am:workerStarted({ jobId, vehicleId }, nowMs)   -- clears that vehicle's worker item
am:observeVehicles({ vehicleCard, ... }, nowMs)  -- tank and damage thresholds
am:observeAnimals({ animalCard, ... }, nowMs)
am:items() -> { item, ... }                      -- most urgent first, stable order
am:dismiss(key)   am:onNew(fn)                   -- fn(item): raises a toast
item = { key, kind, urgency, icon, stringId, args, action = { command, args }, sinceMs }
```

`reasonClass` is a neutral name produced by the AI adapter from the game's typed message:
`out_of_fill`, `out_of_fuel`, `tank_full`, `blocked`, `out_of_money`, `field_not_ready`,
`vehicle_broken`, `finished`, `stopped_by_user`, `unknown`. `finished` and `stopped_by_user`
are notices, not attention items (M3 acceptance).

```lua
-- Taca.FieldAdvice: one suggested next step for a field (BRD-4)
FieldAdvice.suggest(fieldSnapshot, rules) -> { action, urgency, stringId, args } | nil
fieldSnapshot = { id, name, areaHa, crop = nil|"Wheat",
                  stage = "empty"|"sown"|"growing"|"ready"|"withered"|"harvested",
                  ground = "stubble"|"cultivated"|"ploughed"|"sown"|"grass"|"other",
                  mown = bool,   -- grass: cut with a mower, grows back
                  needsLime = bool, needsPlough = bool, hasWeeds = bool, canFertilise = bool }
-- stage may also be "unknown" (no growth test matched): the advice is then "wait"
-- action: "harvest" | "mow" | "plough" | "cultivate" | "lime" | "sow" | "fertilise" | "weed" | "wait"
```

`Taca.FieldClassifier` (core) turns the raw numbers the game reports (growth state, fruit
descriptor ranges, lime/plough/spray levels) into that neutral snapshot, so the
interpretation is unit-tested and the field adapter only reads values.

`Taca.FieldScanner` spreads `ports.fields.scan` over frames under a time budget (BRD-9, D13).
`Taca.JobsModel` mirrors active AI jobs. `Taca.BoardModel` turns all three into columns.

## 11. Fleet (M4)

`Taca.FleetModel` keeps tags (icon, badge shape + colour, nickname from pick-lists),
favourites and crews keyed by vehicle unique id; orders the picker and the switch cycle;
serialises to a plain table for the savegame file. `Taca.ActivityLog` is a ring buffer of
activities; `Taca.ResumeModel` builds the resume card from both.

## 12. Settings

`Taca.SettingsSchema.DEFS` is the one list of settings: `{ key, kind = "bool"|"choice",
default, choices, stringId, choiceStringIds, group }`. Every setting is a discrete choice, so
the settings overlay needs no typing and no sliders. `SettingsSchema.defaults()`,
`SettingsSchema.coerce(table) -> table` (unknown keys dropped, bad values replaced by the
default), `SettingsSchema.get(key)`. The settings page, the storage adapter and "Restore
defaults" all read this list.

## 13. Diagnostics

`Taca.SelfTest` builds the load-time block (DIA-1). `src/diag/ConsoleCommands.lua` exposes
`tacaRun <id> [k=v ...]`, `tacaList`, `tacaDump`, `tacaOverlay`, `tacaCheck` (the in-game
scripted checks that stand in for a person where a log line can prove the result).
`Taca.StateDump` serialises the state snapshot, jobs and attention items. The `tacaOverlay`
line ends with how the bridge is connected: `off`, `files` or `pipe`.

## 14. App and lifecycle

`Taca.App` (`src/app/App.lua`) wires everything and is pure given `ports`, so the whole mod
runs under the fake ports in specs. The engine side calls only these:

```lua
local app = Taca.App.new(ports, { version = "0.1.0" })
app:start()                 -- idempotent: settings, save data, commands, views, AI events, self-test block
app:stop()                  -- cancels a running sequence, closes the overlay, unsubscribes, closes the bridge, hands the camera back; safe to call twice. Settings are written when they change, the save data when the game saves.
app:update(dtMs)            -- once per frame while the game runs
app:draw()                  -- once per frame, also while the game is paused
app:pointer(xPx, yPx)       -- cursor position in reference pixels (only matters under a cursor overlay)
app:input(name) -> bool     -- one discrete input; true when Taca used it
app.services                -- section 9
```

`name` is one of `Taca.InputRouter.INPUTS`: `primary` (the main click), `look`, `tool`,
`wheel`, `board`, `stop`, `faster`, `slower`, `read`, `again`, `listen`. `Taca.InputRouter`
(`src/control/InputRouter.lua`, pure) decides what each means in the current context, mode and
overlay and dispatches a command; nothing else maps inputs to commands (D7).

`FS25_Taca/src/main.lua` creates `Taca`, loads the manifest and hands over to `Taca.Mod`
(`src/engine/Mod.lua`), the only mod event listener. Start-up runs from `loadMap` or, if that
was skipped, the first `update` (R§3.4), and is idempotent. Every hook goes through the
engine's `Taca.HookLedger`, which restores them all in `deleteMap`.

## 15. Testing

| Layer | What | Runs where |
|---|---|---|
| Core specs | every `src/core` module | `busted`, Lua 5.1 |
| Purity spec | loads each core file in an environment where any unknown global is an error | `busted` |
| Command specs | every command against `spec/support/fake_ports.lua` | `busted` |
| App specs | the PRD scenarios end to end through `Taca.App` with fake ports | `busted` |
| Engine specs | the real adapters against `spec/support/fake_engine.lua`, a stand-in built from `docs/engine/*.md` | `busted` |
| Syntax gate | every mod file compiles under Luau; StyLua check | `tools/check.ps1` |
| In-game | self-test block, `tacaCheck`, the PRD §8 checklists | the game, by a person |

The fake engine proves our code does what the ledger says the game expects. It cannot prove
the ledger is right; only the in-game checks can.

## 16. Engine layer (`src/engine/`)

The only code that touches game globals. Rules for every file here:

- **No engine global at load time.** A file may only read game globals inside functions, so
  the group loads in a spec before the fake engine is installed and in the game before the
  mission exists.
- **Every engine call cites its ledger entry** in a comment naming the file and the entry's
  heading: `-- control.md: Drivable:setSteeringInput`.
  A call with no entry in `docs/engine/*.md` is not written; the ledger is extended first, with
  evidence from `.scratch/reference/`, and its status (VERIFIED / PARTIAL) decides the guard.
- **PARTIAL calls are guarded.** Go through `engine:call(obj, "method", ...)`, which returns
  `false, "not_supported"` when the method is missing and `false, "engine_error"` (one log line
  per method) when it throws. A port function never throws into the game loop.
- **Ports return neutral data only**: plain tables, strings and numbers, never an engine
  object. Vehicle ids are `engine:vehicleId(vehicle)`.
- **Hooks only through `engine.hooks`** (a `Taca.HookLedger`) and message subscriptions only
  through `engine:subscribe`, so `Taca.Mod` can undo all of them on unload (D10).
- Licence: technique may be learned from any reference mod, code only from MIT ones with an
  attribution comment (RESEARCH §9).

```lua
-- Taca.Engine (src/engine/Engine.lua): shared helpers, one instance per mission
engine.hooks                         -- HookLedger
engine.sink                          -- { input = fn(name) -> used, pointer = fn(xPx, yPx) }: set by Taca.Mod to the app
engine.registered                    -- { actions = {names}, specializations = {names} } for the self-test block
engine:screen() -> 1920, heightPx    engine:toScreen(xPx, yPx) -> xNorm, yNorm
engine:toReference(xNorm, yNorm) -> xPx, yPx
engine:call(obj, method, ...)        -- -> ok, result | false, reason   (guarded method call)
engine:value(obj, method, ...)       -- -> the first result, or nil if missing or it threw (reads)
engine:has(obj, method) -> bool
engine:mission() -> g_currentMission | nil
engine:farmId() -> number | nil
engine:controlledVehicle() -> vehicle | nil
engine:vehicleId(vehicle) -> string | nil     engine:vehicleById(id) -> vehicle | nil
engine:vehicleName(vehicle) -> string
engine:raiseAction(actionName, release) -> ok, reason   -- run a game input action's own callback
engine:subscribe(messageType, fn)    engine:unsubscribeAll()
```

Each adapter is a module `Taca.<Name>Adapter` with `new(engine) -> groups, lifecycle`:
`groups` maps port group names to their tables (`{ vehicle = { snapshot = ..., ... } }`) and
`lifecycle` is nil or `{ start = fn(), update = fn(dtMs), stop = fn() }`.
`Taca.EnginePorts.build(engine) -> ports, lifecycles` merges them function by function, so
two adapters can share a group, and stops start-up with a named error when a function of
`EnginePorts.CONTRACT` (section 5 as a table) is missing, filled twice, or not listed. A spec
holds `spec/support/fake_ports.lua` to the same table, so specs and the game see one surface.

| File | Port groups | Ledger |
|---|---|---|
| `GameAdapter.lua` | `clock`, `game` | shell-ui.md C, state.md E |
| `InputAdapter.lua` | `input` (and registers the `TACA_*` actions, routes mouse events) | shell-ui.md C, control.md D |
| `RenderAdapter.lua` | `render` | shell-ui.md B |
| `SoundAdapter.lua` | `sound` | shell-ui.md E |
| `StorageAdapter.lua` | `storage` | state.md E |
| `BridgeAdapter.lua` | `bridge` (its lifecycle closes the pipe on unload) | shell-ui.md F, state.md E |
| `VehicleAdapter.lua` | `vehicle` (all but the tool axes) | control.md A, E, H |
| `CameraAdapter.lua` | `camera` | control.md E |
| `AssistAdapter.lua` | `assist` | control.md C, state.md A |
| `PlayerAdapter.lua` | `player` | control.md F |
| `ToolAdapter.lua` | `tool`, and `vehicle.setToolAxes` / `vehicle.toolAxisPairs` (plus `describe(vehicle)` for the vehicle snapshot) | control.md B, G |
| `FleetAdapter.lua` | `fleet` | state.md C |
| `AiAdapter.lua` | `ai` | state.md A |
| `FieldsAdapter.lua` | `fields` | state.md B |
| `AnimalsAdapter.lua` | `animals` | state.md D |
| `EnginePorts.lua` | merges the above | |
| `Mod.lua` | the mod event listener: start, update, draw, mouse, save, unload | shell-ui.md A |

`Taca.ToolAdapter.describe(engine, vehicle) -> { tools = {...}, attachTarget = nil|{name}, hasToolAxes = bool }`
supplies the tool part of `state.vehicle`, so `VehicleAdapter.snapshot` does not read
implement internals itself.

Engine specs run the real adapters against `spec/support/fake_engine.lua`, which installs
stand-ins for the game globals the ledger names (`FakeEngine.install()` in `before_each`,
`FakeEngine.uninstall()` in `after_each`). Each area keeps its own stand-ins in
`spec/support/engine/<area>.lua`, built with `FakeEngine.define(name, value)` so they are
removed again; a global that two areas fill (a class table, the settings object) uses
`FakeEngine.extend(name, value)`, so the areas can be installed together. A stand-in
implements exactly what the ledger entry says, with the ledger's argument order, so a spec
fails when adapter and ledger disagree. `spec/engine/integration_spec.lua` installs every area
and runs the real listener, adapters and app together.

## 17. Bridge and speech (`src/bridge/`)

The wire format is `docs/PROTOCOL.md`; this section says who does what inside the mod.

`Taca.Bridge` (`Bridge.lua`) is the mod's end of the bridge. `App:tick` calls
`bridge:update(state)`, also while the game is paused. Each step inside it (session check,
pipe, command poll, command list, state frame) runs in its own `Taca.Safe.call`, so a file or
a pipe that misbehaves costs that step and one log line and cannot stop a frame (BRG-5). With no companion it reads the session
file every 2 s and does nothing else. A companion is present while its session id or beat
changed within the last 6 s; the first sighting only sets the baseline, so a file left behind
by a companion that crashed is not taken for one that is running. While one is present the
bridge opens the pipe (and tries again every 5 s), sends `hello` and the `commands` list,
writes a `state` frame four times a second to the pipe and to `state.json`, and polls the
command file ten times a second. A command runs through `services.dispatch` with source
`bridge` or `voice`, exactly like a click, and is answered with an `ack` when it carried a
request id (BRG-1, BRG-2).

```
bridge:isPresent() -> bool        bridge:status() -> "off" | "files" | "pipe"
bridge:emit(event) -> bool        -- numbered, kept in the last 16, sent once; false with no companion
bridge:update(state)              bridge:stop()
Taca.Bridge.parseCommand(raw) -> { id, req, name, source, args, valid }
```

`Taca.Speech` (`Speech.lua`) decides what is said and sends each line as a `say` event; the
companion only speaks it. `speech:enabled()` is true while the `speech.enabled` setting is on
and a companion is present; otherwise nothing is sent and the speech commands answer
`disabled`. What is said (SPK-1..3):

| When | Kind | Words |
|---|---|---|
| a notice appears (`Toasts:onShow`) | `toast` | the notice's string |
| a command the player ran succeeds | `result` | the command's string; nothing for repeatable commands, speech commands, screens opening and steps a sequence runs itself |
| the hint bar shows an outcome (`HintBar:onShow`): a refusal, a finished or failed sequence | `result` | the line shown |
| a work sequence reaches a new step | `step` | the hint bar's step line |
| the Farm Board opens | `board` | `speech.board` with `services.boardCounts()` |
| "Read this" | `read` | the element under the pointer (`Overlays:describeAt`), else the hint line, else the mouse mode |
| "Say again" | `again` | the last line, as a new event |

Speech reads the `speak` variant of a string and sends the `label` with it. The two inputs
`read` and `again` (`TACA_READ`, `TACA_AGAIN`) work in every state and under every Taca
screen, not in the game's own menus (spike S10).

`Taca.Voice` (`Voice.lua`) is the mod's part of a voice command (SPK-4, SPK-5; PROTOCOL.md
§6). The microphone, the speech hub and the matching are the companion's; the mod only says
when to listen and decides what an answer may do. `voice:enabled()` is true while the
`voice.enabled` setting is on and a companion is present.

```
voice:toggle(nowMs)        -- "Listen": one press starts a recording, a second cancels it
voice:isListening() -> bool
voice:heard(args, state)   -- the companion's answer, run as the command `voice.heard`
voice:choose(id)           -- a click in the picker
voice:update(nowMs)        voice:stop()
```

| The answer says | The mod does |
|---|---|
| `run` with one command | dispatches it with source `voice`; the registry checks it like a click, and a refusal is shown and spoken as for a click. When it ran, the mod sends `confirmed` |
| `choose` with one or two commands | runs nothing; opens `VoiceChoice` with those that can run now, or says it did not catch that when none can |
| `none` | says it did not catch that |
| `error`, an answer that makes no sense, no answer within 12 s, or the companion goes away | says voice is not working |
| anything while not listening | refused with `timeout`; nothing runs and nothing is said |

Listening also ends, without a word, when "Voice commands" is switched off meanwhile. A
command without phrases is never run or offered, whatever the answer names.

A voice answer can therefore never run a command that is not in the registry, that cannot
run in the current state, or that the companion was unsure of. `voice:choose` sends
`confirmed` for the command that was clicked; that event is what labels a saved clip (SPK-6).

`Taca.Phrases` (`src/core/Phrases.lua`, the list in `strings/EnPhrases.lua`) holds what can
be said for each command; `Phrases.of(id)` gives a command's phrases. They are English
whatever the screen language (`Phrases.LANGUAGE`), because the hub's recogniser has no
Irish. The first phrase is the lower-case English label of the command's button. Commands
that need an argument have no phrases. The bridge sends the phrases, and the language they
are in, inside the `commands` frame.
