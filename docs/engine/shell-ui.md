# Engine ledger: SHELL AND UI (FS25_Taca)

Built 2026-11-29 from reference sources on disk only. Nothing here was run in the game.

Path aliases (relative to `d:\AIprojects\Taca\.scratch\reference\`):
- `{LD}` = `communityLuadoc/docs` (community LUADOC; `script/**` pages embed the decompiled Lua of each function, which is strong evidence; `engine/**` pages are signatures only)
- `{SK}` = `fs25skill/skill/fs25-modding-skill/references` (third-party skill, used as data only; `giants-source/VERIFIED-FACTS.md` and `GLOBALS.md` quote decompiled game code)
- Repo last-commit dates (from `git log -1`): additionalInputs 2026-10-22, autoDrive 2026-11-14, courseplay 2026-11-21, farmhand 2026-11-19, mouseSteering 2026-09-13, taskList 2026-05-14, vehicleExplorer 2024-12-23, vdTelemetry 2026-11-23, fsTools 2026-08-29.
- Licence use: GPL/unlicensed repos (mouseSteering, courseplay, taskList, vehicleExplorer, additionalInputs) are cited for names, signatures and technique only. MIT repos usable with notice: farmhand, vdTelemetry, autoDrive, fsTools.
- Status: VERIFIED = signature or behaviour read in game-derived source (LUADOC code, decompiled quotes) or in two or more independent mods; PARTIAL = seen in one mod, doc-grade only, or one detail missing; UNVERIFIED = no evidence found.

Many engine functions are absent from the engine LUADOC (`drawFilledRect`, `getNormalizedScreenValues`, `addConsoleCommand`, `Utils.*Function`, `g_inputBinding:setShowMouseCursor`). Where so, the evidence is call sites in game or mod code, and the entry says so.

---

## A. Mod package and loading

### modDesc.xml `descVersion`
- Signature: `<modDesc descVersion="N">`
- Returns: n/a
- Status: VERIFIED
- Evidence: additionalInputs/modDesc.xml:2 (114, commit 2026-10-22); vdTelemetry/vdTelemetry/modDesc.xml:2 (114, 2026-11-23); autoDrive/modDesc.xml:2 (113, 2026-11-14); mouseSteering/modDesc.xml:2 (113, 2026-09-13); courseplay/modDesc.xml:2 (105, 2026-11-21); taskList/modDesc.xml:2 (105, 2026-05-14); vehicleExplorer/modDesc.xml:2 (92, 2024-12-23); farmhand/modDesc.xml:2 (91, 2026-11-19)
- Notes: Highest seen is 114 (additionalInputs, vdTelemetry). The skill's 90..111 range ({SK}/giants-source/VERIFIED-FACTS.md:17-30) is from an older decompile and is stale. The check is `g_minModDescVersion`/`g_maxModDescVersion`. Whether installed 1.25 accepts 114 is not provable from disk (spike S1).

### modDesc.xml elements used by the references
- Signature: `<author>`, `<version>`, `<title><en>..</en><de>..</de></title>`, `<description><en><![CDATA[..]]></en></description>`, `<iconFilename>`, `<multiplayer supported="true"/>`, `<l10n filenamePrefix="l10n/l10n"/>`, `<extraSourceFiles><sourceFile filename="..."/></extraSourceFiles>`, `<specializations><specialization name= className= filename=/></specializations>`, `<actions><action name= category= axisType= displayCategory=/></actions>`, `<inputBinding><actionBinding action=><binding device="KB_MOUSE_DEFAULT" input="KEY_lctrl KEY_period"/></actionBinding></inputBinding>`, `<dependencies><dependency>FS25_x</dependency></dependencies>`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/modDesc.xml:3-12 (author, version, title with language children), :217 (l10n), :219 (icon), :220 (multiplayer), :222-224 (extraSourceFiles), :226-229 (specializations), :231-237 (actions), :239-255 (inputBinding); vdTelemetry/vdTelemetry/modDesc.xml:93-105 (icon, multiplayer, l10n, extraSourceFiles, dependencies); farmhand/modDesc.xml:2-40 (minimal modDesc)
- Notes: `category="VEHICLE"` seen in mouseSteering, additionalInputs. `axisType="HALF"` in mouseSteering and vehicleExplorer/modDesc.xml:62. `ONFOOT`/`MENU` categories are only in the skill doc ({SK}/basics/input-bindings.md), doc-grade. Description in CDATA is required by the GIANTS TestRunner (fsTools/src/fstools/pack.py:136-141). `iconFilename` may name a `.png` with the `.dds` beside it (additionalInputs/modDesc.xml:123); a ZIP mod without an icon is rejected, a folder mod loads (farmhand/modDesc.xml:17-27). Ship a 512x512 DXT1 `.dds`.

### modDesc.xml global actions and actions without a default binding
- Signature: `<action name="X"/>` with no `category` attribute, registered from the global player action events (control.md: Global on-foot actions); an `<action>` with no `<actionBinding>` entry has no default binding; `<multiplayer supported="false"/>`
- Returns: n/a
- Status: VERIFIED
- Evidence: courseplay/modDesc.xml:463 (`CP_OPEN_INGAME_MENU`, no category) with courseplay/Courseplay.lua:140-152; taskList/modDesc.xml:265 (`TL_SHOW_TASKS`, no category) with taskList/main.lua:1038-1049; actions declared without any `actionBinding`: autoDrive/modDesc.xml:54-102 (e.g. `ADCallDriver`), additionalInputs/modDesc.xml:134-150 (e.g. `VD_AI_HIGH_BEAM_ON`); `supported="false"`: vehicleExplorer/modDesc.xml:50; single mouse buttons as default bindings: courseplay/modDesc.xml:436-438 (`MOUSE_BUTTON_RIGHT`), autoDrive/modDesc.xml:124-126 (`MOUSE_BUTTON_MIDDLE`, with `axisComponent="+" neutralInput="0" index="3"`)
- Notes: Taca uses all four. That a mod default binding does not clash with a game default is NOT shown by any of these: the game's own default binding list is not on disk (control.md: Game default bindings).

### `<l10n filenamePrefix>` and language file naming
- Signature: `<l10n filenamePrefix="l10n/l10n"/>` then `l10n/l10n_<lang>.xml` (`en`, `de`, `fr`, ...)
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/modDesc.xml:217 and mouseSteering/l10n/ (27 language files plus `l10n_meta.xml`); autoDrive/modDesc.xml:51; taskList/modDesc.xml:258; {SK}/basics/localization.md:67
- Notes: Prefix may be any folder and stem; the game appends `_<lang>.xml`. English fallback for a missing language is doc-grade only. Ship `_en`.

### l10n XML structure
- Signature: `<l10n><texts><text name="KEY" text="..."/></texts></l10n>` or `<l10n><elements><e k="KEY" v="..." [tag="format"]/></elements></l10n>`
- Returns: n/a
- Status: VERIFIED
- Evidence: additionalInputs/l10n/l10n_en.xml:2-4; vehicleExplorer/translations/l10n_en.xml:2-5 (both `<texts><text name= text=>`); mouseSteering/l10n/l10n_en.xml:2-6 (`<elements><e k= v=>`)
- Notes: Both forms are in current mods. Prefer `<texts><text/>` (skill doc, most mods). `&#10;` is a line break (mouseSteering welcome text).

### Input action display names
- Signature: l10n key `input_<ACTION_NAME>` for each `<action name="ACTION_NAME">`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/l10n/l10n_en.xml:5-9; additionalInputs/l10n/l10n_en.xml:4-17; vehicleExplorer/translations/l10n_en.xml:5-12
- Notes: The text for a `displayCategory` (mouseSteering uses `VEHICLE_MOUSE_STEERING`) has no key in l10n_en.xml, so how a category heading is labelled is UNVERIFIED.

### g_i18n:getText(key) and mod scoping
- Signature: `g_i18n:getText(key [, customEnv])`; `g_i18n:hasText(key [, customEnv])`
- Returns: string; boolean. A missing key returns a "Missing ... in l10n_xx.xml" text, not nil
- Status: PARTIAL
- Evidence: mouseSteering/src/specializations/MouseSteeringVehicle.lua:94; vdTelemetry/vdTelemetry/src/integrations/Invoices.lua:75-103 (hasText(key, MOD_NAME) then getText(key, MOD_NAME); comment on per-mod texts table and the miss text); {LD}/script/Handtools/HandToolSprayCan.md:466 (base passes self.customEnvironment as 2nd arg); {SK}/giants-source/GLOBALS.md:70-72 (modEnv.g_i18n = g_i18n:addModI18N(modName))
- Notes: Inside a mod g_i18n is already mod-scoped, so one-argument getText finds own keys. Counter-evidence: autoDrive/register.lua:318-331 copies its texts into global g_i18n.texts because the mod-based l10n lookup "only really works for vehicles, not UI and script mods". I18N source is not on disk.

### XML `$l10n_KEY`
- Signature: `text="$l10n_KEY"` in GUI XML
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/data/gui/dialogs/MouseSteeringSettingsDialog.xml:13-30
- Notes: Resolves mod keys and base keys (line 16 uses `$l10n_ui_settingsControls`).

### source(path, environment?)
- Signature: `source(string filename [, ref environment])`
- Returns: nothing documented
- Status: VERIFIED
- Evidence: {LD}/engine/General/source.md; mouseSteering/src/main.lua:45-47; autoDrive/register.lua:11
- Notes: `g_currentModDirectory` ends with a slash (mouseSteering concatenates directly). Wrapped by the sandbox ({SK}/giants-source/GLOBALS.md:76-77). One `main.lua` with an ordered list gives explicit load order (mouseSteering/src/main.lua:18-47).

### g_currentModDirectory, g_currentModName, g_currentModSettingsDirectory
- Signature: globals set while the mod's scripts are sourced
- Returns: directory string ending in "/"; mod name string (e.g. FS25_Taca); settings directory string
- Status: PARTIAL
- Evidence: additionalInputs/AI.lua:12-13; mouseSteering/src/main.lua:9-13 (all three; third guarded with `or ""`); {SK}/giants-source/GLOBALS.md:41-42
- Notes: Capture into file-level locals while sourcing (all references do): later they name whichever mod loaded last. `g_currentModSettingsDirectory` is in one mod only and guarded; fall back to `getUserProfileAppPath() .. "modSettings/FS25_Taca/"`.

### Utils.getFilename
- Signature: `Utils.getFilename(relativePath, baseDirectory)`
- Returns: joined path string
- Status: VERIFIED (by use)
- Evidence: autoDrive/register.lua:11-40; autoDrive/scripts/AutoDrive.lua:513-515; courseplay/scripts/gui/plots/CoursePlot.lua:34; additionalInputs/AI.lua:87
- Notes: `Utils` source not on disk; semantics from call sites.

### extraSourceFiles load order
- Signature: `<sourceFile filename=.../>` entries
- Returns: n/a
- Status: PARTIAL
- Evidence: farmhand/modDesc.xml:29-37 (dependencies first, entry last); courseplay/modDesc.xml:104-125; vdTelemetry/vdTelemetry/modDesc.xml:96-99
- Notes: All references list dependencies first, implying document order; no source states it. Use one `main.lua` that `source()`s the rest.

### require, dofile, loadfile, loadstring, setfenv, getfenv
- Signature: standard Lua 5.1 globals
- Returns: n/a
- Status: PARTIAL
- Evidence: `require`: no use in any shipped mod script. `dofile`: only in busted specs (vdTelemetry/vdTelemetry/spec/AutoDrive_spec.lua:10-19). `getfenv(0)`: autoDrive/register.lua:329, autoDrive/scripts/Manager/RoutesManager.lua:75, courseplay/scripts/courseManager/FileSystem.lua:84. `getfenv(0).loadstring`: courseplay/scripts/CpUtil.lua:108 and courseplay/scripts/dev/ConsoleCommands.lua:180 (developer console; chunk text contains `setfenv(1, ModName)`). `loadfile`: no evidence.
- Notes: Use `source()` only. `loadstring` is wrapped to the mod env ({SK}/giants-source/GLOBALS.md:76-77) but RESEARCH §2 says a patch disabled it; Courseplay (2026-11-21) still calls it in a dev command only. Not for runtime use.

### Mod environment (own globals table)
- Signature: per-mod `_G[modName]` with `__index = _G`; mod `g_i18n` replaced; `InitEventClass`, `InitObjectClass`, `registerObjectClassName`, `addSpecialization` auto-prefixed with the mod name
- Returns: n/a
- Status: VERIFIED
- Evidence: {SK}/giants-source/GLOBALS.md:57-96 (quotes mods.lua ~428-520); vdTelemetry/vdTelemetry/src/integrations/Invoices.lua:97-99 (`_G[MOD_NAME]` is another mod's env); additionalInputs/AI.lua:112 (`getmetatable(_G).__index.g_vdAdditionalInputs = ...` publishes a global others can read)
- Notes: A mod name equal to an existing global is rejected (GLOBALS.md:66-69). Share state with engine callbacks via a mission field (mouseSteering `mission.mouseSteering`, main.lua:59).

### Class(X [, Base])
- Signature: `local X_mt = Class(X [, Base])`; installs `class()`, `superClass()`, `isa(other)`, default `new`
- Returns: metatable
- Status: VERIFIED
- Evidence: {SK}/giants-source/VERIFIED-FACTS.md:130-143 (quotes shared/class.lua); farmhand/scripts/Transport.lua:30
- Notes: A nil base prints an error and a callstack.

### Logging.info / warning / error
- Signature: `Logging.info(string fmt, any ...)`, `Logging.warning(...)`, `Logging.error(...)`; also `fatal`, `xmlError`, `xmlInfo`, `xmlWarning`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/script/Misc/Logging.md:20-35, 103-135; autoDrive/register.lua:166, :173; mouseSteering/src/MouseSteering.lua:204
- Notes: Printf-style placeholders; prefixes `Error:`, `Warning:`, `Info:`. `Logging.devInfo`: no definition or call in any mod or relevant doc: UNVERIFIED, do not use.

### print, printWarning, printError, printCallstack
- Signature: `print(...)`; `printWarning(msg)`; `printError(msg)`; `printCallstack(string? message)`
- Returns: nothing
- Status: PARTIAL
- Evidence: farmhand/scripts/Transport.lua:83; {LD}/engine/Debug/printCallstack.md; {LD}/engine/General/printError.md, printWarning.md; {SK}/lua-source-index/base/GuiSoundPlayer.lua (printWarning)
- Notes: Log line format for `print` not shown.

### addModEventListener(obj) and callbacks
- Signature: `addModEventListener(obj)`; optional methods `loadMap(name)`, `deleteMap()`, `update(dt)`, `draw()`, `mouseEvent(posX, posY, isDown, isUp, button)`, `keyEvent(unicode, sym, modifier, isDown)`
- Returns: nothing
- Status: VERIFIED
- Evidence: farmhand/scripts/Farmhand.lua:325-509; autoDrive/register.lua:296-312 (stubs with exact parameter lists); courseplay/Courseplay.lua:204-235; vehicleExplorer/VehicleSort.lua:263-331 (`update()` ignores dt; empty `keyEvent`)
- Notes: Missing methods are fine. Dispatch is `pairs()` over `g_modEventListeners` (Farmhand.lua:329-340): order not guaranteed; a mod removing itself in `loadMap` can make the next listener miss `loadMap`. Add a first-`update` fallback start (Farmhand.lua:326-345).

### update(dt) units
- Signature: `update(dt)`, dt in milliseconds
- Returns: n/a
- Status: VERIFIED
- Evidence: farmhand/scripts/Farmhand.lua:30-31, :355-371 (`FAST_MS = 250` compared with summed dt); farmhand/scripts/Transport.lua:51, :234-256
- Notes: Whether dt is scaled by time scale is not shown. `update` does not run while paused (see Pausing).

### draw()
- Signature: `draw()`, no arguments
- Returns: n/a
- Status: VERIFIED
- Evidence: courseplay/Courseplay.lua:204-215; mouseSteering/src/MouseSteering.lua:92-97; vehicleExplorer/VehicleSort.lua:310-322
- Notes: Timing under menus and pause: see "draw() timing" in B.

### removeModEventListener
- Signature: `removeModEventListener(obj)`
- Returns: nothing
- Status: PARTIAL
- Evidence: farmhand/scripts/Farmhand.lua:331-334 (comment only: it does a table.remove)
- Notes: No reference mod calls it. Not needed; guard inside the listener.

### Mission00.load / loadMission00Finished hooks
- Signature: `Mission00.load = Utils.prependedFunction(Mission00.load, fn(mission, ...))`; `Mission00.loadMission00Finished = Utils.appendedFunction(Mission00.loadMission00Finished, fn(mission, node))`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/src/main.lua:55-74 (first arg is the mission; `mission.cancelLoading` checked), :145-146
- Notes: Install once at source time. `Mission00.onStartMission`: no hook or definition in any reference: UNVERIFIED. Base alternative: `g_messageCenter:subscribeOneshot(MessageType.CURRENT_MISSION_LOADED, fn, target)` ({LD}/script/Player/Player.md:810), PARTIAL.

### FSBaseMission.delete / saveSavegame hooks
- Signature: `FSBaseMission.delete = Utils.appendedFunction(FSBaseMission.delete, fn(mission))`; `FSBaseMission.saveSavegame = Utils.appendedFunction(FSBaseMission.saveSavegame, fn(mission))`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/src/main.lua:144; taskList/main.lua:64, :72-79 (`self` is the mission; path `g_currentMission.missionInfo.savegameDirectory .. "/"`)
- Notes: TaskList installs the saveSavegame hook inside `loadMap`, so it stacks on each reload. Install once at source time. `FSBaseMission` has no LUADOC page.

### TypeManager.finalizeTypes / validateTypes hooks
- Signature: `TypeManager.finalizeTypes = Utils.appendedFunction(TypeManager.finalizeTypes, fn(typeManager))` or `TypeManager.validateTypes = Utils.prependedFunction(TypeManager.validateTypes, fn(typeManager))`; inside use `typeManager.typeName == "vehicle"`, `typeManager:getTypes()`, `typeManager:addSpecialization(typeName, "<modName>.<specName>")`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/src/main.lua:148 and src/misc/AdditionalSpecialization.lua:12-45; additionalInputs/AI.lua:120 and :86-100; courseplay/Courseplay.lua:292; autoDrive/register.lua:368; vehicleExplorer/RegisterSpecialization.lua:123
- Notes: Both phases work in shipping mods. Spec name = `<modName>.<name from modDesc>`.

### Utils.appendedFunction / prependedFunction / overwrittenFunction
- Signature: `appendedFunction(orig, new)`: orig then new, same args; `prependedFunction(orig, new)`: new then orig; `overwrittenFunction(orig, new)`: `new(self, superFunc, ...)`, call `superFunc(self, ...)` for the original
- Returns: the combined function (assign it back)
- Status: PARTIAL
- Evidence: mouseSteering/src/main.lua:93-99, :102-131, :134-140 (overwritten handlers `(self, superFunc, ...)`, return the `superFunc(...)` result); :55-74 (prepended and appended handlers get `(self, ...)`); {SK}/basics/lua-patterns.md:123-161 (doc-grade)
- Notes: `Utils` source not on disk; inferred from consistent use.

### Undoing hooks on unload
- Signature: n/a (convention)
- Returns: n/a
- Status: VERIFIED (finding: no reference mod restores a hook)
- Evidence: mouseSteering/src/main.lua:49-52, :77-90 (hooks stay; each handler checks `modEnvironment ~= nil and g_modIsLoaded[modName]`; state freed in the `FSBaseMission.delete` hook); farmhand/scripts/Farmhand.lua:411-427 (`g_messageCenter:unsubscribeAll(self)` in `deleteMap`, comment on duplicate firing after reload); taskList/main.lua:64
- Notes: RESEARCH §3.4 "restore every hook" is the skill's advice; shipping mods install once at source time and gate each hook on a live-state check. Do the same. `unsubscribeAll(self)` is the verified subscription cleanup.

### Specialization registration from modDesc
- Signature: `<specialization name="x" className="X" filename="src/specializations/X.lua"/>`
- Returns: n/a
- Status: VERIFIED
- Evidence: mouseSteering/modDesc.xml:226-229; mouseSteering/src/misc/AdditionalSpecialization.lua:20-21
- Notes: Registers the spec only; a `TypeManager` hook attaches it to types.

### Specialization registration by script
- Signature: `g_specializationManager:addSpecialization(name, className, filename, customEnvironment)`; `g_specializationManager:getSpecializationByName(name)`; `g_vehicleTypeManager:addSpecialization(typeName, specName)`
- Returns: nothing
- Status: VERIFIED
- Evidence: additionalInputs/AI.lua:87, :95; autoDrive/register.lua:159-175
- Notes: Pass `nil` as 4th arg; the sandbox forces `customEnvironment` to the mod name ({SK}/giants-source/GLOBALS.md:76).

### Required static functions of a specialization
- Signature: `X.prerequisitesPresent(specializations)`; `X.initSpecialization()`; `X.registerFunctions(vehicleType)`; `X.registerOverwrittenFunctions(vehicleType)`; `X.registerEventListeners(vehicleType)`
- Returns: `prerequisitesPresent` returns boolean
- Status: VERIFIED
- Evidence: mouseSteering/src/specializations/MouseSteeringVehicle.lua:13-65; {LD}/script/Specializations/Drivable.md:1729-1755; autoDrive/scripts/Specialization.lua:1-40
- Notes: A wrong `prerequisitesPresent` attaches the spec to unsuitable types.

### SpecializationUtil functions
- Signature: `registerEventListener(vehicleType, "onX", SpecClass)`; `registerFunction(vehicleType, "name", fn)`; `registerOverwrittenFunction(vehicleType, "name", fn)`; `hasSpecialization(SpecClassOrName, typeEntry.specializations)`
- Returns: hasSpecialization returns boolean
- Status: VERIFIED
- Evidence: mouseSteering/src/specializations/MouseSteeringVehicle.lua:28-65; mouseSteering/src/misc/AdditionalSpecialization.lua:24-36 (class or a mod-prefixed name string)
- Notes: Overwritten functions receive `(self, superFunc, ...)`.

### Specialization event listener names and signatures
- Signature: `onLoad(savegame)`; `onUpdate(dt, isActiveForInput, isActiveForInputIgnoreSelection, isSelected)`; `onDraw(isActiveForInput, isActiveForInputIgnoreSelection, isSelected)`; `onEnterVehicle(isControlling)`; `onLeaveVehicle(wasEntered)`; `onRegisterActionEvents(isActiveForInput, isActiveForInputIgnoreSelection)`; `onDelete()`; `onReadStream(streamId, connection)`; `onWriteStream(streamId, connection)`
- Returns: n/a
- Status: VERIFIED
- Evidence: {LD}/script/Specializations/Drivable.md:1284, :1128, :835; AIModeSelection.md:271 and BaleLoader.md:2737 (onDraw); Enterable.md:1713 (`onEnterVehicle`, `isControlling`), :1795 (`onLeaveVehicle`, `wasEntered`); mouseSteering MouseSteeringVehicle.lua:70, 342, 595, 640, 856
- Notes: A spec onDraw is per vehicle; use the listener `draw()` for global UI.

### spec_<name> field and prefix rules
- Signature: the real field is `self["spec_<modName>.<specName>"]`; mods alias it
- Returns: spec table
- Status: VERIFIED
- Evidence: mouseSteering/src/specializations/MouseSteeringVehicle.lua:71
- Notes: Base specs have no prefix (`spec_drivable`). Alias in `onLoad`.

### Detecting other mods
- Signature: `g_modIsLoaded[modName]` (boolean); `g_modManager:getModByName(name)` (table with `.version`, `.title`); `g_modManager:getActiveMods()` (list of such tables)
- Returns: see signature
- Status: VERIFIED (first three); iterating `g_modIsLoaded` with `pairs` PARTIAL; `g_modNameToDirectory` UNVERIFIED
- Evidence: mouseSteering/src/main.lua:51 and src/misc/MouseSteeringCameraRotation.lua:123; courseplay/Courseplay.lua:76, :270; autoDrive/register.lua:153 (`g_modManager:getModByName(g_currentModName).version` at source time), :350-356 (`getActiveMods()` entries have `.title`); `_G[modName]` is the other mod env (vdTelemetry Invoices.lua:97-99)
- Notes: `g_modNameToDirectory`: no hit anywhere. The entries of `getActiveMods()` show `.title` and `.version` only; no field holding the mod name is on disk, so Taca lists names from the keys of `g_modIsLoaded` (only ever indexed in the references, never iterated). In-game check: `tacaDump` lists the same mods as the mods screen.

### Game version
- Signature: none found
- Returns: n/a
- Status: UNVERIFIED
- Evidence: no game-version global in any reference or doc (searched `g_gameVersion*`, `g_buildName`, `getGameVersion`); only `g_minModDescVersion` / `g_maxModDescVersion` ({SK}/giants-source/VERIFIED-FACTS.md:17-30)
- Notes: `ports.game.info().gameVersion` is nil, so the self-test block prints "unknown". In-game check: `for k in pairs(_G) do if k:lower():find("version") then print(k) end end` in the console.

---

## B. Drawing

### createImageOverlay
- Signature: `createImageOverlay(string textureFilename, boolean? deferredActivation)`
- Returns: entityId overlay
- Status: VERIFIED
- Evidence: {LD}/engine/Overlays/createImageOverlay.md; vehicleExplorer/VehicleSort.lua:1259; courseplay/scripts/gui/plots/CoursePlot.lua:33-36
- Notes: A load that fails returns `0`, not an error: base code tests `imageOverlay ~= 0` ({LD}/script/GUI/GuiOverlay.md:146-152) and guards `delete` with `overlayId ~= 0` ({LD}/script/GUI/Overlay.md:157, {SK}/lua-source-index/base/Overlay.lua:85-91). That a missing file gives `0` (rather than a throw) is inferred from that handling: PARTIAL, check in game. `RenderAdapter.icon` loads `Taca.MOD_DIRECTORY .. "icons/<iconId>.dds"` on first use, caches the id (or the failure) and draws an outlined square plus one warn line for a `0`. Formats loaded in references: `.dds` (CoursePlot.lua:34-36), `.png` (base `dataS/menu/black.png`, `dataS/menu/base/graph_pixel.png`: {LD}/script/Wheels/WheelDebug.md:117). Ship `.dds`: the fsTools README warns the TestRunner flags a `.png` where a `.dds` is expected (README.md:85-90). Mod files via `Utils.getFilename(rel, g_currentModDirectory)`.

### renderOverlay
- Signature: `renderOverlay(entityId overlayId, float x, float y, float width, float height)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Overlays/renderOverlay.md (only allowed within draw; x,y screenspace 0..1; width/height normalised, 1 = full screen); {SK}/lua-source-index/base/Overlay.lua:224-262
- Notes: (x, y) is the bottom-left corner. Do not call from `update`.

### setOverlayColor
- Signature: `setOverlayColor(entityId overlayId, float r, float g, float b, float a)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Overlays/setOverlayColor.md; vehicleExplorer/VehicleSort.lua:1422
- Notes: Colour multiplies the texture and persists on the overlay; set it before every render when one overlay is shared (courseplay CoursePlot.lua:136).

### setOverlayCornerColor
- Signature: `setOverlayCornerColor(entityId overlayId, integer cornerIndex, float r, float g, float b, float a)`; corner 0 bottom left, 1 top left, 2 bottom right, 3 top right
- Returns: nothing
- Status: VERIFIED (LUADOC only; no mod uses it)
- Evidence: {LD}/engine/Overlays/setOverlayCornerColor.md
- Notes: Gives gradients.

### setOverlayUVs
- Signature: `setOverlayUVs(entityId overlayId, u0, v0, u1, v1, u2, v2, u3, v3)`; order bottom-left, top-left, bottom-right, top-right (original = 0,0, 0,1, 1,0, 1,1)
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Overlays/setOverlayUVs.md; {SK}/lua-source-index/base/Overlay.lua:115-121 (`setOverlayUVs(id, unpack(uvs))`, table of 8 values); courseplay/scripts/gui/plots/CoursePlot.lua:36
- Notes: `GuiUtils.getUVs({xPx, yPx, wPx, hPx}, {texW, texH})` returns the 8 values (courseplay CoursePlot.lua:36; taskList/main.lua:206). Its body is not on disk (PARTIAL).

### setOverlayRotation
- Signature: `setOverlayRotation(entityId overlayId, float rotation, float pivotX, float pivotY)`; radians; pivot is an offset from the overlay position
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Overlays/setOverlayRotation.md; {SK}/lua-source-index/base/Overlay.lua:185-200; courseplay/scripts/gui/plots/CoursePlot.lua:137 and :228-229; autoDrive/scripts/AutoDrive.lua:385-389
- Notes: Rotation persists on the overlay: reset with `setOverlayRotation(id, 0, 0, 0)` after drawing (Courseplay and AutoDrive both do). x and y have different pixel sizes: Courseplay divides the y extent by `g_screenAspectRatio` when it computes line length (CoursePlot.lua:132); expect to apply the same correction to any rotated tile.

### Overlay deletion
- Signature: `delete(entityId overlayId)` (global `delete`)
- Returns: nothing
- Status: VERIFIED
- Evidence: {SK}/lua-source-index/base/Overlay.lua:85-91 (releases the texture file handle)
- Notes: No `deleteOverlay` exists in the engine LUADOC. The same `delete` frees XML handles ({SK}/lua-source-index/base/GuiSoundPlayer.lua). `RenderAdapter`'s lifecycle `stop` deletes every icon overlay it created.

### drawFilledRect
- Signature: `drawFilledRect(x, y, width, height, r, g, b, a)`; x, y is the bottom-left corner, all normalised 0..1
- Returns: nothing
- Status: VERIFIED (call shape); alpha blending PARTIAL
- Evidence: base game code calls it with this shape: {LD}/script/GUI/Gui.md:401-404 (`absPosition[1] - xPixel, absPosition[2] - yPixel, absSize[1] + 2 * xPixel, yPixel, 1, 0.5, 0, 1`; `absPosition` is the bottom-left corner), {LD}/script/GUI/GuiElement.md:498-501, {LD}/script/GUI/PictureElement.md:70-72, {LD}/script/GUI/ButtonElement.md:240 (a 0.7 alpha), {LD}/script/Debug/DebugDensityMap.md:105 (`math.max(color[4], 0.5)`); autoDrive/scripts/Hud/PullDownList.lua:158 (0.9 alpha); mouseSteering/src/hud/MouseSteeringIndicatorDisplay.lua:192
- Notes: Not in the engine LUADOC, but base GUI code (several classes) passes `x, y, w, h, r, g, b, a` in that order. Axis-aligned, colour only, no texture or rotation. One engine call per rectangle, so `RenderAdapter.rect` and `frame` use it instead of a tinted pixel overlay. Several callers pass an alpha below 1, which implies blending; the visible result is still to be checked in game (open items).

### drawLine2D
- Signature: `drawLine2D(x1, y1, x2, y2, width, r, g, b, a)`
- Returns: nothing
- Status: PARTIAL
- Evidence: taskList/gui/MenuTaskList.lua:209-210 (width `g_pixelSizeX * 4`); {LD}/script/GUI/GuiElement.md:490-496
- Notes: Not in the engine LUADOC. `width` is in x-normalised units.

### White or pixel texture
- Signature: `'dataS/menu/base/graph_pixel.dds'` (or `.png`); `'dataS/menu/black.png'`; or `g_baseUIFilename` with UVs `g_colorBgUVs`
- Returns: n/a
- Status: PARTIAL
- Evidence: courseplay/scripts/gui/hud/CpBaseHud.lua:185 and scripts/gui/plots/CoursePlot.lua:33 (`graph_pixel.dds` tinted with `setOverlayColor`); {LD}/script/Wheels/WheelDebug.md:117 and {SK}/lua-source-index/VehicleDebug.lua:493 (`.png`); vehicleExplorer/VehicleSort.lua:1259 (`black.png`); autoDrive/scripts/Hud/HudIcon.lua:11 and courseplay CpBaseHud.lua:107 (`g_baseUIFilename`, `g_colorBgUVs`)
- Notes: The pixel colour is not stated anywhere (both mods tint it, so presumably white). `g_baseUIFilename` and `g_colorBgUVs` are only used, never defined, on disk. `g_plainColorSliceId` is used by base HUD code ({SK}/lua-source-index/base/StatusBar.lua:31): PARTIAL. Not used by Taca: `RenderAdapter.rect` draws with `drawFilledRect` (one call, no texture). Keep this as the route if `drawFilledRect` ever fails the in-game check.

### Overlay class
- Signature: `Overlay.new(filename, x, y, width, height [, customMt])`; `:setColor(r,g,b,a)`; `:setUVs({8 values})`; `:setPosition(x,y)`; `:setDimension(w,h)`; `:setRotation(rad, centerX, centerY)`; `:setAlignment(vertical, horizontal)` with `Overlay.ALIGN_VERTICAL_TOP/MIDDLE/BOTTOM`, `Overlay.ALIGN_HORIZONTAL_LEFT/CENTER/RIGHT`; `:setIsVisible(bool)`; `:render([clipX1, clipY1, clipX2, clipY2])`; `:delete()`
- Returns: Overlay instance
- Status: VERIFIED
- Evidence: {SK}/lua-source-index/base/Overlay.lua:37 (new), :85 (delete), :99 (setColor), :115 (setUVs), :138 (setPosition), :154 (setDimension), :189 (setRotation), :224 (render), :309 (setAlignment), :331 (setIsVisible); autoDrive/scripts/Hud/HudIcon.lua:11; courseplay CpBaseHud.lua:185-187
- Notes: The `Overlay.DEFAULT_UVS` literal is not on disk. `setColor` skips unchanged values, so it is cheap per frame.

### g_overlayManager (slice ids)
- Signature: `g_overlayManager:addTextureConfigFile(xmlPath, prefix [, customEnv])`; `g_overlayManager:createOverlay("<prefix>.<slice>", x, y, w, h [, customEnv])`; `g_overlayManager:getSliceInfoById(id [, customEnv])` (table with `.uvs`)
- Returns: Overlay (createOverlay)
- Status: VERIFIED
- Evidence: {SK}/lua-source-index/base/OverlayManager.lua:31, :149, :194; mouseSteering/src/gui/MouseSteeringGui.lua:32; mouseSteering/src/hud/MouseSteeringIndicatorDisplay.lua:20; autoDrive/scripts/Gui.lua:2; courseplay/Courseplay.lua:24-25
- Notes: Needs a texture-config XML mapping slice names to rectangles of one atlas. Optional for Taca: `createImageOverlay` plus UVs does the same job.

### renderText
- Signature: `renderText(float x, float y, float fontSize, string text)`; origin bottom-left; text may contain line breaks
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Text Rendering/renderText.md; vehicleExplorer/VehicleSort.lua:552, :596, :789
- Notes: `fontSize` is a fraction of screen height. y is the baseline unless vertical alignment is changed.

### setTextColor / setTextBold
- Signature: `setTextColor(r, g, b, a)`; `setTextBold(boolean)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/engine/Text Rendering/setTextColor.md, setTextBold.md; vehicleExplorer/VehicleSort.lua:549-554, :593-598
- Notes: Global state for all following `renderText` calls.

### setTextAlignment / RenderText.ALIGN_*
- Signature: `setTextAlignment(integer alignment)`; constants `RenderText.ALIGN_LEFT`, `RenderText.ALIGN_CENTER`, `RenderText.ALIGN_RIGHT`
- Returns: nothing
- Status: VERIFIED (names); numeric values not on disk
- Evidence: {LD}/engine/Text Rendering/setTextAlignment.md; vehicleExplorer/VehicleSort.lua:1241-1243; {LD}/script/Hud/ExtendedCombineHUDExtension.md:91, :166
- Notes: Use the named constants only.

### setTextVerticalAlignment / RenderText.VERTICAL_ALIGN_*
- Signature: `setTextVerticalAlignment(integer v)`; constants `RenderText.VERTICAL_ALIGN_BASELINE`, `VERTICAL_ALIGN_MIDDLE`, `VERTICAL_ALIGN_TOP`, `VERTICAL_ALIGN_BOTTOM`
- Returns: nothing
- Status: VERIFIED (names)
- Evidence: {LD}/engine/Text Rendering/setTextVerticalAlignment.md; {LD}/script/Hud/ExtendedCombineHUDExtension.md:92 and :165; {LD}/script/Debug/DebugText.md:63; {LD}/script/GUI/ButtonOverlay.md:172, {LD}/script/GUI/NavigationMarker.md:109 (MIDDLE); {LD}/script/Hud/IngameMessage.md:53 (TOP)
- Notes: BASELINE is what base HUD code restores. `RenderAdapter.text` sets MIDDLE and renders at the vertical middle of its line box (`y + sizePx / 2` from the top), because the names are verified in base code but no source states where the glyphs sit relative to `y`: that vertical placement is PARTIAL (open items).

### getTextWidth / getTextHeight / getTextLength
- Signature: `getTextWidth(float fontSize, string text)` returns width; `getTextHeight(float fontSize, string text)` returns `height, numLines`; `getTextLength(float fontSize, string text, integer maxNumLines)` returns numChars
- Returns: see signature
- Status: VERIFIED
- Evidence: {LD}/engine/Text Rendering/getTextWidth.md, getTextHeight.md, getTextLength.md
- Notes: Width depends on the current bold flag: set bold first (vehicleExplorer/VehicleSort.lua:625 comment). `fontSize` is a fraction of screen height (as for `renderText`); the width comes back in the same x-normalised units `renderText` takes for x, so `RenderAdapter.textWidth` multiplies it by the 1920 reference width. That the result is x-normalised is inferred from HUD code that adds it to x positions: PARTIAL (open items).

### setTextWrapWidth / setTextLineHeightScale / setTextLineBounds / setTextClipArea
- Signature: `setTextWrapWidth(float wrapWidth, boolean? allowForcedWrap)`; `setTextLineHeightScale(float)` (constant `RenderText.DEFAULT_LINE_HEIGHT_SCALE` exists in base code); `setTextLineBounds(integer startLine, integer numLines)`; `setTextClipArea(minX, minY, maxX, maxY)` (unit area disables)
- Returns: nothing
- Status: VERIFIED (signatures); "off" values PARTIAL
- Evidence: {LD}/engine/Text Rendering/setTextWrapWidth.md, setTextLineHeightScale.md, setTextLineBounds.md, setTextClipArea.md
- Notes: Global state. The "off" values for wrap width (0) and line bounds (0, 0) are not documented: confirm in game, and reset them after use.

### Text state reset convention
- Signature: restore `setTextBold(false)`, `setTextAlignment(RenderText.ALIGN_LEFT)`, `setTextVerticalAlignment(RenderText.VERTICAL_ALIGN_BASELINE)`, `setTextColor(1,1,1,1)` at the end of each draw routine
- Returns: n/a
- Status: VERIFIED
- Evidence: {LD}/script/Hud/ExtendedCombineHUDExtension.md:159-166 (bold off, baseline, left); vehicleExplorer/VehicleSort.lua:792-793
- Notes: State is shared with all other drawing code. `RenderAdapter.text` sets bold, alignment, vertical alignment and colour before each `renderText` and restores all four straight after (also when `renderText` throws), so nothing leaks into the game HUD.

### Screen metrics globals
- Signature: `g_screenWidth`, `g_screenHeight`, `g_screenAspectRatio`, `g_referenceScreenWidth` (1920), `g_referenceScreenHeight` (1080), `g_pixelSizeX`, `g_pixelSizeY`, `g_aspectScaleX`, `g_aspectScaleY`
- Returns: numbers
- Status: VERIFIED
- Evidence: autoDrive/scripts/Hud.lua:173; courseplay CpBaseHud.lua:88; {LD}/script/GUI/HUDElement.md:506-557 (`px * scale * g_aspectScaleX / g_referenceScreenWidth`, `px * scale * g_aspectScaleY / g_referenceScreenHeight`); {LD}/script/GUI/BoxLayoutElement.md:534; {SK}/giants-source/VERIFIED-FACTS.md:49-58 (reference size at main.lua:91-92)
- Notes: Pixel to screen as the base HUD does it: `xNorm = px * g_aspectScaleX / g_referenceScreenWidth`, `yNorm = px * g_aspectScaleY / g_referenceScreenHeight`. To keep a tile square: `widthNorm = heightNorm / g_screenAspectRatio` (autoDrive MessagesManager.lua:64). Origin bottom-left, y up.

### getNormalizedScreenValues(px, px)
- Signature: `getNormalizedScreenValues(widthPx, heightPx)` returns `widthNorm, heightNorm`
- Returns: two numbers
- Status: PARTIAL
- Evidence: autoDrive/scripts/Hud/Hotspot.lua:9; courseplay/scripts/gui/hud/CpBaseHud.lua:~190; the `GuiUtils.getNormalizedScreenValues(values, default)` variant returns a table ({SK}/lua-source-index/base/OverlayManager.lua:97)
- Notes: Body not on disk. Use the explicit formula above.

### UI scale
- Signature: `g_gameSettings:getValue(GameSettings.SETTING.UI_SCALE)` (string key `"uiScale"` also works); change event `g_messageCenter:subscribe(MessageType.SETTING_CHANGED[GameSettings.SETTING.UI_SCALE], fn, target)`
- Returns: number
- Status: VERIFIED
- Evidence: mouseSteering/src/hud/MouseSteeringHud.lua:32 and :41; autoDrive/scripts/Hud.lua:72, :101, :358; {LD}/script/Extensions/AIModeHUDExtension.md:62
- Notes: Unsubscribe with `g_messageCenter:unsubscribeAll(self)` on delete (mouseSteering MouseSteeringHud.lua, delete function).

### draw() timing (menus, pause, HUD hiding)
- Signature: n/a
- Returns: n/a
- Status: PARTIAL
- Evidence: courseplay/Courseplay.lua:204-215 (guards its own drawing with `not g_gui:getIsGuiVisible()` and `not g_noHudModeEnabled`, implying `draw()` also fires while a GUI is open); mouseSteering/src/MouseSteering.lua:92-97 (`not mission.hud.isMenuVisible and not g_noHudModeEnabled`); {LD}/script/GUI/Gui.md:471-473; farmhand/scripts/Commands.lua:~859-870 and :1305-1331 (pausing halts the mission update, so the mod stops ticking)
- Notes: Inference: mod `draw()` fires every rendered frame including under menus, and each mod hides its own HUD. `update(dt)` stops during pause (Farmhand, field-observed 3 Aug). Whether `draw`, `mouseEvent`, `keyEvent` still fire while paused is UNVERIFIED.

### g_gui:getIsGuiVisible, g_gui.currentGuiName, g_noHudModeEnabled
- Signature: `g_gui:getIsGuiVisible()` returns boolean (`currentGui ~= nil or getIsDialogVisible()`); `g_gui.currentGuiName` string (empty when none); `g_noHudModeEnabled` boolean
- Returns: see signature
- Status: VERIFIED
- Evidence: {LD}/script/GUI/Gui.md:471-473; autoDrive/scripts/Utils/AutoDriveUtilFuncs.lua:369, :373; vehicleExplorer/VehicleSort.lua:1925; courseplay/Courseplay.lua:212; mouseSteering/src/MouseSteering.lua:93
- Notes: A mod-drawn modal with a shown cursor is not a GUI: `getIsGuiVisible()` stays false, so keep your own "modal open" flag.

### Circles, arcs, rotated quads
- Signature: no circle, arc or pie primitive. Rotated rectangles via `setOverlayRotation`; thin rotated rectangles as lines (Courseplay technique); `drawLine2D`; `drawFilledRect` is axis-aligned
- Returns: n/a
- Status: VERIFIED (that rotation exists and that no pie/arc function exists in the Overlays listing)
- Evidence: {LD}/engine/Overlays/ (listing: createImageOverlay, renderOverlay, setOverlayColor, setOverlayCornerColor, setOverlayLayer, setOverlayRotation, setOverlayUVs, 2D masks, SDF width); courseplay/scripts/gui/plots/CoursePlot.lua:121-137; autoDrive/scripts/AutoDrive.lua:380-389; {LD}/engine/Debug/drawDebugLine.md (3D world space, debug only)
- Notes: An 8-tile ring is feasible, and each tile can be rotated to face the centre. A pre-rendered DDS wedge with alpha, rotated through `setOverlayRotation`, is engine-supported but no reference does it. `setOverlaySignedDistanceFieldWidth` exists (LUADOC only) for SDF textures.

---

## C. Mouse and modal overlays

### g_inputBinding:setShowMouseCursor
- Signature: `g_inputBinding:setShowMouseCursor(boolean show [, boolean second])`
- Returns: nothing
- Status: PARTIAL
- Evidence: autoDrive/scripts/Hud.lua:397-400 (one argument); {LD}/script/GUI/ScreenElement.md:243 and :268 (base: stores `getShowMouseCursor()` on open and restores it on close); {LD}/script/GUI/GuiTopDownCursor.md:146 (`setShowMouseCursor(true, true)` next to `wrapMousePosition`)
- Notes: The meaning of the second boolean is not stated anywhere. Use the one-argument form. Pattern from base: remember the old state, set, restore on close.

### g_inputBinding:getShowMouseCursor
- Signature: `g_inputBinding:getShowMouseCursor()`
- Returns: boolean
- Status: VERIFIED
- Evidence: autoDrive/scripts/AutoDrive.lua:609; courseplay/scripts/specializations/CpHud.lua:140-149; mouseSteering/src/specializations/MouseSteeringVehicle.lua:386; {LD}/script/GUI/ScreenElement.md:268
- Notes: A field named `mouseCursorVisible`: no hit, UNVERIFIED.

### Click capture (does a mod mouseEvent stop clicks reaching the game)
- Signature: `mouseEvent(posX, posY, isDown, isUp, button)` on the mod listener; no mod listener returns a value
- Returns: nothing used
- Status: UNVERIFIED
- Evidence: autoDrive/scripts/AutoDrive.lua:606-640 (handler returns nothing); mouseSteering/src/MouseSteering.lua (no return); fs25skill pitfall 19 is doc-grade only
- Notes: Mods show the cursor and rely on the cursor mode, not on a return value. Design assumption: clicks may still reach the game; Taca must set the cursor and freeze the camera. In-game check: click a HUD button over a vehicle with the wheel open and see whether the game also acts. The only evidenced way to keep an input from other code is mouseSteering's: wrap `Input.isMouseButtonPressed` so it answers false for the wheel while the mod owns it (see "isMouseButtonPressed"); that only reaches code that polls, not action bindings. `InputAdapter.mouseEvent` therefore does nothing to stop a click; an own input context (see "Input contexts") is the untested alternative (spike S5).

### Camera freeze while the cursor is shown
- Signature: for each `camera` in `vehicle.spec_enterable.cameras`: `camera.isRotatable = false` (restore the previous value on close)
- Returns: n/a
- Status: PARTIAL
- Evidence: autoDrive/scripts/Specialization.lua:1712-1744; mouseSteering/src/misc/MouseSteeringCameraRotation.lua:123
- Notes: Verified for in-vehicle cameras only. On-foot look (player camera) is UNVERIFIED: no reference handles it.

### Mouse event units and origin
- Signature: `posX, posY` normalised 0..1, origin bottom-left, y up (same space as `renderOverlay`)
- Returns: n/a
- Status: VERIFIED
- Evidence: autoDrive/scripts/Hud.lua:467-473 (hit tests compare posX/posY against overlay rectangles in the same units); {LD}/script/GUI/Gui.md (mouseEvent signature)
- Notes: Hit test is a plain rectangle compare; for a ring compute distance and atan2 in aspect-corrected space (x multiplied by `g_screenAspectRatio`).

### Cursor position while the cursor is hidden
- Signature: `mouseEvent` positions while `setShowMouseCursor(false)`; `wrapMousePosition(x, y)`
- Returns: n/a
- Status: VERIFIED (that the position is not usable)
- Evidence: {LD}/script/GUI/GuiTopDownCamera.md:363-371 (on showing the cursor again: "force warp to get rid of invisible position", then `wrapMousePosition(0.5, 0.5)`); {LD}/script/GUI/GuiTopDownCursor.md:146-152 (same, and resets `g_inputBinding.mousePosXLast/YLast`); autoDrive/scripts/Hud.lua:920-933 (movement as the difference of two `mouseEvent` positions, cursor shown)
- Notes: Position differences work only while the cursor is shown. With it hidden, Taca reads movement from the look axes (control.md: Relative mouse movement).

### Mouse button numbers and wheel
- Signature: `Input.MOUSE_BUTTON_NONE=0`, `LEFT=1`, `MIDDLE=2`, `RIGHT=3`; wheel arrives as `button` 4 (up) and 5 (down) with `isUp` true in AutoDrive
- Returns: n/a
- Status: VERIFIED (named constants); PARTIAL (4 and 5)
- Evidence: autoDrive/scripts/Hud.lua:467-473, :1022 (`Input.MOUSE_BUTTON_LEFT`), :1033 (`Input.MOUSE_BUTTON_RIGHT`); autoDrive/scripts/Hud/HudSpeedmeter.lua:51-61 and Hud/PullDownList.lua:696-712 (`button == 4 and isUp`, `button == 5 and isUp`); courseplay/scripts/gui/hud/HudElements.lua:151, :386; {LD}/script/GUI/Gui.md (button constants)
- Notes: Constants for 4 and 5 are not defined on disk (`Input.MOUSE_BUTTON_WHEEL_UP/DOWN` exist but their values are not shown and they are only used with `isMouseButtonPressed`); use the literal numbers on `isUp`, which gives one step per notch, and confirm in game.

### isMouseButtonPressed (polling)
- Signature: `Input.isMouseButtonPressed(button)`; `Input.MOUSE_BUTTON_WHEEL_UP`, `Input.MOUSE_BUTTON_WHEEL_DOWN`; `InputBinding.MOUSE_WHEEL[button]`
- Returns: boolean
- Status: VERIFIED (corrected 2026-11-29: was UNVERIFIED "not found")
- Evidence: {LD}/script/GUI/SliderElement.md:562-566 (base polls the wheel); mouseSteering/src/misc/MouseSteeringInputController.lua:88-90 (wheel direction), :28-55 and :125-134 (wraps `Input.isMouseButtonPressed` to hide the wheel from other code while it sets speed, checks `InputBinding.MOUSE_WHEEL[button]`; GPL: technique only); courseplay/scripts/gui/hud/HudElements.lua:158-161
- Notes: The wrap technique is the evidenced way to keep the wheel from zooming code that polls it (spike S11). Not used by the input adapter; `camera.setZoomEnabled` owns that question.

### Input contexts
- Signature: `g_inputBinding:setContext(name, deleteLive, noEventSend)`; `g_inputBinding:revertContext(clearInputText)`; `g_inputBinding:getContextName()`
- Returns: nothing / nothing / string
- Status: PARTIAL
- Evidence: {LD}/script/GUI/Gui.md:432, :744
- Notes: Verified only as base-game use. No reference mod creates its own context, so a Taca modal context is untested.

### Pause (manual)
- Signature: `g_currentMission:setManualPause(boolean)` (name field-reported)
- Returns: unknown
- Status: PARTIAL
- Evidence: farmhand/scripts/Commands.lua:1331-1394 (reports paused; state not read back); farmhand/scripts/Commands.lua:~859-870 (update stops while paused)
- Notes: No LUADOC definition for pause, `startSaveCurrentGame` or `tryUnpauseGame`. The mod update stops when paused, so unpause must come from `mouseEvent` or `keyEvent` (whether they fire while paused is UNVERIFIED). Taca calls it through `engine:call` and reads the result back from the pause listeners (below), not from a mission field: `mission.paused` is only printed by Farmhand's probe (farmhand/scripts/Probe.lua:64), never shown to hold a value. In-game check: `tacaRun game.pause` twice; the second toast must say it is running again.

### Pause listeners
- Signature: `g_currentMission:addPauseListeners(target, callback)`; `g_currentMission:removePauseListeners(target)`; the game calls `callback(target, isPaused)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/script/Player/PlayerInputComponent.md:52-62 (`mission:addPauseListeners(self, self.onGamePaused)`), :313-321 (`onGamePaused(isPaused)` as a method, so the target comes first); {LD}/script/Specializations/Enterable.md:1749 (`g_currentMission:removePauseListeners(self)`)
- Notes: Whether the listener is called at once with the current state is not shown; Taca assumes "not paused" at start-up. In-game check: load a save, pause, log `isPaused()`.

### Time scale
- Signature: read `g_currentMission.missionInfo.timeScale`; write `g_currentMission:setTimeScale(value)` if present; steps `{1,2,5,15,30,60,120}`; `g_currentMission:getEffectiveTimeScale()`
- Returns: number
- Status: PARTIAL (read and setter); VERIFIED (`getEffectiveTimeScale`)
- Evidence: farmhand/scripts/Commands.lua:844-845 (TIME_STEPS "matching the ones the game itself cycles through"), :847-851 (field note 22 Jul: `INCREASE_TIMESCALE` has no callback, so raising the action does nothing), :856-861 (read), :876-902 (setter, then read-back); {LD}/script/Misc/BaleManager.md:1308 and {LD}/script/Vehicles/VehicleSystem.md:2182 (`getEffectiveTimeScale`)
- Notes: The game's own list of scales is not on disk; Farmhand's list is used, with attribution. A value off the list snaps to the nearest step. Setter existence is inferred from Farmhand use; check in game. What `getEffectiveTimeScale` returns while paused is not shown, so the port reads `missionInfo.timeScale`.

### Real-time clock
- Signature: `getTimeSec()` (seconds); `netGetTime()` (milliseconds); `g_time` (milliseconds, the frame's time)
- Returns: number
- Status: PARTIAL
- Evidence: farmhand/scripts/EdgeCollectors.lua:39-53 (`getTimeSec` "answered in game, 22 Oct", used as a wall clock; `g_time` "is the frame's time and does not move inside a frame"); autoDrive/scripts/Manager/DrawingManager.lua:306-335 (`netGetTime()` differences as durations); {SK}/giants-source/GLOBALS.md:32 (`g_time` defined at main.lua:78)
- Notes: Neither the unit nor the behaviour under pause has a definition on disk; the name and Farmhand's use say real seconds. `ports.clock.nowMs` uses `getTimeSec`, made relative to its first reading and never decreasing, and falls back to summed `update` dt (which stops in a pause) only when the function is missing. In-game check: pause for 10 s with the board open and confirm a toast still times out.

### Saving the game
- Signature: `g_currentMission:saveSavegame()` / `FSBaseMission.saveSavegame` (hooked by mods); `startSaveCurrentGame` unknown
- Returns: n/a
- Status: UNVERIFIED (trigger); VERIFIED (hook point)
- Evidence: taskList/main.lua:64 (hook); mouseSteering/src/main.lua:55-74; searched again 2026-11-29 (`startSaveCurrentGame`, `saveSavegame(`, `savegameController`, `isSaving`, `SAVE_GAME`): the only call sites are hook definitions; `g_savegameController` exists ({SK}/giants-source/GLOBALS.md:40) but none of its methods is on disk
- Notes: No reference calls a save. Use the hook for persistence only. `ports.game.save()` returns `not_supported` until an in-game check names the call: print the method names of `g_savegameController` and of `g_currentMission` that contain "save".

### Restart into a savegame
- Signature: `restartApplication(true, " -autoStartSavegameId N")` (AutoDrive) or `doRestart(true, " -autoStartSavegameId N")` (Courseplay)
- Returns: n/a
- Status: PARTIAL
- Evidence: autoDrive/scripts/AutoDrive.lua:164-168; courseplay/scripts/dev/ConsoleCommands.lua:72-88
- Notes: Two names in the wild; check which exists in the target build. `-cheats` and `-skipStartVideos` are not found on disk. `tools/dev.ps1 -Savegame N` passes `-autoStartSavegameId N` on a cold launch; that the flag works outside a restart is inferred. In-game check: run `tools/dev.ps1 -Launch -Savegame 1` and see whether the save loads without the menu.

### In-game notifications
- Signature: `g_currentMission:addIngameNotification(type, text)` with `FSBaseMission.INGAME_NOTIFICATION_OK/INFO/CRITICAL`; `g_currentMission:showBlinkingWarning(text, ms [, id])`; `g_currentMission.hud:addSideNotification(type, text, ms, sound)`
- Returns: nothing
- Status: VERIFIED (first two); PARTIAL (side notification)
- Evidence: courseplay and autoDrive use of addIngameNotification (AutoDrive messages); mouseSteering only for addSideNotification
- Notes: Taca toasts can use these or draw their own; own drawing avoids engine layout limits.

---

## D. Menus and settings

### General Settings page rows (MultiTextOption)
- Signature: hook `InGameMenuSettingsFrame.onFrameOpen` (appended); clone `frame.economicDifficulty` as the option template, `gameSettingsLayout.elements[5]` as the row template and `[7]` as the header; set `onClickCallback(element, state)`; `setState(i)` without force does not fire the callback
- Returns: n/a
- Status: PARTIAL
- Evidence: vdTelemetry/vdTelemetry/src/gui/SettingsFrame.lua (MIT, adapt with attribution)
- Notes: The target layout field name is guessed in that file (`generalSettingsLayout`, `generalGameSettingsLayout`, `generalLayout`); element indices 5 and 7 are positional. In-game check: print the frame field names on first open.

### Settings button that opens a dialog
- Signature: clone `frame.buttonPauseGame` and add it to the frame buttons
- Returns: n/a
- Status: VERIFIED (technique)
- Evidence: mouseSteering/src/gui/InGameMenuSettingsFrameExtension.lua:29-98 (GPL: technique only)
- Notes: Adds one button, not rows.

### In-game menu page registration
- Signature: splice into `pagingElement.elements`, `pages`, `pageFrames`; then `registerPage`, `addPageTab`, `rebuildTabList`
- Returns: n/a
- Status: VERIFIED (technique)
- Evidence: taskList/main.lua:39-48, :159-213 (technique only)
- Notes: Heavy and fragile; prefer General Settings rows for Taca.

### YesNoDialog.show
- Signature: `YesNoDialog.show(callback, target, text, title, yesText, noText, dialogType, yesSound, noSound, callbackArgs, disableOpenSound)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {SK}/giants-source/VERIFIED-FACTS.md:122-128
- Notes: `g_gui:showYesNoDialog` does not exist.

### InfoDialog.show
- Signature: `InfoDialog.show(text, callback, target, dialogType, okText, buttonAction, callbackArgs, disableOpenSound)`
- Returns: nothing
- Status: VERIFIED
- Evidence: {LD}/script/GUI/InfoDialog.md:57-88
- Notes: none

---

## E. Console and sound

### Console commands
- Signature: `addConsoleCommand(name, description, methodName, target [, argDescription])`; `removeConsoleCommand(name)`; the game calls `target[methodName](target, arg1, arg2, ...)`, one string per word typed, nil for a missing word
- Returns: handler return string is printed
- Status: VERIFIED (corrected evidence 2026-11-29: the engine LUADOC has no addConsoleCommand page)
- Evidence: {LD}/script/AI/AISystem.md:1281-1289 (base registers with a method name and `self`), :961-972 (base removes by name), :308 and :441 (handlers take positional arguments), :552-555 (handler returns a string); courseplay/scripts/dev/ConsoleCommands.lua:37-41 (register), :44-56 (remove on delete), :72-80 (`tonumber(saveGameNumber)`, so the argument is a string and may be nil); autoDrive/scripts/AutoDrive.lua:178; autoDrive/scripts/Manager/RoutesManager.lua:19
- Notes: Remove on unload to avoid duplicates. `ports.game.registerConsole(name, help, fn)` gives each command its own target with a `run` method and joins the words with single spaces before calling `fn(argsText)`, so the original spacing and quoting are lost. In-game check: `tacaRun vehicle.speed.set kph=12` reaches the command as `vehicle.speed.set kph=12`.

### loadSample / playSample
- Signature: `loadSample(id, filename, is3DSound)`; `playSample(id, loops, volume, offsetMs, delayMs, afterSample)`; `delete(sampleId)`
- Returns: sample id
- Status: VERIFIED
- Evidence: {LD}/engine/Sound/loadSample.md; autoDrive/sounds/ (.ogg files)
- Notes: The third argument is is3DSound, not loop. Ship `.ogg`; no `.wav` seen in any reference.

### GuiSoundPlayer cues
- Signature: `g_gui.guiSoundPlayer:playSample(sampleName)`, where `sampleName = GuiSoundPlayer.SOUND_SAMPLES[NAME]`; names CLICK, HOVER, PAGING, BACK, YES, NO, TEXTBOX, ERROR, NOTIFICATION, NONE
- Returns: nothing
- Status: VERIFIED (player, `playSample`, lookup by name, CLICK/HOVER/PAGING/BACK/TEXTBOX); PARTIAL (NOTIFICATION, ERROR, YES, NO)
- Evidence: {LD}/script/GUI/GuiSoundPlayer.md:100-135 (`playSample(sampleName)` returns for NONE, finds `self.soundSamples[sampleName]`, plays the first free sample, skips a repeat inside `SAMPLE_REPLAY_TIMEOUT`); {LD}/script/GUI/Gui.md:1203 and :1289 (`self.guiSoundPlayer = GuiSoundPlayer.new(g_soundManager)`, so `g_gui.guiSoundPlayer`); {LD}/script/GUI/ButtonElement.md:561 (`GuiSoundPlayer.SOUND_SAMPLES[sampleName]`); names CLICK, HOVER, PAGING, BACK, TEXTBOX seen in {LD}/script/GUI/TabbedMenu.md:184-186, FocusManager.md:1163, TextInputElement.md:1069; NOTIFICATION in mouseSteering/src/MouseSteering.lua:514 (`sound = GuiSoundPlayer.SOUND_SAMPLES.NOTIFICATION`); ERROR, YES, NO only in the third-party note {SK}/patterns/shop-ui.md:141-144, :357
- Notes: Free built-in cues, no files needed. The definitions of `SOUND_SAMPLES` are not on disk (blank in the decompiled index), so `SoundAdapter` resolves the name at call time and reports `not_supported` (once in the log) if the game has no such sample. Taca maps `notice` to NOTIFICATION and `urgent` to ERROR (`SoundAdapter.CUES`). Whether the cue is audible while the game is paused or a menu is open is UNVERIFIED (open items).

---

## F. Bridge and dev loop

### Named pipe write
- Signature: `io.open("\\.\pipe\flowkits_fs25", "w")`; `file:write(line)`; `file:flush()` inside `pcall`; retry about every 5 s
- Returns: file handle or nil
- Status: VERIFIED (Farmhand use)
- Evidence: farmhand/scripts/Transport.lua:132-153, :167-181, :51 (MIT, FlowKits)
- Notes: Write-only from the mod. Failure is silent without pcall.

### File polling (session and commands)
- Signature: `session.xml` polled every 2 s; `commands.xml` via `fileExists` then `XMLFile.loadIfExists`; ack written back
- Returns: n/a
- Status: VERIFIED
- Evidence: farmhand/scripts/Transport.lua:53, :262-300, :302-354, :218-226; farmhand/PROTOCOL.md
- Notes: Reads are XML only; `deleteFile` is restricted to `modSettings/<mod>/`.

### fileExists and deleteFile
- Signature: `fileExists(path)`; `deleteFile(path)`, both plain globals in the mod environment
- Returns: boolean; nothing
- Status: VERIFIED
- Evidence: farmhand/scripts/Transport.lua:114-115, :309-311, :350 (MIT, FlowKits); vdTelemetry/vdTelemetry/VDTelemetry.lua:383, :479-480, :707-708
- Notes: A mod may delete only inside `modSettings/<modName>/` (vdTelemetry comment at :383). AutoDrive and Courseplay reach `deleteFile` through `getfenv(0)` for files elsewhere (autoDrive/scripts/Manager/RoutesManager.lua:75, courseplay/scripts/courseManager/FileSystem.lua:84); Taca does not. Taca deletes one file, `modSettings/FS25_Taca/bridge/command.xml`, with each call behind a `type(...) == "function"` test and `Taca.Safe.call`. In-game check: spike S9, step 4.

### JSON
- Signature: no engine JSON; use `Json` from vdTelemetry (MIT)
- Returns: n/a
- Status: VERIFIED
- Evidence: vdTelemetry/vdTelemetry/src/utils/Json.lua
- Notes: Bare global `Json`; attribute (c) VertexDezign / Benjamin Leber.

### Packing and deploy
- Signature: zip with `modDesc.xml` at the root; excluded files listed in pack.py; `fs validate` checks descVersion, version, icon
- Returns: n/a
- Status: VERIFIED
- Evidence: fsTools/src/fstools/pack.py:17-38; Steam app id 2300320 (config.py:5, cli.py:49-55)
- Notes: Launch with `steam -applaunch 2300320`. `tools/pack.ps1` builds `.scratch/FS25_Taca.zip` with the same exclusions and forward-slash entry names, and fails without the icon. `tools/dev.ps1` packs, copies to `My Games/FarmingSimulator2025/mods` in the Documents folder, launches with `-Launch` or `-GameExe`, and tails `log.txt` filtered to `[Taca]`, `Error:`, `LUA call stack:`; it stops with a message when the game folder does not exist.

### TestRunner
- Signature: `TestRunner_public.exe <zip> -g <gameDir> [--verbose]`
- Returns: exit code and log
- Status: VERIFIED
- Evidence: fsTools testrunner.py:25-28, :119-150
- Notes: Static check, not a game run.

### CI and spec stubbing
- Signature: Lua 5.1, busted, StyLua 2.5.2 `--check`; specs stub with `dofile` and `rawset(_G, ...)`
- Returns: n/a
- Status: VERIFIED
- Evidence: vdTelemetry/.github/workflows/ci.yml; stylua.toml (column_width 120, 2-space indent)
- Notes: No .busted, .luarc.json or .luacheckrc exist there.

### Game log path and dev flags
- Signature: log under `Documents/My Games/FarmingSimulator2025/log.txt`; `-cheats`, `-skipStartVideos`, game.xml `<development><controls>`
- Returns: n/a
- Status: PARTIAL
- Evidence: the game folder name `Documents/My Games/FarmingSimulator2025` with `mods/` and `log.txt`: fsTools/src/fstools/config.py:17-20, :111-120. The key `game.development.controls` in `game.xml` in that folder: autoDrive/scripts/AutoDrive.lua:199-205 (reads it with `getXMLBool`). The launch flags: none on disk.
- Notes: That `controls` = true is what lets commands be typed in the console is not shown by any reference. `tools/setup.ps1 -EnableConsole` sets it (with a backup copy); `tools/paths.ps1` takes the Documents folder from Windows, since it may be redirected. Install folder `steamapps/common/Farming Simulator 25` holding `FarmingSimulator2025.exe`: fsTools config.py:91-101.

### Game program location on Windows
- Signature: `tools/paths.ps1` `Get-TacaGameExe`: `TACA_GAME_EXE`, then uninstall registry entries named "Farming Simulator 25*" (`InstallLocation`), then each Steam library's `steamapps/common/Farming Simulator 25/FarmingSimulator2025.exe`
- Returns: the path or nothing
- Status: UNVERIFIED
- Evidence: folder and file name only (fsTools config.py:91-101, Linux paths). The registry entry name and the Steam library list file are Windows conventions, not read from a reference.
- Notes: In-game check: `tools/setup.ps1 -CheckOnly` names the right program on the game PC. `-GameExe` bypasses the search.

---

## Open items

| Item | Status | In-game check |
|---|---|---|
| g_modNameToDirectory | UNVERIFIED | print the global from a mod |
| Click capture | UNVERIFIED | click through an open wheel |
| Saving trigger | UNVERIFIED (`game.save` returns `not_supported`) | print the "save" methods of `g_savegameController` and `g_currentMission` |
| Game version global | UNVERIFIED (`info().gameVersion` is nil) | print every `_G` key containing "version" |
| Dev flags and log path | PARTIAL | launch with the flags; `tools/setup.ps1 -EnableConsole`, then type `tacaCheck` in the console |
| Game program location | UNVERIFIED | `tools/setup.ps1 -CheckOnly` names the right program |
| `-autoStartSavegameId` on a cold launch | PARTIAL | `tools/dev.ps1 -Launch -Savegame 1` |
| getTimeSec unit and pause behaviour | PARTIAL | pause 10 s with the board open; a toast must still time out |
| Pause listener first call; `setManualPause` read-back | PARTIAL | `tacaRun game.pause` twice and read `isPaused` in `tacaDump` |
| Iterating `g_modIsLoaded` | PARTIAL | `tacaDump` mod list equals the mods screen |
| White pixel texture colour, g_baseUIFilename | PARTIAL (unused by Taca) | draw and look |
| drawFilledRect alpha | PARTIAL | draw a 50% black rect over the scene (`tacaOverlay`), check it blends |
| Text vertical placement | PARTIAL | draw "Hxg" at y = 100 px with a rect behind it, check the glyphs sit in the middle of the box |
| getTextWidth units | PARTIAL | draw a rect of `render.textWidth(30, "Hello")` px behind "Hello", check it fits exactly |
| Failed createImageOverlay returns 0 | PARTIAL | draw an icon id with no file, check the warn line and the outlined square |
| Icon file format (`.dds`, size) | PARTIAL | draw every icon, check none is blank |
| GuiSoundPlayer NOTIFICATION / ERROR names, audible while paused | PARTIAL | `tacaCheck` plays both cues, listen, once running and once paused |
| draw() while paused or over menus (spike S5, drawing side) | PARTIAL | log each frame from a custom overlay drawn with `drawFilledRect`, with the game paused and with a menu open |
| setShowMouseCursor second arg | PARTIAL | try both forms |
| Wheel buttons 4 and 5 | PARTIAL | log button values |
| Pause and time scale setters | PARTIAL | call from console |
| draw/mouseEvent while paused or in menus | PARTIAL | log from each |
| On-foot camera freeze | PARTIAL | open wheel on foot |
| Settings layout field name | PARTIAL | print frame fields |
| drawLine2D | PARTIAL (unused by Taca) | draw one |
| Restart function name | PARTIAL | check which global exists |
| Own input context | PARTIAL | setContext in a test mod |
