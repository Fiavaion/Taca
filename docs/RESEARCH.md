# RESEARCH.md — Taca: one-handed control and farm organiser for Farming Simulator 25

Version 0.1 · 2026-11-28 · Companion: `PRD.md` (its binding decisions cite this file by section, as `R§n`).

"Taca" (Irish: support, prop) is the mod's name; the mod id is `FS25_Taca`. It replaced the working name "Giolla" on 2026-11-28.

## How to read this file

Every technical claim carries one of three marks:

- **[SRC]** read directly in source code on 2026-11-28 (a cloned reference repo or bundled game source). File and line are given.
- **[WEB]** reported by a web page, not checked in code.
- **[OPEN]** not verified. Most map to a numbered spike in `PRD.md` §7; the rest are open questions in `PRD.md` §11. Do not build on an [OPEN] claim before it is settled.

Section references: `R§3.7` is subsection 3.7; `R§8.5` is item 5 of the numbered list in §8.

Rule for Claude Code: never invent an engine function. Look it up in this order and stop at the first hit: (1) the game's own Lua on the dev machine, (2) GDN LUADOC, (3) the community LUADOC, (4) a reference mod listed in §10. If none has it, write a spike.

---

## 1. Who this is for and what the problem is

The primary user is one specific player: a teenager who plays Farming Simulator 22 and 25 on a Windows PC with keyboard and mouse. The product owner is his father. Personal and medical background is deliberately left out of this file so it can live in a public repository; only the functional constraints that drive the design are recorded.

Stated constraints:

1. **Two hands at once is the core barrier.** WASD with one hand plus mouse-look with the other is hard; he has to lean and prop himself to do it. Any design where one hand does continuous work while the other also has to hold something fails him.
2. **Fine motor control is limited.** Treat double-clicks, timed presses, drags, small targets and key chords as unavailable.
3. **Reading is slow and typing is slower.** Text-heavy UI and anything needing keyboard entry is a barrier.
4. **Keeping track is tiring.** He wants his farms and AI workers kept organised and easy to reach, with low cognitive load.
5. He prefers FS22 but will use FS25 if it gives more.

Not yet known (asked, unanswered; see `PRD.md` §11):

- Whether the mouse itself is comfortable over a long session, or a trackball or joystick would suit better.
- Which hand is the stronger one.
- Whether the game and his speech-recognition hub share one GPU.

Speech (TTS and STT) is wanted but explicitly second priority: "the speech is not necessarily as important at this stage than the actual mod itself."

---

## 2. Platform decision: FS25 over FS22

Recommendation: build on FS25, treat FS22 as a later backport assessment.

| Factor | FS22 | FS25 |
|---|---|---|
| Script language | Standard Lua | Luau, Lua 5.1-compatible [WEB] |
| Game updates | Changelog ends at 1.14 [WEB] | Patched through 1.25 as of Nov 2026 [WEB] |
| Built-in assists | Need mods | GPS steering assist retrofittable to any tractor; reworked AI workers [WEB] |
| Automation mods | Mature, authors moving on | Courseplay 8.1.0.3 (Feb 2026), AutoDrive 3.0.1.2 (Mar 2026) [WEB]; both repos had commits in Nov 2026 [SRC] |
| External bridge | Telemetry-out mods exist [WEB] | Two-way bridge proven in open source [SRC] (§6) |
| Next PC title | n/a | None announced; FS26 is Switch/mobile only [WEB] |

Supporting detail:

- Courseplay's port notes say the AI job/task architecture carried over largely intact and most other changes were trivial; their pain was missing docs at launch, since resolved. Coroutines were removed in FS25. [WEB]
- `loadstring` was disabled in an FS25 patch. [WEB]
- Script mods are PC/Mac only. GIANTS does not allow scripts in console mods. [WEB] The primary user is on PC.

Cost of this choice: FS25 patches can break script hooks, so expect upkeep. FS22's API is frozen. Keeping engine-touching code in thin adapters (see `PRD.md` D7) is what makes a later FS22 backport realistic. The backport effort itself is [OPEN].

---

## 3. FS25 modding fundamentals (verified)

### 3.1 Mod package

- A mod is a ZIP with `modDesc.xml` at the root. The ZIP name must carry the `FS25_` prefix. [SRC FSTools `README.md`, "Packing details"]
- **An icon is mandatory for ZIP mods.** Without `<iconFilename>` the game lists the mod and refuses to load it ("Missing icon filename"). A folder-form mod loads without it, so this bug is invisible on a dev machine. Format: 512×512 DXT1 DDS named `icon_<ModName>.dds`. [SRC Farmhand `modDesc.xml` comment]
- Folder-form mods do not load in multiplayer. [WEB Farmhand README]
- `descVersion` must sit inside a range defined by the installed game (`g_minModDescVersion` / `g_maxModDescVersion` in the game's `main.lua`); outside it the mod is rejected before any script runs. One decompiled corpus showed 90–111. [SRC skill `VERIFIED-FACTS.md` §1] Mods updated in autumn 2026 use 113–114 [SRC mouseSteering, AdditionalInputs, Tractor Cockpit `modDesc.xml`], and 114 is reported as matching game 1.24 [WEB]. **The right value for the installed 1.25 build is [OPEN] → spike S1.**
- An XSD for `modDesc.xml` is published at `https://validation.gdn.giants-software.com/xml/fs25/modDesc.xsd`. [WEB, seen in a VertexDezign `modDesc.xml`]

### 3.2 `modDesc.xml` elements used by this project

All [SRC mouseSteering `modDesc.xml`]:

```xml
<l10n filenamePrefix="l10n/l10n"/>
<iconFilename>icon_x.dds</iconFilename>
<multiplayer supported="true"/>
<extraSourceFiles><sourceFile filename="src/main.lua"/></extraSourceFiles>
<specializations>
  <specialization name="x" className="X" filename="src/specializations/X.lua"/>
</specializations>
<actions>
  <action name="MY_ACTION" category="VEHICLE" axisType="HALF" displayCategory="MY_GROUP"/>
</actions>
<inputBinding>
  <actionBinding action="MY_ACTION">
    <binding device="KB_MOUSE_DEFAULT" input="KEY_lctrl KEY_period"/>
  </actionBinding>
</inputBinding>
```

- Action categories: `ONFOOT`, `VEHICLE`, `ONFOOT VEHICLE`, `MENU`. [SRC skill `basics/input-bindings.md`]
- Mouse inputs seen in shipped bindings: `MOUSE_BUTTON_RIGHT`, `MOUSE_BUTTON_MIDDLE`, `MOUSE_BUTTON_X1`. In Lua: `Input.MOUSE_BUTTON_LEFT/MIDDLE/RIGHT/WHEEL_UP/WHEEL_DOWN`. [SRC grep across §10 repos] Whether `MOUSE_BUTTON_X2` and higher bind is [OPEN] → S11.

### 3.3 The Lua sandbox

- No sockets. [SRC Farmhand `Transport.lua` header; `PROTOCOL.md`]
- **Writing:** `io.open(path, "w")` works, including on a Windows named-pipe path. [SRC Farmhand `Transport.lua` `openPipe`, `send`; VDTelemetry `ExportChannels.lua:434`]
- **Reading:** only through the engine XML API, e.g. `XMLFile.loadIfExists(tag, path)` then `:getString(key)` and `:delete()`. The sandbox cannot read a pipe or a JSON file. [SRC Farmhand `Transport.lua` `checkSession`; `PROTOCOL.md`]
- Path helpers: `getUserProfileAppPath()`, `createFolder(path)`, `fileExists(path)`, `deleteFile(path)`. [SRC Farmhand `Transport.lua` `init`] `deleteFile` is only permitted under `modSettings/<modName>/`. [SRC VDTelemetry `CLAUDE.md`]
- Keep all mod files under `<profile>/modSettings/FS25_<Mod>/`. The profile path can be moved by a launch option or by Game Pass, so always ask the game for it. [SRC Farmhand `Transport.lua` comment]
- No `os.time()` / `os.date()`; no `goto`; no `table.move()`. Use `g_currentMission.time` and `g_currentMission.environment.currentDay`. [SRC skill `VERIFIED-FACTS.md`]
- Each mod gets its own globals table; `g_i18n` is swapped for a mod-scoped instance; `InitEventClass`, `InitObjectClass` and `addSpecialization` auto-prefix the mod name, so pass short names. [SRC skill `VERIFIED-FACTS.md`, "New in v2"]
- `g_server` is nil on a pure client and `g_client` is nil on a dedicated server; guard both. [SRC same]
- Class pattern: `local X_mt = Class(X, Base)`. [SRC same]

### 3.4 Lifecycle and hooking

- Register a listener object with `addModEventListener(obj)`; it receives `loadMap(name)`, `update(dt)`, `draw()`, `mouseEvent(posX, posY, isDown, isUp, button)`, `keyEvent(unicode, sym, modifier, isDown)`, `deleteMap()`. [SRC Farmhand `Farmhand.lua:325-509`; VehicleExplorer `VehicleSort.lua:138-331`]
- **`loadMap` can be silently skipped** if another mod removes itself from the listener list during its own `loadMap`. Make start-up idempotent and callable from the first `update`. [SRC Farmhand `Farmhand.lua:329-342`]
- Hook helpers: `Utils.appendedFunction`, `Utils.prependedFunction`, `Utils.overwrittenFunction(original, new)` where the new function receives `superFunc`. [SRC mouseSteering `src/main.lua:144-151`]
- Common hook points: `Mission00.load`, `Mission00.loadMission00Finished`, `FSBaseMission.delete`, `FSBaseMission.saveSavegame`, `TypeManager.finalizeTypes` / `TypeManager.validateTypes`. [SRC mouseSteering `main.lua`; TaskList `main.lua:64`; AdditionalInputs `CLAUDE.md`]
- **Hooks accumulate across savegame reloads.** Restore every hook on unload, and `g_messageCenter:unsubscribeAll(self)`. [SRC skill README mandate 7; `pitfalls/what-doesnt-work.md` §20]
- Wrap engine calls in `pcall` where a nil would otherwise throw every frame. Farmhand does this throughout. [SRC]

### 3.5 Adding behaviour to every vehicle

Inject a specialization into all matching vehicle types at type-finalisation time [SRC mouseSteering `src/misc/AdditionalSpecialization.lua`]:

```lua
TypeManager.finalizeTypes = Utils.appendedFunction(TypeManager.finalizeTypes, function(self)
  if self.typeName ~= "vehicle" then return end
  for typeName, typeEntry in pairs(self:getTypes()) do
    if SpecializationUtil.hasSpecialization(Drivable, typeEntry.specializations) then
      self:addSpecialization(typeName, modName .. ".mySpec")
    end
  end
end)
```

A specialization registers through `registerFunctions`, `registerOverwrittenFunctions` and `registerEventListeners` (`onLoad`, `onUpdate`, `onEnterVehicle`, `onLeaveVehicle`, `onRegisterActionEvents`). Per-vehicle state lives in `self.spec_<name>`. [SRC mouseSteering `MouseSteeringVehicle.lua:28-65`]

### 3.6 Input actions

- In a vehicle specialization, inside `onRegisterActionEvents`: `self:clearActionEventsTable(spec.actionEvents)`, then `self:addActionEvent(spec.actionEvents, InputAction.X, self, callback, triggerUp, triggerDown, triggerAlways, startActive, nil)`. Guard with `self:getIsActiveForInput(true, true)` and `self:getIsEntered()`. [SRC mouseSteering `MouseSteeringVehicle.lua`, `onRegisterActionEvents`]
- Help-text control: `g_inputBinding:setActionEventText`, `setActionEventTextPriority(id, GS_PRIO_*)`, `setActionEventTextVisibility(id, bool)`, `setActionEventActive(id, bool)`. [SRC same]
- Global (not vehicle-bound) actions: overwrite `PlayerInputComponent.registerGlobalPlayerActionEvents` and call `g_inputBinding:registerActionEvent(InputAction.X, target, callback, triggerUp, triggerDown, triggerAlways, startActive)`. [SRC TaskList `main.lua:1038-1050`; Courseplay `Courseplay.lua:150`]
- Is a binding currently held: `g_inputBinding:getActionByName(InputAction.X):getActiveBindings()` and test `binding.isPressed`. [SRC mouseSteering `MouseSteeringInputController.lua`]
- Raw mouse polling: `Input.isMouseButtonPressed(Input.MOUSE_BUTTON_WHEEL_UP)`. The function can be wrapped to hide the wheel from other consumers while a mode owns it. [SRC same]
- Context test: `g_inputBinding:getContextName() == Vehicle.INPUT_CONTEXT_NAME`; menu open: `g_gui:getIsGuiVisible()`. [SRC same]

### 3.7 Triggering the game's own actions from code

Two routes, both used by Farmhand [SRC `Commands.lua` header and lines cited]:

1. **Direct calls** on the controlled vehicle or implement:
   - Controlled vehicle: `g_localPlayer:getCurrentVehicle()` (`:943`)
   - Enter a vehicle: `g_localPlayer:requestToEnterVehicle(vehicle)` (`:1465`)
   - Cruise: `v:setCruiseControlMaxSpeed(kph)`, `v:setCruiseControlState(0|1)`, `v:getCruiseControlState()` (`:1490-1566`)
   - Tool on/off: `obj:setIsTurnedOn(bool)`, `obj:getIsTurnedOn()` (`:1609-1611`)
   - Lower/raise: `obj:setLoweredAll(bool)`, `obj:getIsLowered()` (`:1627-1641`); combine headers and some tools need the action route instead
   - AI mode: `v:getAIModeSelection()`, `v:setAIModeSelection(n)` (`:1729-1746`)
   - Pause and time scale: Farmhand implements a pause toggle and time-scale stepping (`:858-941`, `:1331-1394`)
2. **Raise a named input action** by finding its live event in `g_inputBinding.events` and invoking its callback. In FS25 a vehicle's `spec.actionEvents[actionId]` may hold only an event id; the real table with `.callback` and `.targetObject` is in `g_inputBinding.events`. (`:162-207`)
   - `TOGGLE_AI` is a tap/hold action: send press then release, or the hold path opens the menu. (`:213`, `:1709`)
   - `TOGGLE_AI_STEERING`, `TOGGLE_AI_STEERING_LINES` toggle steering assist and its lines. (`:1716-1718`)

Neither route synthesises keystrokes or uses OS-level input injection. [WEB Farmhand README]

### 3.8 Vehicle control surface (base game `Drivable`)

Functions present on drivable vehicles [SRC skill `luadoc-index/docs/script/Specializations/Drivable.md`]:

`setSteeringInput`, `setAccelerationPedalInput`, `setBrakePedalInput`, `setTargetSpeedAndDirection`, `brakeToStop`, `setCruiseControlState`, `setCruiseControlMaxSpeed`, `getCruiseControlSpeed`, `getDrivingDirection`, `setReverserDirection`, `updateVehiclePhysics`, `updateSteeringWheel`, `getIsPlayerVehicleControlAllowed`, plus the handlers `actionEventAccelerate`, `actionEventBrake`, `actionEventSteer`, `actionEventCruiseControlState`, `actionEventCruiseControlValue`.

mouseSteering overrides these to steer from the mouse [SRC `MouseSteeringVehicle.lua:49-52`, `MouseSteeringSpeedControl.lua:37-43`]:

- `setSteeringInput`, `updateVehiclePhysics(superFunc, axisForward, axisSide, doHandbrake, dt)`, `updateSteeringWheel`, `getIsVehicleControlledByPlayer`
- `getAxisForward`, `getAccelerationAxis`, `getDecelerationAxis`, `getAcDecelerationAxis`, `setCruiseControlState`
- It writes `self.spec_drivable.axisSide` and reads `axisForward`, `idleTurningActive`.

**Where the mouse movement comes from:** mouseSteering overwrites `VehicleCamera.actionEventLookLeftRight(object, actionName, inputValue, callbackState, isAnalog, isMouse)`, the handler for `InputAction.AXIS_LOOK_LEFTRIGHT_VEHICLE`, and diverts the value to steering while its mode is on. [SRC mouseSteering `src/misc/VehicleCameraExtension.lua:85,121`; skill `lua-source-index/VehicleCamera.lua:740`] `VehicleCamera` also has `actionEventLookUpDown`, `resetCamera`, `zoomSmoothly`. [SRC skill LUADOC `Vehicles/VehicleCamera.md`]

### 3.9 On-foot control surface

`PlayerInputComponent` holds the on-foot input state [SRC skill LUADOC `Player/PlayerInputComponent.md`]:

- Handlers: `onInputMoveForward`, `onInputMoveSide`, `onInputLookLeftRight`, `onInputLookUpDown`, `onInputRun`, `onInputJump`, `onInputCrouch`, `onInputEnter`, `onInputSwitchCamera`
- Fields written by those handlers: `moveForward`, `moveRight`, `walkAxis`, `runAxis`, `cameraRotationX`, `cameraRotationY`; `resetState` zeroes them each cycle.
- Engine actions: `InputAction.AXIS_MOVE_FORWARD_PLAYER`, `AXIS_MOVE_SIDE_PLAYER`. [SRC skill `lua-source-index/base/GuiTopDownCamera.lua:470-475`]

Whether a mod can hold `moveForward`/`walkAxis` at a set value from a latch, and where in the frame to write it so `resetState` does not wipe it, is [OPEN] → S3. A closed-source mod (Mouse Driving, §5) does walk the player from mouse input, so some route exists. [WEB]

### 3.10 AI workers

- `g_currentMission.aiSystem:getActiveJobs()` returns the active job list; `getNumActiveJobs()`, `getJobById(id)`, `stopJob(job, aiMessage)`, `stopJobById(id, aiMessage)`, `startJob(job, farmId)` (server only: it asserts `isServer`). [SRC skill `lua-source-index/ai/AISystem.lua:435-530`]
- Events: `MessageType.AI_JOB_STARTED (job, startFarmId)` and `MessageType.AI_JOB_STOPPED (job, aiMessage)` are published by `startJobInternal` / `stopJobInternal`. Also `AI_JOB_REMOVED`, `AI_TASK_SKIPPED`, `AI_VEHICLE_STATE_CHANGE`. [SRC same; skill `MESSAGE-TYPES.md`]
- **Stop reasons are typed.** `aiMessage` is an instance of classes such as `AIMessageErrorOutOfFill`, `AIMessageErrorOutOfFuel`, `AIMessageErrorGraintankIsFull`, `AIMessageErrorBlockedByObject`, `AIMessageErrorOutOfMoney`, `AIMessageErrorFieldNotReady`, `AIMessageErrorVehicleBroken`, `AIMessageSuccessFinishedJob`, `AIMessageSuccessStoppedByUser`. [SRC skill `lua-source-index/ai/errors/`] This is what makes a plain-language "why did my worker stop" feed possible without polling.
- Is a vehicle AI-driven: `vehicle:getIsAIActive()`. [SRC VDTelemetry `FleetExporter.lua:229`]
- Job types in the base game: `AIJobFieldWork`, `AIJobGoTo`, `AIJobDeliver`, `AIJobLoadAndDeliver`, `AIJobConveyor`. [SRC skill `lua-source-index/ai/jobs/`]
- Starting a field job from code, as AutoDrive does when handing a vehicle back at the field [SRC AutoDrive `scripts/Specialization.lua:1518-1527`]:

```lua
local job = g_currentMission.aiJobTypeManager:createJob(AIJobType.FIELDWORK)
job:applyCurrentState(vehicle, g_currentMission, vehicle:getOwnerFarmId(), isDirectStart)
job:setValues()
g_currentMission.aiSystem:startJob(job, vehicle:getOwnerFarmId())
```

That starts work where the vehicle already stands. Sending a parked vehicle to a distant field and then starting work is [OPEN] → S8. An existing mod claims it in beta (Radial Vehicle Switcher, §5). [WEB]

### 3.11 Fields

- `g_fieldManager:getFields()` lists fields. [SRC Farmhand `Collectors.lua:653`]
- Per-field crop state: build `FieldState.new()`, call its update at the field centre, then read `fruitTypeIndex`, `growthState`, `sprayLevel`, `weedState`, `plowLevel`, `limeLevel`. This mirrors the base game's own `PlayerHUDUpdater:fieldAddField`. Mission rules gate advice: `missionInfo.plowingRequiredEnabled`, `missionInfo.limeRequired`. [SRC VDTelemetry `src/collect/FieldInfoExporter.lua:158-220`]
- `FieldState:update` reads engine density maps, so contain each field in `pcall` and budget the cost. [SRC same, `:252` comment] Cost per field on the target PC is [OPEN] → S7.
- Farm scoping: `g_currentMission:getFarmId()`, `g_farmManager:getFarmById(id)`, `vehicle:getOwnerFarmId()`. [SRC Farmhand `Farmhand.lua:311`, `Collectors.lua:1045`]

### 3.12 Vehicles list

`g_currentMission.vehicleSystem.vehicles` is the vehicle array. [SRC Farmhand `Collectors.lua:346`] Messages: `VEHICLE_ADDED`, `VEHICLE_REMOVED`, `VEHICLE_PLAYER_ENTERED`, `VEHICLE_PLAYER_LEFT`. [SRC skill `MESSAGE-TYPES.md`]

### 3.13 Drawing UI

Two layers exist:

- **Immediate-mode overlay** from a listener's `draw`: `createImageOverlay(file)`, `renderOverlay(id, x, y, w, h)`, `setOverlayColor`, `renderText(x, y, size, text)`, `setTextColor`, `setTextBold`, `setTextAlignment`, `getTextWidth`, `setTextWrapWidth`. Coordinates are normalised 0–1 with **y = 0 at the bottom**. [SRC VehicleExplorer `VehicleSort.lua:552-1605`; skill engine LUADOC "Overlays", "Text Rendering"; pitfalls §7]
- **GUI framework** (XML layouts + Lua controllers): `g_gui:loadProfiles(xml)`, `g_gui:loadGui(xml, name, controller, isFrame)`. A page can be inserted into the in-game (Esc) menu through `g_inGameMenu.pagingElement` and `g_inGameMenu:registerPage(...)`. [SRC TaskList `main.lua:39-48`, `:159-196`] A page can also extend the General Settings screen. [SRC mouseSteering `src/gui/InGameMenuSettingsFrameExtension.lua`]
- GUI geometry is against a 1920×1080 reference; units are `Npx`, `Ndp`, or normalised numbers. [SRC skill `VERIFIED-FACTS.md` §3]
- Mouse on an overlay: `g_inputBinding:setShowMouseCursor(true|false)`; handle `mouseEvent(posX, posY, isDown, isUp, button)` in the listener. [SRC AutoDrive `scripts/Hud.lua:397-400`; VehicleExplorer `VehicleSort.lua:266`]
- Known traps: custom GUI profiles fail silently; a HUD `mouseEvent` that does not mark the event used lets the click fall through to the game; dialog callback names can collide with lifecycle names; `g_gui:showYesNoDialog` does not exist, use `YesNoDialog.show(callback, target, text, title, yesText, noText, ...)`; for a discrete setting use `MultiTextOptionElement`, as the base settings screens do. [SRC skill pitfalls §5, §13, §18, §19; `VERIFIED-FACTS.md`]

### 3.14 Saving data

- Per savegame: hook `FSBaseMission.saveSavegame` and write XML under `g_currentMission.missionInfo.savegameDirectory`. [SRC TaskList `main.lua:64-127`]
- Per user: XML under `modSettings/`. [SRC AdditionalInputs `CLAUDE.md`; VDTelemetry `CLAUDE.md`]

### 3.15 Sound

Engine functions `createSample`, `loadSample`, `playSample`, `isSamplePlaying`, `getSampleDuration`, and the streamed variants `createStreamedSample` / `loadStreamedSample` exist. [SRC skill engine LUADOC "Sound"] Mods ship and play their own audio files. [WEB Sound Player mod; Vocal and Visual GPS mod] Whether a sample can be loaded from a WAV written into `modSettings/` at runtime is [OPEN] → S9; it only matters if in-game playback of generated speech is ever wanted.

---

## 4. Development loop and tooling

- **Log:** `%USERPROFILE%\Documents\My Games\FarmingSimulator2025\log.txt`, overwritten on each launch. Lines start `Error:`, `Warning:`, or `LUA call stack:`. [SRC paint-a-farm `fs25-modding-debug/SKILL.md`]
- **Console:** set `<controls>true</controls>` in `game.xml` in the same folder; add `-cheats` as a launch option for the extra commands. [WEB] A mod registers its own console command with `addConsoleCommand(name, description, methodName, target)`. [SRC AutoDrive `scripts/AutoDrive.lua:178`]
- **Start arguments:** `-skipStartVideos` [WEB]; `skipModUpdateDialog` was added for mod creators [WEB FS25 changelog]. An argument to auto-load a savegame is [OPEN] → S12.
- **Restart from the console:** the Developer PowerTools mod adds restart commands, and warns they do not save first. [WEB] A `csReloadMods`-style script reload is claimed by one community guide but unconfirmed. [OPEN] → S12
- **Test helper mod:** Easy Development Controls (ModHub, source on GitHub) gives teleport, flip vehicle, and similar. [WEB]
- **GIANTS tools** (GDN account needed): GIANTS Studio 10.0.2 (IDE and remote debugger), TestRunner 0.9.16 (ModHub pre-check), Icon Generator, and the official LUADOC at script v1.15. [WEB GDN]
- **FSTools** (`fs pack | pack -d | pack -p | validate | log | test`): MIT, Python, one command for pack, deploy, launch, log-follow and TestRunner. Its README describes it as Linux tooling and runs the Windows tools through Proton. [SRC FSTools `README.md`] Use on Windows is [OPEN]; plan on a small PowerShell equivalent. Two reference repos ship their own (`New-ModZip.ps1`, `tools/install_mod.ps1`). [SRC VehicleExplorer; Tractor Cockpit]
- **Unit tests outside the game:** VDTelemetry runs `busted` specs under Lua 5.1 in GitHub Actions and gates formatting with StyLua; it keeps LuaLS/EmmyLua type stubs for engine classes in a folder that is never shipped. [SRC VDTelemetry `CLAUDE.md`, `.github/workflows/ci.yml`, `vdTelemetry/spec/`, `fsTypes/`]
- **Engine source to read:** patch 1.3 added "Lua game sources used by GIANTS Studio" to the GIANTS and Microsoft Store versions [WEB]; a community skill says base scripts live under `dataS/scripts/` and ship as compiled `.l64` on some installs [WEB]. What is readable on the dev machine is [OPEN] → S1.

### Claude skills for FS25 modding (third party)

| Skill | Licence | Notes |
|---|---|---|
| `fs25-modding-skill` (TheCodingDad-TisonK) | MIT | v2 re-checked its own claims against decompiled game source and corrected several; includes patterns, pitfalls, and an index of game source and LUADOC. [SRC] |
| `fs25-skills` (paint-a-farm) | MIT | Smaller set: scripting, debug, deploy, vehicles, maps. [SRC] |

Cautions: a skill is instructions that run inside Claude Code, so read it before installing. The first bundles decompiled GIANTS code, whose redistribution terms are GIANTS's, not the repo's MIT licence. Its own v1 shipped a `descVersion` that the game rejects, which is a reminder to verify against the local game. Treat both as reference; this file and the local game source win on conflict.

---

## 5. Prior art

### 5.1 One-handed and mouse control

| Mod | What it does | Gap for this user |
|---|---|---|
| Mouse Driving (QaerQ, closed) | Mouse as a virtual stick for driving and walking; input holds until returned to centre [WEB] | Starts disabled each session; toggles are three-key chords; camera needs Left Alt held [WEB] |
| Mouse Steering (modnext, GPL-3.0) | Mouse steers; wheel sets speed; camera can follow steering; double-click looks back [WEB][SRC] | Free look needs Left Alt held; toggles are chords [SRC `modDesc.xml`]; no on-foot mode |
| Quick Selector | Double right-click opens a click-driven HUD: enter vehicle, engine, fold/lower/power, cruise, lights, hire helper, time scale [WEB] | Lists everything, not what is relevant now; text-dense |
| Vehicle Control Addon (FS25 port) | Adaptive steering, speed hold, camera follows direction [WEB] | A realism/comfort mod; many options and key combos |
| Keep Speed | Holds the speed reached when the pedal is released [WEB] | Single feature |
| Built-in steering assist | Player handles throttle and brake; assist holds the line [WEB] | Set-up menu is on a held key |
| Tobii support (native) | Head/eye tracking moves the camera [WEB] | Hardware cost; in-cab only by reports |

No accessibility-focused mod was found for either game. The only relevant threads were disabled players asking how to free the cursor for an on-screen keyboard. [WEB] Much of the scene pushes toward more manual steps (manual attach, manual hydraulics). [WEB]

### 5.2 Organisation

| Need | Existing mod | Note |
|---|---|---|
| Pick a vehicle | Radial Vehicle Switcher | Categories, AI vehicles marked, fill bars; beta "command" mode sends workers to tasks [WEB] |
| Order the Tab cycle | Vehicle Tab Sorting; Vehicle Explorer (FS22 port, "not thoroughly tested") | [WEB][SRC] |
| Name vehicles | Vehicle Renamer | Typed names; single-player only [WEB] |
| Group vehicles | Vehicle Manager | Groups and subgroups [WEB] |
| What to do | Field To Do List; Task List | Field status plus suggested work, teleport to field; auto-tracks animal food and production [WEB][SRC] |
| Worker status | Worker Progress | One list of active AI workers, Courseplay included [WEB] |
| Resume a save | What's Next | Shows to-dos and warnings after load [WEB] |
| Reminders | Farm Reminders | Calendar-based [WEB] |

Gap: eight separate mods, each with its own hotkey, menu and visual style. Several worker mods add skills, wages and personnel screens, which raises load. Nobody offers one glanceable screen with one-click actions.

### 5.3 Voice

No voice-command mod for FS25 was found. A navigation mod plays bundled spoken directions (French) and was built partly for visually impaired players. [WEB]

---

## 6. Bridge to an external program (needed only from M4)

Proven design, MIT-licensed [SRC Farmhand `Transport.lua`, `PROTOCOL.md`]:

| Direction | Mechanism |
|---|---|
| Game → program | The mod opens `\\.\pipe\<name>` write-only as a client and writes one JSON object per line, flushing each. The program hosts the pipe. Sustained 4 Hz with no measurable cost. |
| Game → program (fallback) | The mod rewrites `modSettings/FS25_<Mod>/telemetry.json` with the latest frame. Non-atomic: the reader retries on a parse failure. |
| Program → game | The program writes one pending command to `commands.xml`; the mod polls, reads through the XML API, then deletes the file. |
| Restart detection | The program writes an instance id to `session.xml`; a changed id makes the mod drop its stale pipe handle. A write to a dead pipe does not reliably fail on Windows. |

Lessons recorded in that code: delete any stale command file at start-up; dedupe on "different id", not "greater id"; back off pipe reconnects (5 s); check file existence before the XML load when polling often; ack commands by request id so the program can show done, refused (with reason), or no answer.

VDTelemetry uses files in both directions with one file per subject, each on its own cadence. [SRC VDTelemetry `CLAUDE.md`] A third project uses a telemetry file plus an XML command file behind a Python web server for a tablet dashboard. [WEB Tractor Cockpit README]

---

## 7. Speech (deferred; recorded so the architecture leaves room)

### 7.1 Why it lives outside the mod

No sockets, no microphone access and no speech synthesis were found in the sandbox (§3.3, §3.15). Speech therefore runs in a companion program connected through §6.

### 7.2 Speech-to-text: the existing Prosodya hub

From the private `Fiavaion/Prosodya` repo (last commit 2026-07-04) [SRC]:

- A local hub serves an **OpenAI-compatible** `POST /v1/audio/transcriptions` on `127.0.0.1:8231`, backed by faster-whisper / CTranslate2 (`stt-daemon/README.md`).
- Deployed speaker model v1: Whisper large-v3 with a LoRA, 247 clips. Test WER 0.078 against a 0.153 generic baseline, on 49 held-out clips, 35 of them perfect (`notes/CURRENT_STATUS.md`). Forty-nine clips is a small sample, so small version-to-version differences are noise.
- It runs on the player's RTX 5060 Ti with float16 on GPU by default. If the game uses the same card, VRAM and frame rate need checking. [OPEN]
- The hub does not pass through a prompt or hotword parameter. [SRC grep of `stt-daemon/`]
- The recorder's targeted sets are a hardcoded `TARGETED` array in `web/src/lib/recording/protocol.ts`; the console exports `prosodya.targeted.v1` JSON that the recorder cannot yet import.
- The accept-if-better gate scores a frozen holdout drawn from v1's general sentences (ADR-0009). New farming clips all land in training, so command-accuracy gains will not show on that gate.
- A capture → correct → refine loop exists and takes `source: "corrected"` bundles (ADR-0010).

A 180-prompt farming script was produced on 2026-11-28 in `prosodya.targeted.v1` JSON (six sets of 30). Sets 1–3 double as a first draft of the voice-command vocabulary.

### 7.3 Getting command accuracy above raw WER

Ranked by expected value, none needing retraining: accept only valid commands by matching the top hypotheses against the command list; narrow candidates with game state; rename commands that his confusion matrix shows colliding; show the top two options as icons when confidence is low; never run a consequential action on a low-confidence match. Whisper-family decoders can also be grammar-constrained (whisper.cpp GBNF with a penalty on non-grammar tokens), with a reported bug where shared prefixes cut recognition short. [WEB]

### 7.4 Text-to-speech

CPU-friendly local options as of Nov 2026 [WEB]: Kokoro-82M (Apache-2.0, about 327 MB, faster than real time on CPU, preset voices only); Piper (maintained build v1.7.0, Aug 2026, very light). Windows' built-in voices need no install. Run speech on CPU so it does not compete with the game for the GPU.

---

## 8. Design consequences

1. **One command layer.** Everything the player can trigger should be a named command with a "can run now?" test and a spoken/plain label. Mouse buttons, the action wheel, Farm Board clicks, and later voice all dispatch the same commands. This is what lets speech arrive later without touching features.
2. **No holds, no chords, by default.** Every continuous action needs a latch form. Where the base game insists on a hold (steering-assist set-up), wrap it in a command.
3. **Reuse the game's assists.** Steering assist and AI workers already exist; raise the game's own actions (§3.7) instead of re-implementing them.
4. **Mouse look is the hinge.** The camera-look axis is the one continuous mouse input the game already has. Route it to steering (vehicle) or keep it as look, and switch with a single click (§3.8). The same idea on foot is S3.
5. **Events over polling.** Worker stops arrive as typed messages (§3.10). Field scans are the expensive part (§3.11); run them on a slow cadence or on demand.
6. **Icons first, words second, speech third.** Reading is slow for this user. Every UI element needs an icon, a short label, and a `speak` string from day one, even before TTS exists.
7. **Hue never alone.** State must differ by shape or word as well as colour. (VDTelemetry adopted the same rule for a colour-blind user.) [SRC VDTelemetry `CLAUDE.md`]
8. **Windows already has Sticky Keys.** Do not build modifier latching; ship chord-free defaults and document the OS feature for other mods.
9. **Claude Code cannot see the game.** Build a diagnostic channel early: a self-test report in the log at load, console commands that fire any command, and a state dump to a file under `modSettings/`. Feel and comfort still need a person.

---

## 9. Licences and reuse

| Source | Licence | What may be reused |
|---|---|---|
| Farmhand, VDTelemetry, FSTools, AutoDrive | MIT [SRC `LICENSE`] | Code and patterns, with attribution |
| Mouse Steering, Courseplay | GPL-3.0 [SRC `LICENSE`] | Ideas only, unless this project is GPL-3.0 |
| Additional Inputs | All rights reserved [SRC `LICENSE`] | Ideas only |
| Task List, Vehicle Explorer, Tractor Cockpit | No licence file found [SRC] | Ideas only |
| GIANTS game scripts | GIANTS terms | Read for reference; do not redistribute |

Techniques and API usage are not owned by the mods that use them, so learning the hook points from GPL code and writing a fresh implementation is the intended route. This is not legal advice.

---

## 10. Sources

Reference repositories (cloned 2026-11-28; last-commit date in brackets):

- Farmhand Companion — https://github.com/getflowkits/fs25-farmhand-mod (2026-11-19)
- Mouse Steering — https://github.com/modnext/mouseSteering (2026-09-13)
- Additional Inputs — https://github.com/VertexDezign/AdditionalInputs (2026-10-22)
- VDTelemetry — https://github.com/VertexDezign/VDTelemetry (2026-11-23)
- FSTools — https://github.com/VertexDezign/FSTools (2026-08-29)
- Task List — https://github.com/sprkem/FS25_TaskList (2026-05-14)
- Vehicle Explorer — https://github.com/teknogeek/FS25_VehicleExplorer (2024-12-23)
- Tractor Cockpit — https://github.com/RyanBrattam1234/LS25-Tractor-Cockpit (2026-10-12)
- AutoDrive — https://github.com/Stephan-S/FS25_AutoDrive (2026-11-14)
- Courseplay — https://github.com/Courseplay/Courseplay_FS25 (2026-11-21)
- fs25-modding-skill — https://github.com/TheCodingDad-TisonK/fs25-claude-skill (2026-08-10)
- fs25-skills — https://github.com/paint-a-farm/fs25-skills (2026-02-26)
- Prosodya (private) — https://github.com/Fiavaion/Prosodya (2026-07-04)

Official:

- GDN home, downloads, tutorials — https://gdn.giants-software.com/
- FS25 LUADOC — https://gdn.giants-software.com/documentation_scripting_fs25.php
- FS25 changelog — https://www.farming-simulator.com/changelogs/fs25.php
- FS22 changelog — https://farming-simulator.com/changelog-fs22.php
- Mods and testing (console script rule, ModHub process) — https://www.farming-simulator.com/newsArticle.php?news_id=608
- State of the ModHub, Jan 2026 — https://www.farming-simulator.com/newsArticle.php?news_id=662
- Steering assist and AI workers preview — https://www.farming-simulator.com/newsArticle.php?news_id=573
- Tobii support for FS25 — https://help.tobii.com/hc/en-us/articles/32950747834513-Farming-Simulator-2025

Community:

- Courseplay FS25 port discussion — https://github.com/Courseplay/Courseplay_FS22/discussions/3600
- Community LUADOC — https://github.com/umbraprior/FS25-Community-LUADOC
- Mouse Driving — https://www.kingmods.net/en/fs25/mods/83708/mouse-driving
- Mouse Steering listing — https://www.kingmods.net/en/fs25/mods/70573/mouse-steering
- Quick Selector — https://www.kingmods.net/en/fs25/mods/66783/quick-selector
- Radial Vehicle Switcher — https://www.kingmods.net/en/fs25/mods/75487/radial-vehicle-switcher
- Vehicle Tab Sorting — https://www.kingmods.net/en/fs25/mods/80684/vehicle-tab-sorting
- Vehicle Renamer — https://www.kingmods.net/en/fs25/mods/83964/vehicle-renamer
- Vehicle Manager — https://fs25.net/vehicle-manager-v1-0/
- Field To Do List — https://fs25.net/field-to-do-list-v0-1-0-3/
- Worker Progress — https://fs25.net/worker-progress-v1-0/
- What's Next — https://www.kingmods.net/en/fs25/mods/84598/whats-next
- Farm Reminders — https://fs25.net/farm-reminders-v1-0/
- Vehicle Control Addon (FS25) — https://www.kingmods.net/en/fs25/mods/82841/vehicle-control-addon-vca
- Keep Speed — https://www.kingmods.net/en/fs25/mods/83125/keep-speed
- Vocal and Visual GPS — https://www.fs25modhub.com/vocal-and-visual-gps-v1-0-0-0
- Sound Player — https://fs25.net/sound-player-v1-0/
- Easy Development Controls — https://farming-simulator.com/mod.php?mod_id=324487&title=fs2025
- Developer PowerTools — https://www.kingmods.net/en/fs25/mods/58480/developer-powertools
- Developer mode guide — https://alfamods.no/faq/fs25/developer/developer-mode-for-farming-simulator-25-steam
- Disabled-player threads — https://forum.giants-software.com/viewtopic.php?t=182379 and https://steamcommunity.com/app/787860/discussions/0/1678063648173779098/
- Speaker-personalised ASR case study — https://arxiv.org/pdf/2606.31722
