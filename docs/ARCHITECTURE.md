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
   `-- verified: docs/engine/<file>.md "<entry heading>"`. A call with no ledger entry is not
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
`disabled`.

### Strings (`Taca.Strings`)
All user-facing text. `Strings.TABLES[lang][id] = { label = "...", speak = "..." }`.
`Strings.setLanguage(lang)`, `Strings.label(id, args)`, `Strings.speak(id, args)`,
`Strings.has(id)`. Placeholders are `{name}` and are filled from `args`. A missing id returns
the id itself and is reported once through `Taca.Log.warn`. English lives in
`src/core/strings/En.lua` (`Taca.StringsEn`), Irish in `Ga.lua` (M6). Rules checked by specs:
every id has a non-empty `label` and `speak`; command labels are at most 3 words; card texts at
most 6 words once placeholders are filled with typical values.

### Logging (`Taca.Log`)
`Log.setSink(fn)`, `Log.setLevel("error"|"warn"|"info"|"debug")`, `Log.error/warn/info/debug(fmt, ...)`.
Every line is `[Taca] LEVEL message`. Default level `warn` (quiet). The engine layer installs
the sink (`print`). Core never prints.

### Time
Milliseconds since mission start as a number, passed in as `nowMs` or `dtMs`.

## 4. The state snapshot

Built by `Taca.StateBuilder.build(ports, nowMs)` (in `src/commands/`, pure given ports) and
handed to `canRun`/`run`. Plain tables only. Absent facts are `nil`, never guessed.

```lua
state = {
  nowMs = 0,
  context = "vehicle" | "foot",
  paused = false,
  mode = "drive" | "look" | "tool" | "walk",              -- from ModeMachine
  overlay = nil | "wheel" | "board" | "picker" | "resume",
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

`kind` is one of `seeder`, `plough`, `cultivator`, `sprayer`, `spreader`, `mower`, `header`,
`trailer`, `loader`, `baler`, `other`.

## 5. Ports (the adapter interface)

`ports` is a table of tables. Every function returns `ok, reason` unless stated. Commands and
control code are written against this list; `src/engine/` implements it; specs use
`spec/support/fake_ports.lua`.

```
ports.clock.nowMs() -> number

ports.game.isPaused() -> bool            ports.game.setPaused(bool)
ports.game.timeScale() -> number         ports.game.stepTimeScale(+1|-1)
ports.game.save()                        ports.game.day() -> int, minuteOfDay
ports.game.loadedMods() -> { "FS25_x", ... }
ports.game.context() -> "vehicle"|"foot"|"menu"

ports.vehicle.snapshot() -> table|nil    -- the `state.vehicle` table above
ports.vehicle.setMotor(bool)
ports.vehicle.setSteer(axis)             -- -1..1, called every frame in drive mode
ports.vehicle.setTargetSpeed(kph, direction)   -- 0 kph = hold stopped
ports.vehicle.stop()                     -- brake to stop, cruise off
ports.vehicle.setCruise(bool)            ports.vehicle.setLights(bool)
ports.vehicle.setBeacon(bool)            ports.vehicle.changeDirection()
ports.vehicle.nextCamera()               ports.vehicle.lookBehind(bool)
ports.vehicle.setToolAxes(x, y, pairIndex)  -- tool mode; (0,0) stops all axes
ports.vehicle.toolAxisPairs() -> int

ports.tool.setLowered(toolId|nil, bool)  -- nil = all attached tools
ports.tool.setUnfolded(toolId|nil, bool) ports.tool.setOn(toolId|nil, bool)
ports.tool.attachNearest()               ports.tool.detachSelected()
ports.tool.toggleTip()                   ports.tool.togglePipe()
ports.tool.toggleCover()                 ports.tool.selectNext()

ports.assist.setWorker(bool)             ports.assist.setSteer(bool)
ports.assist.toggleLines()

ports.fleet.list() -> { vehicleCard, ... }   -- see FleetModel
ports.fleet.enter(vehicleId)             ports.fleet.leave()

ports.player.snapshot() -> table|nil     -- the `state.foot` table above
ports.player.setWalk(forward, run)       -- forward -1..1, called every frame while latched
ports.player.enterNearest()

ports.camera.setLookEnabled(bool)        -- true: mouse moves the camera; false: it does not
ports.input.mouseDelta() -> dx, dy       -- since last frame, normalised screen units
ports.input.setCursor(bool)              ports.input.setWheelCaptured(bool)

ports.ai.activeJobs() -> { jobCard, ... }    -- see JobsModel
ports.ai.subscribe({ started = fn(jobCard), stopped = fn(stopInfo) })   ports.ai.unsubscribe()
                                             -- stopInfo = { jobId, vehicleId, vehicleName, reasonClass }
ports.ai.stopJob(jobId)
ports.ai.sendToField(vehicleId, fieldId)     -- BRD-10, only if spike S8 passes

ports.fields.list() -> { { id, name, areaHa, x, z }, ... }   -- owned fields only
ports.fields.scan(fieldId) -> fieldSnapshot|nil              -- see FieldAdvice; expensive
ports.fields.rules() -> { plough = bool, lime = bool, weeds = bool }
ports.fields.showOnMap(fieldId)

ports.animals.list() -> { { id, name, foodPct, waterPct, count }, ... }

ports.storage.loadSettings() -> table    ports.storage.saveSettings(table)
ports.storage.loadSave() -> table|nil    ports.storage.saveSave(table)
ports.storage.writeDiag(name, text)      ports.storage.settingsPath() -> string

ports.sound.play(cueId)
ports.render.*                           -- see section 9
ports.bridge.*                           -- see docs/PROTOCOL.md (M5)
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
never propagates (CMD-3). `source` is `"mouse" | "wheel" | "board" | "console" | "bridge" |
"voice" | "sequence" | "test"`. The rate limit applies per command id and only to accepted
dispatches.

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
| `walk.faster` / `walk.slower` | foot | one pace step (`repeatable`) | — |
| `foot.enter` | foot | enter the nearest vehicle | `nothing_in_range` |
| `smart.click` | any | run the single hinted action (off by default) | `disabled` |
| `work.start` / `work.stop` | vehicle | run the work sequence (section 7) | `no_tool`, `busy` |
| `game.wheel` / `game.board` | any | open the overlay | — |
| `game.pause` | any | toggle pause | — |
| `game.time.faster` / `.slower` | any | time-scale step | — |
| `game.save` | any | save the game | `busy` |
| `worker.stop` | any | `args.jobId` | `no_job` |
| `worker.send` | any | `args.vehicleId`, `args.fieldId` (S8) | `disabled` |
| `field.show` | any | `args.fieldId` on the map | `no_field` |
| `board.dismiss` | any | `args.key`: hide one attention item until it recurs | `not_found` |
| `wheel.more` | any | switch the open wheel to its other ring | — |
| `overlay.close` | any | close whichever overlay is open | — |
| `game.settings` | any | open the Taca settings overlay | — |
| `speech.again` / `speech.read` / `voice.listen` | any | M5–M6, sent over the bridge | `disabled` |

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
(1920×1080, origin top-left, y down). The engine adapter converts to the game's normalised
bottom-left coordinates and applies the UI scale. UI code never sees normalised units.

```
render.rect(x, y, w, h, colour)                 -- colour = { r, g, b, a } 0..1
render.frame(x, y, w, h, thickness, colour)
render.icon(iconId, x, y, size, colour)
render.text(x, y, sizePx, text, colour, align, bold)   -- align "left"|"center"|"right"
render.textWidth(sizePx, text) -> px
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
- `Taca.BoardModel` — three columns of at most 5 cards plus "More" (BRD-5).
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
vehicle keeps its steering angle and speed.

Each view is a module with `View.new(services)` returning a table with the optional methods
listed at the top of `Overlays.lua`. Views draw only through `Taca.Draw` (`src/ui/Draw.lua`),
which wraps `ports.render` and applies the accessibility rules (mark icons for disabled and
urgent, shortening text to fit, minimum target size). Views lay themselves out at the
`ui.scalePct` setting, capped with `Draw:fitScale` so every control stays on screen (CFG-3).
The same rectangles are used for drawing and for hit-testing.

Always-on HUD pieces (`ModeIndicator`, `ToastView`, `HintBar`) are not overlays: they have
`draw(state)` only and are drawn every frame when no full-screen overlay hides them.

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
                  needsLime = bool, needsPlough = bool, hasWeeds = bool, canFertilise = bool }
-- action: "harvest" | "plough" | "cultivate" | "lime" | "sow" | "fertilise" | "weed" | "wait"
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
`Taca.StateDump` serialises the state snapshot, jobs and attention items.

## 14. Lifecycle (`src/main.lua`)

1. Create `Taca`, load the manifest, install the log sink.
2. `Taca.App.new(ports)` wires registry, sequencer, models, control loops and UI. `App` is
   pure given ports, so the whole mod runs under the fake engine in specs.
3. Start-up is idempotent and runs from `loadMap` or, if that was skipped, the first `update`
   (R§3.4). Every hook goes through `Taca.HookLedger`, which restores them all in `deleteMap`.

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
